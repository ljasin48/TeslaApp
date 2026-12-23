import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: TeslaOneAppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var isEditingLayout = false

    var body: some View {
        NavigationStack {
            Group {
                if model.isConnected {
                    dashboard
                } else {
                    SignInLandingView()
                }
            }
            .background(TeslaOneTheme.background.ignoresSafeArea())
            .navigationTitle("TeslaOne")
            .navigationDestination(for: VehicleSnapshot.self) { vehicle in
                VehicleDetailView(vehicleID: vehicle.id)
            }
            .navigationDestination(for: SolarSnapshot.self) { site in
                SolarDetailView(siteID: site.id)
            }
            .toolbar {
                if model.isConnected {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(isEditingLayout ? "Done" : "Edit") {
                            isEditingLayout.toggle()
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
        }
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
        .task {
            await model.refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await model.refresh() }
            }
        }
        .onChange(of: model.isConnected) { _, connected in
            if connected {
                Task { await model.refresh() }
            }
        }
    }

    private var dashboard: some View {
        Group {
            if isEditingLayout {
                layoutEditor
            } else {
                productList
            }
        }
        .overlay {
            if model.isRefreshing && model.snapshot.vehicles.isEmpty {
                ProgressView()
            }
        }
    }

    private var productList: some View {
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

                ForEach(model.visibleProducts) { product in
                    switch product {
                    case .vehicle(let vehicle):
                        NavigationLink(value: vehicle) {
                            VehicleRowView(vehicle: vehicle, compact: false)
                        }
                        .buttonStyle(.plain)
                        .id("\(vehicle.id)-\(model.paint(for: vehicle.id).rawValue)-\(vehicle.exteriorColor ?? "")")
                    case .solar(let site):
                        NavigationLink(value: site) {
                            SolarRowView(site: site, compact: false)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if model.visibleProducts.isEmpty {
                    Text(model.allProducts.isEmpty ? "No Tesla products yet." : "All products are hidden. Tap Edit to show them.")
                        .foregroundStyle(TeslaOneTheme.muted)
                }
            }
            .padding(16)
        }
        .refreshable {
            await model.refresh()
        }
    }

    private var layoutEditor: some View {
        List {
            Section {
                ForEach(model.allProducts) { product in
                    HStack {
                        Image(systemName: productIcon(product))
                            .foregroundStyle(.white)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(product.name)
                                .foregroundStyle(.white)
                            Text(product.kindLabel)
                                .font(.caption)
                                .foregroundStyle(TeslaOneTheme.muted)
                        }
                        Spacer()
                        Toggle("Show", isOn: Binding(
                            get: { !model.layout.isHidden(product.id) },
                            set: { model.setProductHidden(product.id, hidden: !$0) }
                        ))
                        .labelsHidden()
                        .tint(TeslaOneTheme.charge)
                    }
                    .listRowBackground(TeslaOneTheme.card)
                }
                .onMove { source, destination in
                    model.moveProducts(from: source, to: destination)
                }
            } footer: {
                Text("Drag to rearrange. Hidden products stay off the dashboard and the widget.")
                    .foregroundStyle(TeslaOneTheme.muted)
            }
        }
        .scrollContentBackground(.hidden)
        .environment(\.editMode, .constant(.active))
    }

    private func productIcon(_ product: TeslaOneProduct) -> String {
        switch product {
        case .vehicle: return "car.fill"
        case .solar: return "house.fill"
        }
    }
}

