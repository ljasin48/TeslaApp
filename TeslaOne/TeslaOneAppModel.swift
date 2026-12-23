import Foundation
import SwiftUI

@MainActor
final class TeslaOneAppModel: ObservableObject {
    @Published var snapshot: TeslaOneSnapshot
    @Published var isRefreshing = false
    @Published var isSigningIn = false
    @Published var tokenDraft = ""
    @Published var clientIDDraft = TeslaCredentials.clientID ?? ""
    @Published var clientSecretDraft = TeslaCredentials.clientSecret ?? ""
    @Published var publicKeyPEM = TeslaPartnerKey.publicKeyPEM()
    @Published var region: TeslaRegion
    @Published var isConnected: Bool
    @Published var signInSession: TeslaOAuthSession?
    @Published var authMessage: String?

    init() {
        snapshot = TeslaOneStore.load() ?? SampleTeslaOne.snapshot()
        region = TeslaCredentials.region
        isConnected = TeslaCredentials.isConnected
        publicKeyPEM = TeslaPartnerKey.publicKeyPEM()
    }

    var hasAppCredentials: Bool {
        !clientIDDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !clientSecretDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func refresh() async {
        isRefreshing = true
        snapshot = await TeslaOneFetcher.shared.refresh()
        isConnected = TeslaCredentials.isConnected
        isRefreshing = false
    }

    func saveAppCredentials() {
        TeslaCredentials.region = region
        TeslaCredentials.clientID = clientIDDraft
        TeslaCredentials.clientSecret = clientSecretDraft
        authMessage = nil
    }

    func startSignIn() {
        saveAppCredentials()
        do {
            signInSession = try TeslaOAuth.startSession()
            authMessage = nil
        } catch {
            authMessage = error.localizedDescription
        }
    }

    func cancelSignIn() {
        signInSession = nil
        isSigningIn = false
    }

    func finishSignIn(callback: URL) async {
        guard let session = signInSession else { return }
        isSigningIn = true
        signInSession = nil
        do {
            let code = try TeslaOAuth.authorizationCode(from: callback, expectedState: session.state)
            let tokens = try await TeslaOAuth.exchange(code: code, verifier: session.codeVerifier, region: region)
            TeslaCredentials.save(tokens)
            do {
                try await TeslaOAuth.registerPartner(region: region)
            } catch {
                authMessage = error.localizedDescription
            }
            isConnected = TeslaCredentials.isConnected
            await refresh()
        } catch {
            authMessage = error.localizedDescription
        }
        isSigningIn = false
    }

    func saveConnection() async {
        TeslaCredentials.region = region
        TeslaCredentials.accessToken = tokenDraft
        TeslaCredentials.refreshToken = nil
        TeslaCredentials.expiresAt = nil
        tokenDraft = ""
        isConnected = TeslaCredentials.isConnected
        await refresh()
    }

    func disconnect() async {
        TeslaCredentials.clearSession()
        isConnected = false
        authMessage = nil
        await refresh()
    }

    func registerPartner() async {
        saveAppCredentials()
        do {
            try await TeslaOAuth.registerPartner(region: region)
            authMessage = "Tesla partner registration succeeded."
            await refresh()
        } catch {
            authMessage = error.localizedDescription
        }
    }
}
