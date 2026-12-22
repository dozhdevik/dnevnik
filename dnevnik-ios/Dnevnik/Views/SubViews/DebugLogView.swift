import SwiftUI

struct DebugLogView: View {
    @EnvironmentObject private var store: DiaryStore
    @State private var logText = EpguLog.shared.dump()

    var body: some View {
        ZStack {
            AmbientGlassBackdrop(accent: store.accent.color)

            if logText.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 34))
                        .foregroundStyle(.secondary)
                    Text("Журнал пуст")
                        .font(.headline)
                    Text("Здесь появятся HTTP-запросы к «Моей школе» (токены автоматически скрыты).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
            } else {
                ScrollView {
                    Text(logText)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .liquidGlassCard(cornerRadius: 20)
                        .padding(16)
                }
            }
        }
        .navigationTitle("Журнал запросов")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    UIPasteboard.general.string = logText
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .disabled(logText.isEmpty)
                Button {
                    EpguLog.shared.clear()
                    logText = ""
                } label: {
                    Image(systemName: "trash")
                }
                .disabled(logText.isEmpty)
            }
        }
        .onAppear { logText = EpguLog.shared.dump() }
    }
}
