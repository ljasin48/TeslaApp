import CryptoKit
import Foundation

enum TeslaVehicleProtocolError: LocalizedError {
    case missingKey
    case handshake(String)
    case command(String)

    var errorDescription: String? {
        switch self {
        case .missingKey:
            return "TeslaOne is missing its vehicle command key."
        case .handshake(let message), .command(let message):
            return message
        }
    }
}

struct TeslaVehicleSession {
    var domain: TeslaCommandDomain
    var sharedKey: Data
    var epoch: Data
    var counter: UInt32
    var clockTime: UInt32
    var clockCapturedAt: Date
    var supportsDetached: Bool
    var publicKey: Data
}

actor TeslaVehicleProtocol {
    static let shared = TeslaVehicleProtocol()

    private var sessions: [String: TeslaVehicleSession] = [:]

    func send(
        vin: String,
        domain: TeslaCommandDomain,
        payload: Data,
        token: String,
        region: TeslaRegion
    ) async throws {
        try await send(vin: vin, domain: domain, payload: payload, token: token, region: region, retry: true)
    }

    private func send(
        vin: String,
        domain: TeslaCommandDomain,
        payload: Data,
        token: String,
        region: TeslaRegion,
        retry: Bool
    ) async throws {
        let session = try await session(vin: vin, domain: domain, token: token, region: region)
        let signed = try authorize(vin: vin, payload: payload, session: session)
        sessions[sessionKey(vin, domain)] = signed.session
        let response = try await postSigned(vin: vin, message: signed.message, token: token, region: region)
        do {
            try handle(response: response, vin: vin, request: signed)
        } catch {
            if retry {
                sessions[sessionKey(vin, domain)] = nil
                try await send(vin: vin, domain: domain, payload: payload, token: token, region: region, retry: false)
                return
            }
            throw error
        }
    }

    private func session(
        vin: String,
        domain: TeslaCommandDomain,
        token: String,
        region: TeslaRegion
    ) async throws -> TeslaVehicleSession {
        if let cached = sessions[sessionKey(vin, domain)] {
            return cached
        }
        TeslaPartnerKey.prepare()
        guard let privateKey = TeslaPartnerKey.agreementPrivateKey() else {
            throw TeslaVehicleProtocolError.missingKey
        }
        let publicKey = privateKey.publicKey.x963Representation
        let routing = randomBytes(16)
        let uuid = randomBytes(16)
        var request = Data()
        request += TeslaProtobuf.messageField(6, TeslaProtobuf.varintField(1, domain.rawValue))
        request += TeslaProtobuf.messageField(7, TeslaProtobuf.bytesField(2, routing))
        request += TeslaProtobuf.messageField(14, TeslaProtobuf.bytesField(1, publicKey))
        request += TeslaProtobuf.bytesField(51, uuid)

        let responseData = try await postSigned(vin: vin, message: request, token: token, region: region)
        let fields = TeslaProtobufDecoder.fields(in: responseData)
        guard let sessionInfo = fields.first(where: { $0.number == 15 })?.bytes else {
            throw TeslaVehicleProtocolError.handshake("The car did not return command session info. Add the TeslaOne key to the car, then try again.")
        }
        let info = TeslaProtobufDecoder.fields(in: sessionInfo)
        if let status = info.first(where: { $0.number == 5 })?.varint, status == 1 {
            throw TeslaVehicleProtocolError.handshake("This car does not have the TeslaOne key yet. Add the key, then try the command again.")
        }
        guard let vehiclePublic = info.first(where: { $0.number == 2 })?.bytes,
              let epoch = info.first(where: { $0.number == 3 })?.bytes,
              let counter = info.first(where: { $0.number == 1 })?.varint,
              let clock = info.first(where: { $0.number == 4 })?.fixed32 else {
            throw TeslaVehicleProtocolError.handshake("TeslaOne could not read the car's command session.")
        }
        let sharedKey = try deriveSharedKey(privateKey: privateKey, vehiclePublic: vehiclePublic)
        try verifySessionInfo(
            vin: vin,
            uuid: uuid,
            sessionInfo: sessionInfo,
            sharedKey: sharedKey,
            signature: fields.first(where: { $0.number == 13 })?.bytes
        )
        let flags = UInt32(info.first(where: { $0.number == 7 })?.varint ?? 0)
        let session = TeslaVehicleSession(
            domain: domain,
            sharedKey: sharedKey,
            epoch: epoch,
            counter: UInt32(counter),
            clockTime: clock,
            clockCapturedAt: Date(),
            supportsDetached: (flags & 1) == 1,
            publicKey: publicKey
        )
        sessions[sessionKey(vin, domain)] = session
        return session
    }

    private func authorize(vin: String, payload: Data, session: TeslaVehicleSession) throws -> (message: Data, session: TeslaVehicleSession, signatureType: UInt8, tag: Data) {
        var session = session
        session.counter += 1
        let expires = session.clockTime + UInt32(Date().timeIntervalSince(session.clockCapturedAt)) + 12
        let flags: UInt32 = 1 << 1
        let routing = randomBytes(16)
        let uuid = randomBytes(16)

        let useDetached = session.domain == .infotainment && session.supportsDetached
        let signatureType: UInt8 = useDetached ? 10 : 8
        var metadata = Data()
        metadata += tlv(0, Data([signatureType]))
        metadata += tlv(1, Data([UInt8(session.domain.rawValue)]))
        metadata += tlv(2, Data(vin.utf8))
        metadata += tlv(3, session.epoch)
        metadata += tlv(4, uint32(expires))
        metadata += tlv(5, uint32(session.counter))
        metadata += tlv(7, uint32(flags))

        var message = Data()
        message += TeslaProtobuf.messageField(6, TeslaProtobuf.varintField(1, session.domain.rawValue))
        message += TeslaProtobuf.messageField(7, TeslaProtobuf.bytesField(2, routing))
        message += TeslaProtobuf.varintField(52, UInt64(flags))
        message += TeslaProtobuf.bytesField(51, uuid)

        var signature = TeslaProtobuf.messageField(1, TeslaProtobuf.bytesField(1, session.publicKey))
        let tag: Data
        if useDetached {
            let split = TeslaCommandPayload.splitDetached(payload)
            metadata += tlv(10, split.prefix)
            metadata.append(0xFF)
            let nonce = randomBytes(12)
            let sealed = try AES.GCM.seal(split.inner, using: SymmetricKey(data: session.sharedKey), nonce: AES.GCM.Nonce(data: nonce), authenticating: Data(SHA256.hash(data: metadata)))
            tag = Data(sealed.tag)
            message += TeslaProtobuf.bytesField(10, sealed.ciphertext)
            var detached = Data()
            detached += TeslaProtobuf.bytesField(1, nonce)
            detached += TeslaProtobuf.varintField(2, UInt64(session.counter))
            detached += TeslaProtobuf.fixed32Field(3, expires)
            detached += TeslaProtobuf.bytesField(4, tag)
            detached += TeslaProtobuf.bytesField(5, split.prefix)
            signature += TeslaProtobuf.messageField(10, detached)
        } else {
            metadata.append(0xFF)
            message += TeslaProtobuf.bytesField(10, payload)
            let hmacKey = HMAC<SHA256>.authenticationCode(for: Data("authenticated command".utf8), using: SymmetricKey(data: session.sharedKey))
            var macInput = metadata
            macInput += payload
            tag = Data(HMAC<SHA256>.authenticationCode(for: macInput, using: SymmetricKey(data: Data(hmacKey))))
            var hmac = Data()
            hmac += TeslaProtobuf.bytesField(1, session.epoch)
            hmac += TeslaProtobuf.varintField(2, UInt64(session.counter))
            hmac += TeslaProtobuf.fixed32Field(3, expires)
            hmac += TeslaProtobuf.bytesField(4, tag)
            signature += TeslaProtobuf.messageField(8, hmac)
        }
        message += TeslaProtobuf.messageField(13, signature)
        return (message, session, signatureType, tag)
    }

    private func handle(response: Data, vin: String, request: (message: Data, session: TeslaVehicleSession, signatureType: UInt8, tag: Data)) throws {
        let fields = TeslaProtobufDecoder.fields(in: response)
        if let status = fields.first(where: { $0.number == 12 })?.bytes,
           let fault = TeslaProtobufDecoder.firstVarint(status, field: 2),
           fault != 0 {
            throw TeslaVehicleProtocolError.command(faultMessage(fault))
        }
        guard var payload = fields.first(where: { $0.number == 10 })?.bytes else { return }
        if let signature = fields.first(where: { $0.number == 13 })?.bytes,
           let responseSig = TeslaProtobufDecoder.firstBytes(signature, field: 9) {
            payload = try decryptResponse(
                payload: payload,
                signature: responseSig,
                vin: vin,
                session: request.session,
                requestType: request.signatureType,
                requestTag: request.tag,
                flags: UInt32(fields.first(where: { $0.number == 52 })?.varint ?? 0),
                fault: 0
            )
        }
        if request.session.domain == .infotainment {
            if let action = TeslaProtobufDecoder.firstBytes(payload, field: 1),
               let result = TeslaProtobufDecoder.firstVarint(action, field: 1),
               result != 0 {
                let reason = TeslaProtobufDecoder.firstBytes(action, field: 2).flatMap { TeslaProtobufDecoder.firstBytes($0, field: 1) }
                let text = reason.flatMap { String(data: $0, encoding: .utf8) } ?? "The car rejected the command."
                throw TeslaVehicleProtocolError.command(text)
            }
        } else if let error = TeslaProtobufDecoder.firstBytes(payload, field: 46) {
            let text = TeslaProtobufDecoder.firstBytes(error, field: 1).flatMap { String(data: $0, encoding: .utf8) } ?? "The car rejected the command."
            throw TeslaVehicleProtocolError.command(text)
        }
    }

    private func decryptResponse(
        payload: Data,
        signature: Data,
        vin: String,
        session: TeslaVehicleSession,
        requestType: UInt8,
        requestTag: Data,
        flags: UInt32,
        fault: UInt32
    ) throws -> Data {
        guard let nonce = TeslaProtobufDecoder.firstBytes(signature, field: 1),
              let counter = TeslaProtobufDecoder.firstVarint(signature, field: 2),
              let tag = TeslaProtobufDecoder.firstBytes(signature, field: 3) else {
            throw TeslaVehicleProtocolError.command("TeslaOne could not decrypt the car's response.")
        }
        var requestHash = Data([requestType])
        requestHash += requestTag
        if session.domain == .vehicleSecurity {
            requestHash = requestHash.prefix(17)
        }
        var metadata = Data()
        metadata += tlv(0, Data([9]))
        metadata += tlv(1, Data([UInt8(session.domain.rawValue)]))
        metadata += tlv(2, Data(vin.utf8))
        metadata += tlv(5, uint32(UInt32(counter)))
        metadata += tlv(7, uint32(flags))
        metadata += tlv(8, requestHash)
        metadata += tlv(9, uint32(fault))
        metadata.append(0xFF)
        let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: nonce), ciphertext: payload, tag: tag)
        return try AES.GCM.open(box, using: SymmetricKey(data: session.sharedKey), authenticating: Data(SHA256.hash(data: metadata)))
    }

    private func verifySessionInfo(vin: String, uuid: Data, sessionInfo: Data, sharedKey: Data, signature: Data?) throws {
        guard let signature,
              let tag = TeslaProtobufDecoder.firstBytes(signature, field: 6).flatMap({ TeslaProtobufDecoder.firstBytes($0, field: 1) }) else {
            throw TeslaVehicleProtocolError.handshake("The car's command session was missing its authentication tag.")
        }
        let infoKey = HMAC<SHA256>.authenticationCode(for: Data("session info".utf8), using: SymmetricKey(data: sharedKey))
        var metadata = Data()
        metadata += tlv(0, Data([6]))
        metadata += tlv(2, Data(vin.utf8))
        metadata += tlv(6, uuid)
        metadata.append(0xFF)
        var input = metadata
        input += sessionInfo
        let expected = Data(HMAC<SHA256>.authenticationCode(for: input, using: SymmetricKey(data: Data(infoKey))))
        guard expected == tag else {
            throw TeslaVehicleProtocolError.handshake("The car's command session could not be verified.")
        }
    }

    private func deriveSharedKey(privateKey: P256.KeyAgreement.PrivateKey, vehiclePublic: Data) throws -> Data {
        let peer = try P256.KeyAgreement.PublicKey(x963Representation: vehiclePublic)
        let secret = try privateKey.sharedSecretFromKeyAgreement(with: peer)
        let raw = secret.withUnsafeBytes { Data($0) }
        return Data(Insecure.SHA1.hash(data: raw).prefix(16))
    }

    private func postSigned(vin: String, message: Data, token: String, region: TeslaRegion) async throws -> Data {
        guard let url = URL(string: "/api/1/vehicles/\(vin)/signed_command", relativeTo: region.baseURL) else {
            throw TeslaFleetError.badResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["routable_message": message.base64EncodedString()])
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 408 {
            throw TeslaFleetError.http(408, "The car is asleep.")
        }
        if !(200..<300).contains(status) {
            throw TeslaFleetError.http(status, String(data: data, encoding: .utf8) ?? "Unknown error")
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard let encoded = json?["response"] as? String, let decoded = Data(base64Encoded: encoded) else {
            throw TeslaFleetError.decoding
        }
        return decoded
    }

    private func tlv(_ tag: UInt8, _ value: Data) -> Data {
        Data([tag, UInt8(value.count)]) + value
    }

    private func uint32(_ value: UInt32) -> Data {
        var be = value.bigEndian
        return withUnsafeBytes(of: &be) { Data($0) }
    }

    private func randomBytes(_ count: Int) -> Data {
        var data = Data(count: count)
        data.withUnsafeMutableBytes { buffer in
            _ = SecRandomCopyBytes(kSecRandomDefault, count, buffer.baseAddress!)
        }
        return data
    }

    private func sessionKey(_ vin: String, _ domain: TeslaCommandDomain) -> String {
        "\(vin).\(domain.rawValue)"
    }

    private func faultMessage(_ fault: UInt64) -> String {
        switch fault {
        case 3: return "This car does not have the TeslaOne key yet. Add the key, then try again."
        case 21: return "Mobile access is disabled on this car."
        default: return "The car rejected the command (\(fault))."
        }
    }
}
