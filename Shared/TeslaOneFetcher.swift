import Foundation

actor TeslaOneFetcher {
    static let shared = TeslaOneFetcher()

    func refresh() async -> TeslaOneSnapshot {
        guard TeslaCredentials.isConnected else {
            let sample = SampleTeslaOne.snapshot()
            TeslaOneStore.save(sample)
            return sample
        }

        do {
            let token = try await TeslaOAuth.validAccessToken()
            let client = TeslaFleetClient(token: token, region: TeslaCredentials.region)
            let snapshot = try await client.fetchTeslaOne()
            TeslaOneStore.save(snapshot)
            return snapshot
        } catch let error as TeslaFleetError {
            if case .http(let code, _) = error, code == 401, let refresh = TeslaCredentials.refreshToken {
                do {
                    let tokens = try await TeslaOAuth.refresh(refreshToken: refresh)
                    TeslaCredentials.save(tokens)
                    let client = TeslaFleetClient(token: tokens.accessToken, region: TeslaCredentials.region)
                    let snapshot = try await client.fetchTeslaOne()
                    TeslaOneStore.save(snapshot)
                    return snapshot
                } catch {
                    return failureSnapshot(error)
                }
            }
            if case .http(let code, _) = error, code == 412 {
                do {
                    try await TeslaOAuth.registerPartner(region: TeslaCredentials.region)
                    let token = try await TeslaOAuth.validAccessToken()
                    let client = TeslaFleetClient(token: token, region: TeslaCredentials.region)
                    let snapshot = try await client.fetchTeslaOne()
                    TeslaOneStore.save(snapshot)
                    return snapshot
                } catch {
                    return failureSnapshot(error)
                }
            }
            return failureSnapshot(error)
        } catch {
            return failureSnapshot(error)
        }
    }

    private func failureSnapshot(_ error: Error) -> TeslaOneSnapshot {
        if var cached = TeslaOneStore.load(), cached.source == .live {
            cached.statusMessage = error.localizedDescription
            cached.updatedAt = Date()
            TeslaOneStore.save(cached)
            return cached
        }
        var sample = SampleTeslaOne.snapshot()
        sample.statusMessage = error.localizedDescription
        TeslaOneStore.save(sample)
        return sample
    }
}
