import Foundation

/// Apple's public iTunes Search API. Needs no account.
public struct Catalog: Sendable {
    public enum Failure: LocalizedError {
        case badResponse(Int)
        public var errorDescription: String? {
            switch self {
            case .badResponse(403), .badResponse(429):
                "The App Store is limiting searches right now. Try again in a minute."
            case .badResponse(let code):
                "The App Store search service returned an error (\(code))."
            }
        }
    }

    private let session: URLSession
    public init(session: URLSession = .shared) { self.session = session }

    public func search(_ term: String, family: DeviceFamily, country: String) async throws -> [StoreApp] {
        try await fetch(path: "search", query: [
            "term": term, "media": "software", "entity": family.searchEntity,
            "limit": "100", "country": country,
        ])
    }

    public func lookup(ids: [Int], country: String) async throws -> [StoreApp] {
        guard !ids.isEmpty else { return [] }
        return try await fetch(path: "lookup", query: [
            "id": ids.map(String.init).joined(separator: ","), "country": country,
        ])
    }

    private func fetch(path: String, query: [String: String]) async throws -> [StoreApp] {
        var components = URLComponents(string: "https://itunes.apple.com/\(path)")!
        components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // URLComponents leaves "+" alone, but servers read it as a space ("C++").
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        let (data, response) = try await session.contents(of: components.url!)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw Failure.badResponse(http.statusCode)
        }
        return try Self.decode(data)
    }

    static func decode(_ data: Data) throws -> [StoreApp] {
        var seen = Set<Int>()
        return try JSONDecoder().decode(Response.self, from: data).results
            .compactMap(\.app)
            .filter { seen.insert($0.id).inserted }
    }

    private struct Response: Decodable { let results: [Item] }

    private struct Item: Decodable {
        let trackId: Int?
        let bundleId: String?
        let trackName: String?
        let artistName: String?
        let version: String?
        let price: Double?
        let formattedPrice: String?
        let fileSizeBytes: String?
        let artworkUrl100: URL?
        let artworkUrl512: URL?
        let trackViewUrl: URL?
        let supportedDevices: [String]?

        var app: StoreApp? {
            guard let trackId, let bundleId, let trackName else { return nil }
            return StoreApp(
                id: trackId, bundleID: bundleId, name: trackName,
                developer: artistName ?? "", version: version ?? "",
                price: price ?? 0, formattedPrice: formattedPrice ?? "",
                sizeBytes: fileSizeBytes.flatMap { Int64($0) },
                artworkURL: artworkUrl512 ?? artworkUrl100, storeURL: trackViewUrl,
                runsOnMac: supportedDevices?.contains { $0.hasPrefix("MacDesktop") }
            )
        }
    }
}
