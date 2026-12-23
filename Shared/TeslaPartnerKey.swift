import CryptoKit
import Foundation

enum TeslaPartnerKey {
    static func prepare() {
        importBundledPrivateKeyIfNeeded()
        if TeslaCredentials.partnerPrivateKeyPEM == nil {
            let key = P256.Signing.PrivateKey()
            TeslaCredentials.partnerPrivateKeyPEM = key.pemRepresentation
        }
    }

    static func agreementPrivateKey() -> P256.KeyAgreement.PrivateKey? {
        prepare()
        guard let pem = TeslaCredentials.partnerPrivateKeyPEM,
              let signing = try? P256.Signing.PrivateKey(pemRepresentation: pem) else {
            return nil
        }
        return try? P256.KeyAgreement.PrivateKey(rawRepresentation: signing.rawRepresentation)
    }

    static func publicKeyPEM() -> String {
        prepare()
        guard let pem = TeslaCredentials.partnerPrivateKeyPEM,
              let key = try? P256.Signing.PrivateKey(pemRepresentation: pem) else {
            return bundledPEM(named: "tesla-public-key") ?? ""
        }
        return key.publicKey.pemRepresentation
    }

    static func ensureHosted() async throws {
        let url = TeslaOneConfig.publicKeyURL
        var request = URLRequest(url: url)
        request.setValue("application/x-pem-file", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let body = String(data: data, encoding: .utf8) ?? ""
        guard (200..<300).contains(status), body.contains("BEGIN PUBLIC KEY") else {
            throw TeslaOAuthError.partnerRegister(
                "TeslaOne could not read its public key from \(url.absoluteString) (\(status))."
            )
        }
    }

    private static func importBundledPrivateKeyIfNeeded() {
        guard let pem = bundledPEM(named: "tesla-private-key") else { return }
        TeslaCredentials.partnerPrivateKeyPEM = pem
    }

    private static func bundledPEM(named name: String) -> String? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "pem"),
              let pem = try? String(contentsOf: url, encoding: .utf8),
              pem.contains("BEGIN") else {
            return nil
        }
        return pem
    }
}
