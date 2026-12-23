import Foundation
import SwiftUI

@MainActor
final class TeslaOneAppModel: ObservableObject {
    @Published var snapshot: TeslaOneSnapshot
    @Published var layout: TeslaOneLayout
    @Published var paints: [String: TeslaCardPaint]
    @Published var isRefreshing = false
    @Published var isSigningIn = false
    @Published var region: TeslaRegion
    @Published var isConnected: Bool
    @Published var signInSession: TeslaOAuthSession?
    @Published var authMessage: String?
    @Published var commandMessage: String?
    @Published var isSendingCommand = false

    init() {
        TeslaCredentials.prepare()
        let loaded = TeslaOneStore.load() ?? SampleTeslaOne.snapshot()
        snapshot = loaded
        layout = TeslaOneLayoutStore.reconciled(with: loaded)
        paints = TeslaOneAppearanceStore.load()
        region = TeslaCredentials.region
        isConnected = TeslaCredentials.isConnected
    }

    func refresh() async {
        isRefreshing = true
        snapshot = await TeslaOneFetcher.shared.refresh()
        layout = TeslaOneLayoutStore.reconciled(with: snapshot)
        isConnected = TeslaCredentials.isConnected
        isRefreshing = false
    }

    var visibleProducts: [TeslaOneProduct] {
        TeslaOneLayoutStore.products(from: snapshot)
    }

    var allProducts: [TeslaOneProduct] {
        TeslaOneLayoutStore.products(from: snapshot, includeHidden: true)
    }

    func setProductHidden(_ id: String, hidden: Bool) {
        TeslaOneLayoutStore.setHidden(id, hidden: hidden)
        layout = TeslaOneLayoutStore.load()
    }

    func moveProducts(from source: IndexSet, to destination: Int) {
        TeslaOneLayoutStore.move(from: source, to: destination, snapshot: snapshot)
        layout = TeslaOneLayoutStore.load()
    }

    func paint(for vehicleID: String) -> TeslaCardPaint {
        paints[vehicleID] ?? .auto
    }

    func setPaint(_ paint: TeslaCardPaint, for vehicleID: String) {
        TeslaOneAppearanceStore.setPaint(paint, for: vehicleID)
        paints = TeslaOneAppearanceStore.load()
    }

    func startSignIn() {
        TeslaCredentials.prepare()
        TeslaCredentials.region = region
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

    func disconnect() async {
        TeslaCredentials.clearSession()
        isConnected = false
        authMessage = nil
        await refresh()
    }

    func sendVehicleCommand(_ command: TeslaVehicleCommand, vin: String) async {
        await runCommand {
            let token = try await TeslaOAuth.validAccessToken()
            let client = TeslaFleetClient(token: token, region: TeslaCredentials.region)
            try await client.sendVehicleCommand(vin: vin, command: command)
        }
    }

    func setChargeLimit(vin: String, percent: Int) async {
        await runCommand {
            let token = try await TeslaOAuth.validAccessToken()
            let client = TeslaFleetClient(token: token, region: TeslaCredentials.region)
            try await client.setChargeLimit(vin: vin, percent: percent)
        }
    }

    func setBackupReserve(siteID: String, percent: Int) async {
        await runCommand {
            let token = try await TeslaOAuth.validAccessToken()
            let client = TeslaFleetClient(token: token, region: TeslaCredentials.region)
            try await client.setBackupReserve(siteID: siteID, percent: percent)
        }
    }

    func setOperationMode(siteID: String, mode: String) async {
        await runCommand {
            let token = try await TeslaOAuth.validAccessToken()
            let client = TeslaFleetClient(token: token, region: TeslaCredentials.region)
            try await client.setOperationMode(siteID: siteID, mode: mode)
        }
    }

    func setStormMode(siteID: String, enabled: Bool) async {
        await runCommand {
            let token = try await TeslaOAuth.validAccessToken()
            let client = TeslaFleetClient(token: token, region: TeslaCredentials.region)
            try await client.setStormMode(siteID: siteID, enabled: enabled)
        }
    }

    func pairingURL(vin: String) -> URL {
        var components = URLComponents(url: TeslaOneConfig.virtualKeyURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "vin", value: vin)]
        return components.url ?? TeslaOneConfig.virtualKeyURL
    }

    private func runCommand(_ work: () async throws -> Void) async {
        isSendingCommand = true
        commandMessage = nil
        do {
            try await work()
            commandMessage = "Done."
            await refresh()
        } catch {
            commandMessage = error.localizedDescription
        }
        isSendingCommand = false
    }

    func registerPartner() async {
        TeslaCredentials.prepare()
        TeslaCredentials.region = region
        do {
            try await TeslaOAuth.registerPartner(region: region)
            authMessage = "Tesla partner registration succeeded."
            await refresh()
        } catch {
            authMessage = error.localizedDescription
        }
    }
}
