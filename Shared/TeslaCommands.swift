import Foundation

enum TeslaCommandDomain: UInt64 {
    case vehicleSecurity = 2
    case infotainment = 3
}

enum TeslaVehicleCommand: String, CaseIterable, Identifiable {
    case wake
    case lock
    case unlock
    case climateOn
    case climateOff
    case chargeStart
    case chargeStop
    case chargePortOpen
    case chargePortClose
    case sentryOn
    case sentryOff
    case flashLights
    case honk
    case frunk
    case trunk
    case ventWindows
    case closeWindows

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wake: return "Wake"
        case .lock: return "Lock"
        case .unlock: return "Unlock"
        case .climateOn: return "Climate on"
        case .climateOff: return "Climate off"
        case .chargeStart: return "Start charging"
        case .chargeStop: return "Stop charging"
        case .chargePortOpen: return "Open charge port"
        case .chargePortClose: return "Close charge port"
        case .sentryOn: return "Sentry on"
        case .sentryOff: return "Sentry off"
        case .flashLights: return "Flash lights"
        case .honk: return "Honk"
        case .frunk: return "Open frunk"
        case .trunk: return "Open trunk"
        case .ventWindows: return "Vent windows"
        case .closeWindows: return "Close windows"
        }
    }

    var domain: TeslaCommandDomain {
        switch self {
        case .lock, .unlock, .frunk, .trunk, .wake:
            return .vehicleSecurity
        default:
            return .infotainment
        }
    }

    var payload: Data {
        switch self {
        case .wake:
            return TeslaProtobuf.varintField(2, 30)
        case .unlock:
            return TeslaProtobuf.varintField(2, 0)
        case .lock:
            return TeslaProtobuf.varintField(2, 1)
        case .frunk:
            return TeslaProtobuf.messageField(4, TeslaProtobuf.varintField(6, 1))
        case .trunk:
            return TeslaProtobuf.messageField(4, TeslaProtobuf.varintField(5, 1))
        case .climateOn:
            return infotainment(10, TeslaProtobuf.boolField(1, true))
        case .climateOff:
            return infotainment(10, TeslaProtobuf.boolField(1, false))
        case .chargeStart:
            return infotainment(6, TeslaProtobuf.messageField(2, Data()))
        case .chargeStop:
            return infotainment(6, TeslaProtobuf.messageField(5, Data()))
        case .chargePortOpen:
            return infotainment(62, Data())
        case .chargePortClose:
            return infotainment(61, Data())
        case .sentryOn:
            return infotainment(30, TeslaProtobuf.boolField(1, true))
        case .sentryOff:
            return infotainment(30, TeslaProtobuf.boolField(1, false))
        case .flashLights:
            return infotainment(26, Data())
        case .honk:
            return infotainment(27, Data())
        case .ventWindows:
            return infotainment(34, TeslaProtobuf.messageField(3, Data()))
        case .closeWindows:
            return infotainment(34, TeslaProtobuf.messageField(4, Data()))
        }
    }

    private func infotainment(_ field: Int, _ body: Data) -> Data {
        TeslaProtobuf.messageField(2, TeslaProtobuf.messageField(field, body))
    }
}

enum TeslaCommandPayload {
    static func setChargeLimit(_ percent: Int) -> Data {
        TeslaProtobuf.messageField(2, TeslaProtobuf.messageField(5, TeslaProtobuf.varintField(1, UInt64(percent))))
    }

    static func setTemps(celsius: Float) -> Data {
        var body = TeslaProtobuf.floatField(6, celsius)
        body += TeslaProtobuf.floatField(7, celsius)
        return TeslaProtobuf.messageField(2, TeslaProtobuf.messageField(14, body))
    }

    static func splitDetached(_ payload: Data) -> (prefix: Data, inner: Data) {
        let fields = TeslaProtobufDecoder.fields(in: payload)
        guard fields.count == 1, let field = fields.first, field.wire == 2 else {
            return (payload, Data())
        }
        let nested = TeslaProtobufDecoder.fields(in: field.bytes)
        if nested.count == 1, nested[0].wire == 2 {
            let split = splitDetached(field.bytes)
            return (TeslaProtobuf.messageField(field.number, split.prefix), split.inner)
        }
        return (TeslaProtobuf.messageField(field.number, Data()), field.bytes)
    }
}
