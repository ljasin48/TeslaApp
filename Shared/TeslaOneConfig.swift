import Foundation

enum TeslaOneConfig {
    static let appGroupID = "group.com.ljasin.TeslaOne"
    static let keychainService = "com.ljasin.TeslaOne"
    static let cacheKey = "teslaone.snapshot"
    static let layoutKey = "teslaone.layout"
    static let appearanceKey = "teslaone.appearance"
    static let tokenAccount = "tesla.accessToken"
    static let refreshAccount = "tesla.refreshToken"
    static let expiryAccount = "tesla.expiresAt"
    static let clientIDAccount = "tesla.clientID"
    static let clientSecretAccount = "tesla.clientSecret"
    static let privateKeyAccount = "tesla.partnerPrivateKey"
    static let regionAccount = "tesla.region"

    /// Dedicated TeslaOne OAuth callback. Register this exact URI on the Tesla developer app.
    /// Tesla accepts localhost over HTTP. The sign-in view intercepts the redirect; nothing needs to listen on the phone.
    static let redirectURI = "http://localhost:8742/teslaone/oauth/callback"
    static let partnerDomain = "ljasin48.github.io"
    static let publicKeyPath = "/.well-known/appspecific/com.tesla.3p.public-key.pem"
    static let oauthScopes = "openid offline_access user_data vehicle_device_data vehicle_location vehicle_cmds vehicle_charging_cmds energy_device_data energy_cmds"
    static let virtualKeyURL = URL(string: "https://tesla.com/_ak/\(partnerDomain)")!
    static let authorizeURL = URL(string: "https://auth.tesla.com/oauth2/v3/authorize")!
    static let tokenURL = URL(string: "https://fleet-auth.prd.vn.cloud.tesla.com/oauth2/v3/token")!

    static var publicKeyURL: URL {
        URL(string: "https://\(partnerDomain)\(publicKeyPath)")!
    }
}

enum TeslaRegion: String, CaseIterable, Identifiable, Codable {
    case northAmerica
    case europe

    var id: String { rawValue }

    var title: String {
        switch self {
        case .northAmerica: return "North America"
        case .europe: return "Europe"
        }
    }

    var baseURL: URL {
        switch self {
        case .northAmerica:
            return URL(string: "https://fleet-api.prd.na.vn.cloud.tesla.com")!
        case .europe:
            return URL(string: "https://fleet-api.prd.eu.vn.cloud.tesla.com")!
        }
    }
}