struct SignInLandingView: View {
    @EnvironmentObject private var model: TeslaOneAppModel

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Text("Sign in to see your cars and solar.")
                .font(.title3)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
            Button(model.isSigningIn ? "Signing in…" : "Sign in with Tesla") {
                model.startSignIn()
            }
            .buttonStyle(.borderedProminent)
            .tint(TeslaOneTheme.accent)
            .disabled(model.isSigningIn)
            if let message = model.authMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(TeslaOneTheme.muted)
                    .multilineTextAlignment(.center)
            }
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct VehicleDetailView: View {
    var vehicleID: String
    @EnvironmentObject private var model: TeslaOneAppModel
    @Environment(\.openURL) private var openURL
    @State private var chargeLimit = 80.0

    private var vehicle: VehicleSnapshot? {
        model.snapshot.vehicles.first(where: { $0.id == vehicleID })
    }

    var body: some View {
        List {
            if let vehicle {
                Section(vehicle.model) {
                    labeled("Battery", TeslaOneFormat.percent(vehicle.batteryPercent))
                    labeled("Range", TeslaOneFormat.miles(vehicle.rangeMiles))
                    labeled("Mileage", TeslaOneFormat.odometer(vehicle.odometerMiles))
                    labeled("Location", TeslaOneFormat.location(vehicle))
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
                Section("Key") {
                    Button("Add TeslaOne key") {
                        openURL(model.pairingURL(vin: vehicle.id))
                    }
                }
                Section("Commands") {
                    ForEach(TeslaVehicleCommand.allCases) { command in
                        Button(command.title) {
                            Task { await model.sendVehicleCommand(command, vin: vehicle.id) }
                        }
                        .disabled(model.isSendingCommand)
                    }
                }
                Section("Charge limit") {
                    Slider(value: $chargeLimit, in: 50...100, step: 1)
                    Button("Set to \(Int(chargeLimit))%") {
                        Task { await model.setChargeLimit(vin: vehicle.id, percent: Int(chargeLimit)) }
                    }
                    .disabled(model.isSendingCommand)
                }
                if let message = model.commandMessage {
                    Section {
                        Text(message).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(vehicle?.name ?? "Vehicle")
        .scrollContentBackground(.hidden)
        .background(TeslaOneTheme.background.ignoresSafeArea())
        .onAppear {
            if let limit = vehicle?.chargeLimitPercent {
                chargeLimit = Double(limit)
            }
        }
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
    var siteID: String
    @EnvironmentObject private var model: TeslaOneAppModel
    @State private var backupReserve = 20.0
    @State private var stormWatch = false
    @State private var operationMode = "self_consumption"

    private var site: SolarSnapshot? {
        model.snapshot.solar.first(where: { $0.id == siteID })
    }

    var body: some View {
        List {
            if let site {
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
                Section("Backup reserve") {
                    Slider(value: $backupReserve, in: 0...100, step: 1)
                    Button("Set to \(Int(backupReserve))%") {
                        Task { await model.setBackupReserve(siteID: site.id, percent: Int(backupReserve)) }
                    }
                    .disabled(model.isSendingCommand)
                }
                Section("Mode") {
                    Picker("Operation", selection: $operationMode) {
                        Text("Self-powered").tag("self_consumption")
                        Text("Time-based control").tag("autonomous")
                    }
                    Button("Save mode") {
                        Task { await model.setOperationMode(siteID: site.id, mode: operationMode) }
                    }
                    .disabled(model.isSendingCommand)
                    Toggle("Storm Watch", isOn: $stormWatch)
                    Button("Save Storm Watch") {
                        Task { await model.setStormMode(siteID: site.id, enabled: stormWatch) }
                    }
                    .disabled(model.isSendingCommand)
                }
                if let message = model.commandMessage {
                    Section {
                        Text(message).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(site?.name ?? "Solar")
        .scrollContentBackground(.hidden)
        .background(TeslaOneTheme.background.ignoresSafeArea())
        .task {
            await loadSiteInfo()
        }
    }

    private func loadSiteInfo() async {
        do {
            let token = try await TeslaOAuth.validAccessToken()
            let info = try await TeslaFleetClient(token: token, region: TeslaCredentials.region).energySiteInfo(siteID: siteID)
            if let reserve = info["backup_reserve_percent"] as? Int {
                backupReserve = Double(reserve)
            } else if let reserve = info["backup_reserve_percent"] as? Double {
                backupReserve = reserve
            }
            if let mode = info["default_real_mode"] as? String {
                operationMode = mode
            }
            if let storm = info["user_settings"] as? [String: Any],
               let enabled = storm["storm_mode_enabled"] as? Bool {
                stormWatch = enabled
            }
        } catch {
            model.commandMessage = error.localizedDescription
        }
    }

    private var gridText: String {
        guard let grid = site?.gridKW else { return "—" }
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
            if model.isConnected {
                Section("Dashboard") {
                    ForEach(model.allProducts) { product in
                        Toggle(product.name, isOn: Binding(
                            get: { !model.layout.isHidden(product.id) },
                            set: { model.setProductHidden(product.id, hidden: !$0) }
                        ))
                    }
                    .onMove { source, destination in
                        model.moveProducts(from: source, to: destination)
                    }
                }
                Section("Card colors") {
                    ForEach(model.snapshot.vehicles) { vehicle in
                        Picker(vehicle.name, selection: Binding(
                            get: { model.paint(for: vehicle.id) },
                            set: { model.setPaint($0, for: vehicle.id) }
                        )) {
                            ForEach(TeslaCardPaint.allCases) { paint in
                                Text(paint.title).tag(paint)
                            }
                        }
                    }
                }
            }
            Section("Tesla") {
                LabeledContent("Status", value: model.isConnected ? "Connected" : "Signed out")
                Picker("Region", selection: $model.region) {
                    ForEach(TeslaRegion.allCases) { region in
                        Text(region.title).tag(region)
                    }
                }
                if model.isConnected {
                    Button("Register with Tesla") {
                        Task { await model.registerPartner() }
                    }
                    if let message = model.authMessage {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Button("Disconnect", role: .destructive) {
                        Task { await model.disconnect() }
                    }
                }
            }
        }
        .navigationTitle("Settings")
        .toolbar {
            if model.isConnected && !model.allProducts.isEmpty {
                EditButton()
            }
        }
    }
}

private struct SignInSheet: Identifiable {
    var session: TeslaOAuthSession
    var id: String { session.state }
}
