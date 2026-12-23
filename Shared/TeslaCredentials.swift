import Foundation

enum TeslaCredentials {
    static var accessToken: String? {
        get { nonempty(KeychainStore.get(account: TeslaOneConfig.tokenAccount)) }
        set { store(newValue, account: TeslaOneConfig.tokenAccount) }
    }

    static var refreshToken: String? {
        get { nonempty(KeychainStore.get(account: TeslaOneConfig.refreshAccount)) }
        set { store(newValue, account: TeslaOneConfig.refreshAccount) }
    }

    static var expiresAt: Date? {
        get {
            guard let raw = KeychainStore.get(account: TeslaOneConfig.expiryAccount),
                  let interval = TimeInterval(raw) else { return nil }
            return Date(timeIntervalSince1970: interval)
        }
        set {
            if let newValue {
                KeychainStore.set(String(newValue.timeIntervalSince1970), account: TeslaOneConfig.expiryAccount)
            } else {
                KeychainStore.delete(account: TeslaOneConfig.expiryAccount)
            }
        }
    }

    static var clientID: String? {
        get {
            importBundledAppCredentialsIfNeeded()
            return nonempty(KeychainStore.get(account: TeslaOneConfig.clientIDAccount))
        }
        set { store(newValue, account: TeslaOneConfig.clientIDAccount) }
    }

    static var clientSecret: String? {
        get {
            importBundledAppCredentialsIfNeeded()
            return nonempty(KeychainStore.get(account: TeslaOneConfig.clientSecretAccount))
        }
        set { store(newValue, account: TeslaOneConfig.clientSecretAccount) }
    }

    static var partnerPrivateKeyPEM: String? {
        get { nonempty(KeychainStore.get(account: TeslaOneConfig.privateKeyAccount)) }
        set { store(newValue, account: TeslaOneConfig.privateKeyAccount) }
    }

    static var region: TeslaRegion {
        get {
            guard let raw = KeychainStore.get(account: TeslaOneConfig.regionAccount),
                  let region = TeslaRegion(rawValue: raw) else {
                return .northAmerica
            }
            return region
        }
        set {
            KeychainStore.set(newValue.rawValue, account: TeslaOneConfig.regionAccount)
        }
    }

    static var hasAppCredentials: Bool {
        importBundledAppCredentialsIfNeeded()
        return clientID != nil && clientSecret != nil
    }

    static func prepare() {
        importBundledAppCredentialsIfNeeded()
    }

    static var isConnected: Bool { accessToken != nil || refreshToken != nil }

    static var accessTokenNeedsRefresh: Bool {
        guard refreshToken != nil else { return false }
        guard let expiresAt else { return accessToken == nil }
        return expiresAt.timeIntervalSinceNow < 120
    }

    static func save(_ tokens: TeslaOAuthTokens) {
        accessToken = tokens.accessToken
        if let refresh = tokens.refreshToken {
            refreshToken = refresh
        }
        expiresAt = tokens.expiresAt
    }

    static func clearSession() {
        KeychainStore.delete(account: TeslaOneConfig.tokenAccount)
        KeychainStore.delete(account: TeslaOneConfig.refreshAccount)
        KeychainStore.delete(account: TeslaOneConfig.expiryAccount)
    }

    static func clear() {
        clearSession()
    }

    private static func importBundledAppCredentialsIfNeeded() {
        let storedID = nonempty(KeychainStore.get(account: TeslaOneConfig.clientIDAccount))
        let storedSecret = nonempty(KeychainStore.get(account: TeslaOneConfig.clientSecretAccount))
        if storedID != nil && storedSecret != nil { return }
        guard let url = Bundle.main.url(forResource: "tesla-oauth", withExtension: "plist"),
              let values = NSDictionary(contentsOf: url) as? [String: String] else { return }
        if storedID == nil {
            clientID = values["clientID"]
        }
        if storedSecret == nil {
            clientSecret = values["clientSecret"]
        }
    }

    private static func nonempty(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed?.isEmpty == false) ? trimmed : nil
    }

    private static func store(_ value: String?, account: String) {
        if let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            KeychainStore.set(value.trimmingCharacters(in: .whitespacesAndNewlines), account: account)
        } else {
            KeychainStore.delete(account: account)
        }
    }
}
