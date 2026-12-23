import SwiftUI
import WebKit

struct EpguLoginView: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss

    @State private var pending: PendingEpguAuth?
    @State private var statusText = "Подготовка входа через Госуслуги…"
    @State private var errorText: String?
    @State private var isFinishing = false

    var body: some View {
        NavigationStack {
            ZStack {
                if let errorText {
                    VStack(spacing: 16) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(.orange)
                        Text("Не удалось начать вход")
                            .font(.headline)
                        Text(errorText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                        Button("Попробовать снова") {
                            Task { await prepare() }
                        }
                        .glassButtonStyle(prominent: true)
                    }
                    .padding()
                } else if isFinishing {
                    VStack(spacing: 16) {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text(statusText)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                } else if let pending, let url = URL(string: pending.authURL) {
                    EpguWebView(startURL: url) { callbackURL in
                        Task { await complete(pending: pending, callbackURL: callbackURL) }
                    }
                    .ignoresSafeArea(edges: .bottom)
                } else {
                    VStack(spacing: 16) {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text(statusText)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Вход · Моя школа")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await prepare() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(isFinishing)
                }
            }
            .task {
                if pending == nil && errorText == nil {
                    await prepare()
                }
            }
        }
    }

    private func prepare() async {
        errorText = nil
        pending = nil
        isFinishing = false
        statusText = "Подготовка входа через Госуслуги…"
        do {
            pending = try await EpguAuth.begin()
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func complete(pending: PendingEpguAuth, callbackURL: URL) async {
        guard !isFinishing else { return }
        isFinishing = true
        statusText = "Завершаем вход и создаём сессию…"
        do {
            let session = try await EpguAuth.finish(pending: pending, callbackURL: callbackURL)
            await store.completeLogin(session: session)
            dismiss()
        } catch {
            isFinishing = false
            errorText = error.localizedDescription
        }
    }
}

private struct EpguWebView: UIViewRepresentable {
    let startURL: URL
    let onCallback: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCallback: onCallback)
    }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: cfg)
        webView.navigationDelegate = context.coordinator
        webView.customUserAgent = EpguAuth.userAgent
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: startURL))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let onCallback: (URL) -> Void
        private var delivered = false

        init(onCallback: @escaping (URL) -> Void) {
            self.onCallback = onCallback
        }

        private func checkIntercept(_ url: URL?) -> Bool {
            guard let url, !delivered else { return false }
            let raw = url.absoluteString
            let isSchemeMatch = url.scheme?.lowercased() == "gosuslugi-school"
            let hasCode = raw.contains("fat_code=") || (raw.contains("tut-nichego-net") && (raw.contains("code=") || raw.contains("error=")))
            if isSchemeMatch || hasCode {
                delivered = true
                DispatchQueue.main.async {
                    self.onCallback(url)
                }
                return true
            }
            return false
        }

        func webView(
            _ webView: WKWebView,
            didReceive challenge: URLAuthenticationChallenge,
            completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
        ) {
            RussianTrustManager.evaluate(challenge: challenge, completionHandler: completionHandler)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            if checkIntercept(navigationAction.request.url) {
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationResponse: WKNavigationResponse,
            decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
        ) {
            if checkIntercept(navigationResponse.response.url) {
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}
