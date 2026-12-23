import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: TeslaOneAppModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let message = model.snapshot.statusMessage {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(TeslaOneTheme.muted)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(TeslaOneTheme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    ForEach(model.snapshot.vehicles) { vehicle in
                        NavigationLink(value: vehicle) {
                            VehicleRowView(vehicle: vehicle, compact: false)
                        }
                        .buttonStyle(.plain)
                    }

                    ForEach(model.snapshot.solar) { site in
                        NavigationLink(value: site) {
                            SolarRowView(site: site, compact: false)
                        }
                        .buttonStyle(.plain)
                    }

                    if model.snapshot.vehicles.isEmpty && model.snapshot.solar.isEmpty {
                        Text("No Tesla products yet. Sign in with Tesla in Settings, or keep using sample data.")
                            .foregroundStyle(TeslaOneTheme.muted)
                    }
                }
                .padding(16)
            }
            .background(TeslaOneTheme.background.ignoresSafeArea())
            .navigationTitle("TeslaOne")
            .navigationDestination(for: VehicleSnapshot.self) { vehicle in
                VehicleDetailView(vehicle: vehicle)
            }
            .navigationDestination(for: SolarSnapshot.self) { site in
                SolarDetailView(site: site)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .refreshable {
                await model.refresh()
            }
            .overlay {
                if model.isRefreshing && model.snapshot.vehicles.isEmpty {
                    ProgressView()
                }
            }
        }
        .task {
            await model.refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await model.refresh() }
            }
        }
    }
}

struct VehicleDetailView: View {
    var vehicle: VehicleSnapshot

    var body: some View {
        List {
            Section(vehicle.model) {
                labeled("Battery", TeslaOneFormat.percent(vehicle.batteryPercent))
                labeled("Range", TeslaOneFormat.miles(vehicle.rangeMiles))
                labeled("Status", vehicle.activity.label)
                labeled("Lock", TeslaOneFormat.lock(vehicle.locked))
                labeled("Climate", vehicle.climateOn == true ? "On" : vehicle.climateOn == false ? "Off" : "—")
                labeled("Cabin", TeslaOneFormat.temperature(vehicle.insideTempF))
                labeled("Charge limit", TeslaOneFormat.percent(vehicle.chargeLimitPercent))
                labeled("Sentry", vehicle.sentryOn == true ? "On" : vehicle.sentryOn == false ? "Off" : "—")
            }
            if vehicle.activity == .charging {
                Section("Charging") {
                    labeled("Power", TeslaOneFormat.kilowatts(vehicle.chargingPowerKW))
                    labeled("Minutes to full", vehicle.minutesToFull.map(String.init) ?? "—")
                }
            }
        }
        .navigationTitle(vehicle.name)
        .scrollContentBackground(.hidden)
        .background(TeslaOneTheme.background.ignoresSafeArea())
    }

    private func labeled(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }
}

struct SolarDetailView: View {
    var site: SolarSnapshot

    var body: some View {
        List {
            Section("Right now") {
                labeled("Producing", TeslaOneFormat.kilowatts(site.solarKW))
                labeled("Home use", TeslaOneFormat.kilowatts(site.homeKW))
                labeled("Grid", gridText)
                if let battery = site.batteryPercent {
                    labeled("Battery", "\(battery)%")
                }
            }
            Section("Today") {
                labeled("Produced", TeslaOneFormat.kilowattHours(site.producedTodayKWh))
            }
        }
        .navigationTitle(site.name)
        .scrollContentBackground(.hidden)
        .background(TeslaOneTheme.background.ignoresSafeArea())
    }

    private var gridText: String {
        guard let grid = site.gridKW else { return "—" }
        if grid < 0 { return String(format: "Exporting %.1f kW", abs(grid)) }
        return String(format: "Importing %.1f kW", grid)
    }

    private func labeled(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var model: TeslaOneAppModel

    var body: some View {
        Form {
            Section("Tesla") {
                LabeledContent("Status", value: model.isConnected ? "Connected" : "Sample data")
                Picker("Region", selection: $model.region) {
                    ForEach(TeslaRegion.allCases) { region in
                        Text(region.title).tag(region)
                    }
                }
                TextField("Client ID", text: $model.clientIDDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Client secret", text: $model.clientSecretDraft)
                Button("Save app credentials") {
                    model.saveAppCredentials()
                }
                .disabled(!model.hasAppCredentials)
                Button(model.isSigningIn ? "Signing in…" : "Sign in with Tesla") {
                    model.startSignIn()
                }
                .disabled(!model.hasAppCredentials || model.isSigningIn)
                if model.isConnected {
                    Button("Register with Tesla") {
                        Task { await model.registerPartner() }
                    }
                }
                if let message = model.authMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if model.isConnected {
                    Button("Disconnect", role: .destructive) {
                        Task { await model.disconnect() }
                    }
                }
            }
            Section("Public key") {
                Text("TeslaOne hosts its public key at this address. On the Tesla developer app, set Allowed Origin to https://ljasin48.github.io.")
                Text(TeslaOneConfig.publicKeyURL.absoluteString)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
                Text(model.publicKeyPEM)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
            }
            Section("Redirect URI") {
                Text(TeslaOneConfig.redirectURI)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
                Text("Add this exact URI to Allowed Redirect URI(s) on the Tesla developer app. Keep the Home Assistant URI if you still use that integration.")
            }
            Section("How live data works") {
                Text("TeslaOne reads your cars and solar through Tesla’s Fleet API. A personal developer account includes a $10 monthly credit. The app does not wake a sleeping car just to refresh the widget.")
                Text("Create an app at developer.tesla.com, paste the client ID and secret here, then sign in with Tesla. Tokens stay in the Keychain on this iPhone and refresh automatically.")
            }
            Section("Widget") {
                Text("Add the TeslaOne widget and choose Large. On iOS 27 you can also use the extra-large portrait size. The widget shows both cars and solar together.")
            }
            Section("Manual token") {
                SecureField("Fleet API access token", text: $model.tokenDraft)
                Button("Save and refresh") {
                    Task { await model.saveConnection() }
                }
                .disabled(model.tokenDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .navigationTitle("Settings")
        .sheet(item: Binding(
            get: { model.signInSession.map(SignInSheet.init) },
            set: { if $0 == nil { model.cancelSignIn() } }
        )) { sheet in
            TeslaSignInView(
                session: sheet.session,
                onCallback: { url in
                    Task { await model.finishSignIn(callback: url) }
                },
                onCancel: { model.cancelSignIn() }
            )
        }
    }
}

private struct SignInSheet: Identifiable {
    var session: TeslaOAuthSession
    var id: String { session.state }
}
