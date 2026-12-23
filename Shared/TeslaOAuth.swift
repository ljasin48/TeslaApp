import CryptoKit
import Foundation
import Security

struct TeslaOAuthTokens {
    var accessToken: String
    var refreshToken: String?
    var expiresAt: Date
}

struct TeslaOAuthSession {
    var authorizationURL: URL
    var state: String
    var codeVerifier: String
}

enum TeslaOAuthError: LocalizedError {
    case missingAppCredentials
    case invalidCallback
    case stateMismatch
    case denied
    case missingCode
    case tokenExchange(String)
    case refreshFailed
    case partnerRegister(String)

    var errorDescription: String? {
        switch self {
        case .missingAppCredentials:
            return "Add the Tesla client ID and client secret in Settings."
        case .invalidCallback:
            return "Tesla returned to an unexpected address."
        case .stateMismatch:
            return "Tesla sign-in could not be verified. Try again."
        case .denied:
            return "Tesla sign-in was cancelled."
        case .missingCode:
            return "Tesla did not return an authorization code."
        case .tokenExchange(let message):
            return message
        case .refreshFailed:
            return "Tesla sign-in expired. Sign in again."
        case .partnerRegister(let message):
            return message
        }
    }
}

enum TeslaOAuth {
    static func startSession() throws -> TeslaOAuthSession {
        guard let clientID = TeslaCredentials.clientID else {
            throw TeslaOAuthError.missingAppCredentials
        }
        let state = randomURLSafe(32)
        let verifier = randomURLSafe(64)
        let challenge = pkceChallenge(verifier)
        var components = URLComponents(url: TeslaOneConfig.authorizeURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: TeslaOneConfig.redirectURI),
            URLQueryItem(name: "scope", value: TeslaOneConfig.oauthScopes),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "prompt_missing_scopes", value: "true"),
            URLQueryItem(name: "locale", value: "en-US"),
        ]
        guard let url = components.url else { throw TeslaOAuthError.invalidCallback }
        return TeslaOAuthSession(authorizationURL: url, state: state, codeVerifier: verifier)
    }

    static func isCallback(_ url: URL) -> Bool {
        guard let expected = URL(string: TeslaOneConfig.redirectURI) else { return false }
        return url.scheme == expected.scheme
            && url.host == expected.host
            && url.port == expected.port
            && url.path == expected.path
    }

    static func authorizationCode(from callback: URL, expectedState: String) throws -> String {
        guard isCallback(callback) else { throw TeslaOAuthError.invalidCallback }
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let values = Dictionary(uniqueKeysWithValues: items.compactMap { item -> (String, String)? in
            guard let value = item.value else { return nil }
            return (item.name, value)
        })
        if values["error"] != nil { throw TeslaOAuthError.denied }
        guard values["state"] == expectedState else { throw TeslaOAuthError.stateMismatch }
        guard let code = values["code"], !code.isEmpty else { throw TeslaOAuthError.missingCode }
        return code
    }

    static func exchange(code: String, verifier: String, region: TeslaRegion) async throws -> TeslaOAuthTokens {
        guard let clientID = TeslaCredentials.clientID, let clientSecret = TeslaCredentials.clientSecret else {
            throw TeslaOAuthError.missingAppCredentials
        }
        return try await tokenRequest([
            "grant_type": "authorization_code",
            "client_id": clientID,
            "client_secret": clientSecret,
            "code": code,
            "audience": region.baseURL.absoluteString,
            "redirect_uri": TeslaOneConfig.redirectURI,
            "code_verifier": verifier,
            "scope": TeslaOneConfig.oauthScopes,
        ])
    }

    static func refresh(refreshToken: String) async throws -> TeslaOAuthTokens {
        guard let clientID = TeslaCredentials.clientID else {
            throw TeslaOAuthError.missingAppCredentials
        }
        do {
            var tokens = try await tokenRequest([
                "grant_type": "refresh_token",
                "client_id": clientID,
                "refresh_token": refreshToken,
            ])
            if tokens.refreshToken == nil {
                tokens.refreshToken = refreshToken
            }
            return tokens
        } catch {
            throw TeslaOAuthError.refreshFailed
        }
    }

    static func validAccessToken() async throws -> String {
        if TeslaCredentials.accessTokenNeedsRefresh, let storedRefresh = TeslaCredentials.refreshToken {
            let tokens = try await refresh(refreshToken: storedRefresh)
            TeslaCredentials.save(tokens)
        }
        guard let token = TeslaCredentials.accessToken else {
            throw TeslaFleetError.missingToken
        }
        return token
    }

    static func registerPartner(region: TeslaRegion) async throws {
        guard let clientID = TeslaCredentials.clientID, let clientSecret = TeslaCredentials.clientSecret else {
            throw TeslaOAuthError.missingAppCredentials
        }
        let partner = try await tokenRequest([
            "grant_type": "client_credentials",
            "client_id": clientID,
            "client_secret": clientSecret,
            "audience": region.baseURL.absoluteString,
            "scope": TeslaOneConfig.oauthScopes,
        ])
        TeslaPartnerKey.prepare()
        try await TeslaPartnerKey.ensureHosted()
        guard let url = URL(string: "/api/1/partner_accounts", relativeTo: region.baseURL) else {
            throw TeslaOAuthError.partnerRegister("Could not build the Tesla partner registration URL.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(partner.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["domain": TeslaOneConfig.partnerDomain])
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if (200..<300).contains(status) { return }
        let message = String(data: data, encoding: .utf8) ?? "Partner registration failed."
        if message.localizedCaseInsensitiveContains("already") { return }
        throw TeslaOAuthError.partnerRegister("Tesla partner registration failed (\(status)): \(message)")
    }

    private static func tokenRequest(_ fields: [String: String]) async throws -> TeslaOAuthTokens {
        var request = URLRequest(url: TeslaOneConfig.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = form(fields)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard (200..<300).contains(status),
              let access = object?["access_token"] as? String,
              !access.isEmpty else {
            let detail = (object?["error_description"] as? String)
                ?? (object?["error"] as? String)
                ?? String(data: data, encoding: .utf8)
                ?? "Tesla token request failed."
            throw TeslaOAuthError.tokenExchange(detail)
        }
        let expiresIn = (object?["expires_in"] as? NSNumber)?.doubleValue ?? 28800
        return TeslaOAuthTokens(
            accessToken: access,
            refreshToken: object?["refresh_token"] as? String,
            expiresAt: Date().addingTimeInterval(expiresIn)
        )
    }

    private static func pkceChallenge(_ verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func randomURLSafe(_ length: Int) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        var bytes = [UInt8](repeating: 0, count: length)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return String(bytes.map { alphabet[Int($0) % alphabet.count] })
    }

    private static func form(_ fields: [String: String]) -> Data {
        let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+="))
        let body = fields.map { key, value in
            let encodedKey = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let encodedValue = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(encodedKey)=\(encodedValue)"
        }
        .joined(separator: "&")
        return Data(body.utf8)
    }
}
