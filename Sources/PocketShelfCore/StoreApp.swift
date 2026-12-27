import Foundation

/// An iPhone or iPad app as described by Apple's public catalogue.
public struct StoreApp: Identifiable, Equatable, Sendable {
    public let id: Int
    public let bundleID: String
    public let name: String
    public let developer: String
    public let version: String
    public let price: Double
    public let formattedPrice: String
    public let sizeBytes: Int64?
    public let artworkURL: URL?
    public let storeURL: URL?
    /// Whether the developer offers this app on Apple silicon Macs.
    /// `nil` when the catalogue has no entry (for example, delisted apps).
    public let runsOnMac: Bool?

    public init(
        id: Int, bundleID: String, name: String, developer: String = "", version: String = "",
        price: Double = 0, formattedPrice: String = "", sizeBytes: Int64? = nil,
        artworkURL: URL? = nil, storeURL: URL? = nil, runsOnMac: Bool? = nil
    ) {
        self.id = id
        self.bundleID = bundleID
        self.name = name
        self.developer = developer
        self.version = version
        self.price = price
        self.formattedPrice = formattedPrice
        self.sizeBytes = sizeBytes
        self.artworkURL = artworkURL
        self.storeURL = storeURL
        self.runsOnMac = runsOnMac
    }

    public var isFree: Bool { price == 0 }
}

public enum DeviceFamily: String, CaseIterable, Identifiable, Sendable {
    case iPhone, iPad
    public var id: Self { self }
    var searchEntity: String { self == .iPhone ? "software" : "iPadSoftware" }
}
