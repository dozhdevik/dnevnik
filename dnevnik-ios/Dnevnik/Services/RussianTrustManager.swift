import Foundation
import Security

/// Loads bundled Минцифры Root/Sub CA PEM certificates and merges them with iOS system trust anchors
/// (never disables TLS validation — only extends trust to the bundled Russian Trusted CA certs).
enum RussianTrustManager {
    private static let resourceNames = [
        "Russian_Trusted_CA",
        "Russian_Trusted_CA_2024",
    ]

    static let bundledCertificates: [SecCertificate] = {
        var certs: [SecCertificate] = []
        let subdirs: [String?] = [nil, "Certs", "Resources/Certs"]
        for name in resourceNames {
            var foundURL: URL?
            for sub in subdirs {
                if let url = Bundle.main.url(forResource: name, withExtension: "pem", subdirectory: sub) {
                    foundURL = url
                    break
                }
            }
            guard let url = foundURL,
                  let pem = try? String(contentsOf: url, encoding: .utf8) else {
                continue
            }
            certs.append(contentsOf: parsePEMCertificates(pem))
        }
        return certs
    }()

    private static func parsePEMCertificates(_ pem: String) -> [SecCertificate] {
        var result: [SecCertificate] = []
        let beginMarker = "-----BEGIN CERTIFICATE-----"
        let endMarker = "-----END CERTIFICATE-----"
        var searchRange = pem.startIndex..<pem.endIndex

        while let begin = pem.range(of: beginMarker, range: searchRange),
              let end = pem.range(of: endMarker, range: begin.upperBound..<pem.endIndex) {
            let body = pem[begin.upperBound..<end.lowerBound]
                .components(separatedBy: .whitespacesAndNewlines)
                .joined()
            if let derData = Data(base64Encoded: body),
               let cert = SecCertificateCreateWithData(nil, derData as CFData) {
                result.append(cert)
            }
            searchRange = end.upperBound..<pem.endIndex
        }
        return result
    }

    static func evaluate(
        challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let serverTrust = challenge.protectionSpace.serverTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        // First try standard iOS system trust (fast path)
        var error: CFError?
        if SecTrustEvaluateWithError(serverTrust, &error) {
            completionHandler(.useCredential, URLCredential(trust: serverTrust))
            return
        }

        // Only augment trust for official Gosuslugi/ESIA/gu-st domains
        let host = challenge.protectionSpace.host.lowercased()
        let allowedHost = host == "gosuslugi.ru"
            || host.hasSuffix(".gosuslugi.ru")
            || host == "gu-st.ru"
            || host.hasSuffix(".gu-st.ru")

        guard allowedHost, !bundledCertificates.isEmpty else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        // Add bundled Russian Trusted CAs alongside Apple's built-in root CAs (keep standard validation!)
        SecTrustSetAnchorCertificates(serverTrust, bundledCertificates as CFArray)
        SecTrustSetAnchorCertificatesOnly(serverTrust, false)

        var retryError: CFError?
        if SecTrustEvaluateWithError(serverTrust, &retryError) {
            EpguLog.shared.appendNote("TLS: trusted \(host) via bundled Russian Trusted CA")
            completionHandler(.useCredential, URLCredential(trust: serverTrust))
        } else {
            EpguLog.shared.appendNote("TLS: failed \(host): \(String(describing: retryError))")
            completionHandler(.performDefaultHandling, nil)
        }
    }
}
