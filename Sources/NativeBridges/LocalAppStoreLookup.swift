import Foundation

public struct LocalAppStoreMeta: Codable, Sendable, Equatable {
    public let bundleID: String
    public let foundInStore: Bool
    public let delisted: Bool
    public let latestVersion: String?
    public let releaseDate: String?
    public let staleOverYear: Bool
    public let sellerName: String?
    public let trackViewURL: String?
    public let averageRating: Double?
}

private struct ITunesLookupResponse: Codable {
    let results: [ITunesTrack]
}

private struct ITunesTrack: Codable {
    let bundleId: String?
    let version: String?
    let currentVersionReleaseDate: String?
    let releaseDate: String?
    let sellerName: String?
    let trackViewUrl: String?
    let averageUserRating: Double?
}

private struct PersistedStoreCache: Codable {
    let fetchedAt: Date
    let items: [String: LocalAppStoreMeta]
}

/// 100% Zero-Server Direct Apple App Store Lookup with 24h local disk cache.
/// Privacy-strict: sends ONLY public `bundleId` directly to Apple's `itunes.apple.com/lookup`
/// (NEVER sends UDID, device name, disk sizes, or personal data; completely optional and works offline).
public actor LocalAppStoreLookup {
    private let session: URLSession
    private let cacheFileURL: URL

    public init() {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 6.0
        cfg.timeoutIntervalForResource = 12.0
        self.session = URLSession(configuration: cfg)

        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = caches.appendingPathComponent("com.nestclean.app", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.cacheFileURL = dir.appendingPathComponent("local-appstore-lookup.json")
    }

    public func loadCached() -> [String: LocalAppStoreMeta] {
        guard let data = try? Data(contentsOf: cacheFileURL),
              let cached = try? JSONDecoder().decode(PersistedStoreCache.self, from: data),
              Date().timeIntervalSince(cached.fetchedAt) < 24 * 3600 else {
            return [:]
        }
        return cached.items
    }

    /// Queries Apple's public iTunes Lookup API directly in chunks of 25 bundle IDs and merges into 24h local cache.
    public func lookup(bundleIDs: [String], country: String = "cn", forceRefresh: Bool = false) async -> [String: LocalAppStoreMeta] {
        var result = forceRefresh ? [:] : loadCached()
        let missing = Array(Set(bundleIDs)).filter { !$0.isEmpty && result[$0] == nil }.sorted()
        guard !missing.isEmpty else { return result }

        let iso = ISO8601DateFormatter()
        let oneYearAgo = Date().addingTimeInterval(-365 * 24 * 3600)

        for chunkStart in stride(from: 0, to: missing.count, by: 25) {
            let chunkEnd = min(missing.count, chunkStart + 25)
            let chunk = Array(missing[chunkStart..<chunkEnd])
            var comps = URLComponents(string: "https://itunes.apple.com/lookup")
            comps?.queryItems = [
                URLQueryItem(name: "bundleId", value: chunk.joined(separator: ",")),
                URLQueryItem(name: "country", value: country),
            ]
            guard let url = comps?.url else { continue }
            guard let (data, resp) = try? await session.data(from: url),
                  let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let decoded = try? JSONDecoder().decode(ITunesLookupResponse.self, from: data) else {
                continue
            }

            var foundSet = Set<String>()
            for tr in decoded.results {
                guard let bid = tr.bundleId, !bid.isEmpty else { continue }
                foundSet.insert(bid)
                let relStr = tr.currentVersionReleaseDate ?? tr.releaseDate
                let stale = relStr.flatMap { iso.date(from: $0) }.map { $0 < oneYearAgo } ?? false
                result[bid] = LocalAppStoreMeta(
                    bundleID: bid,
                    foundInStore: true,
                    delisted: false,
                    latestVersion: tr.version,
                    releaseDate: relStr,
                    staleOverYear: stale,
                    sellerName: tr.sellerName,
                    trackViewURL: tr.trackViewUrl,
                    averageRating: tr.averageUserRating
                )
            }
            for bid in chunk where !foundSet.contains(bid) {
                result[bid] = LocalAppStoreMeta(
                    bundleID: bid,
                    foundInStore: false,
                    delisted: true,
                    latestVersion: nil,
                    releaseDate: nil,
                    staleOverYear: false,
                    sellerName: nil,
                    trackViewURL: nil,
                    averageRating: nil
                )
            }
        }

        if let raw = try? JSONEncoder().encode(PersistedStoreCache(fetchedAt: Date(), items: result)) {
            try? raw.write(to: cacheFileURL, options: .atomic)
        }
        return result
    }
}
