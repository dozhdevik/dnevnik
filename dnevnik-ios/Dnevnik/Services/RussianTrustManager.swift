import Foundation
import Security

/// Trusts bundled/embedded Минцифры Root & Intermediate CA certificates alongside Apple's system root CAs
/// for official Gosuslugi/ESIA/gu-st domains (never disables TLS certificate validation).
enum RussianTrustManager {
    static let bundledCertificates: [SecCertificate] = {
        var certs: [SecCertificate] = []
        // 1. Always-available embedded DER certificates (cannot fail due to bundle path issues)
        for b64 in RussianCACertsData.derBase64Certificates {
            if let data = Data(base64Encoded: b64),
               let cert = SecCertificateCreateWithData(nil, data as CFData) {
                certs.append(cert)
            }
        }
        // 2. Fallback: also inspect PEM files if present in bundle
        if certs.isEmpty {
            let names = ["Russian_Trusted_CA", "Russian_Trusted_CA_2024"]
            let subdirs: [String?] = [nil, "Certs", "Resources/Certs"]
            for name in names {
                for sub in subdirs {
                    if let url = Bundle.main.url(forResource: name, withExtension: "pem", subdirectory: sub),
                       let pem = try? String(contentsOf: url, encoding: .utf8) {
                        certs.append(contentsOf: parsePEMCertificates(pem))
                        break
                    }
                }
            }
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

        let host = challenge.protectionSpace.host.lowercased()
        let allowedHost = host == "gosuslugi.ru"
            || host.hasSuffix(".gosuslugi.ru")
            || host == "gu-st.ru"
            || host.hasSuffix(".gu-st.ru")

        // Ensure standard SSL hostname validation policy
        let policy = SecPolicyCreateSSL(true, host as CFString)
        SecTrustSetPolicies(serverTrust, policy)

        // Fast path: standard iOS system trust
        var error: CFError?
        if SecTrustEvaluateWithError(serverTrust, &error) {
            completionHandler(.useCredential, URLCredential(trust: serverTrust))
            return
        }

        guard allowedHost else {
            EpguLog.shared.appendNote("TLS default failed host=\(host): \(String(describing: error))")
            completionHandler(.performDefaultHandling, nil)
            return
        }

        let anchors = bundledCertificates
        guard !anchors.isEmpty else {
            EpguLog.shared.appendNote("TLS no bundled certs for host=\(host)")
            completionHandler(.performDefaultHandling, nil)
            return
        }

        // Extend system roots with Минцифры certs while keeping full chain & hostname checks enabled
        SecTrustSetAnchorCertificates(serverTrust, anchors as CFArray)
        SecTrustSetAnchorCertificatesOnly(serverTrust, false)

        var retryError: CFError?
        if SecTrustEvaluateWithError(serverTrust, &retryError) {
            EpguLog.shared.appendNote("TLS OK via Russian Trusted CA (\(anchors.count) certs) for \(host)")
            completionHandler(.useCredential, URLCredential(trust: serverTrust))
        } else {
            EpguLog.shared.appendNote("TLS FAILED for \(host) (\(anchors.count) certs): \(String(describing: retryError)) | default=\(String(describing: error))")
            completionHandler(.performDefaultHandling, nil)
        }
    }
}
