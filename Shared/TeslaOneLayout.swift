import Foundation
import WidgetKit

struct TeslaOneLayout: Codable, Equatable {
    var order: [String]
    var hidden: [String]

    static let empty = TeslaOneLayout(order: [], hidden: [])

    func isHidden(_ id: String) -> Bool {
        hidden.contains(id)
    }
}

enum TeslaOneProduct: Identifiable, Hashable {
    case vehicle(VehicleSnapshot)
    case solar(SolarSnapshot)

    var id: String {
        switch self {
        case .vehicle(let vehicle): return vehicle.id
        case .solar(let site): return site.id
        }
    }

    var name: String {
        switch self {
        case .vehicle(let vehicle): return vehicle.name
        case .solar(let site): return site.name
        }
    }

    var kindLabel: String {
        switch self {
        case .vehicle(let vehicle): return vehicle.model
        case .solar: return "Solar"
        }
    }
}

enum TeslaOneLayoutStore {
    static func load() -> TeslaOneLayout {
        guard let data = TeslaOneStore.defaults.data(forKey: TeslaOneConfig.layoutKey),
              let layout = try? JSONDecoder().decode(TeslaOneLayout.self, from: data) else {
            return .empty
        }
        return layout
    }

    static func save(_ layout: TeslaOneLayout, reloadWidget: Bool = true) {
        if let data = try? JSONEncoder().encode(layout) {
            TeslaOneStore.defaults.set(data, forKey: TeslaOneConfig.layoutKey)
        }
        if reloadWidget {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    static func products(from snapshot: TeslaOneSnapshot, includeHidden: Bool = false) -> [TeslaOneProduct] {
        let layout = resolved(with: snapshot)
        let items = snapshot.vehicles.map(TeslaOneProduct.vehicle) + snapshot.solar.map(TeslaOneProduct.solar)
        let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        return layout.order.compactMap { id in
            guard let product = byID[id] else { return nil }
            if !includeHidden && layout.isHidden(id) { return nil }
            return product
        }
    }

    static func resolved(with snapshot: TeslaOneSnapshot) -> TeslaOneLayout {
        var layout = load()
        let ids = snapshot.vehicles.map(\.id) + snapshot.solar.map(\.id)
        for id in ids where !layout.order.contains(id) {
            layout.order.append(id)
        }
        layout.order.removeAll { !ids.contains($0) }
        layout.hidden.removeAll { !ids.contains($0) }
        return layout
    }

    static func reconciled(with snapshot: TeslaOneSnapshot) -> TeslaOneLayout {
        let layout = resolved(with: snapshot)
        if layout != load() {
            save(layout, reloadWidget: false)
        }
        return layout
    }

    static func setHidden(_ id: String, hidden: Bool) {
        var layout = load()
        if hidden {
            if !layout.hidden.contains(id) { layout.hidden.append(id) }
        } else {
            layout.hidden.removeAll { $0 == id }
        }
        save(layout)
    }

    static func move(from source: IndexSet, to destination: Int, snapshot: TeslaOneSnapshot) {
        var layout = reconciled(with: snapshot)
        let moving = source.sorted().map { layout.order[$0] }
        for index in source.sorted(by: >) {
            layout.order.remove(at: index)
        }
        let insertAt = destination - source.filter { $0 < destination }.count
        layout.order.insert(contentsOf: moving, at: min(max(insertAt, 0), layout.order.count))
        save(layout)
    }
}
