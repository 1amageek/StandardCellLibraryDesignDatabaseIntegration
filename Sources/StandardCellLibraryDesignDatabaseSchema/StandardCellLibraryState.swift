import PDKDesignDatabaseSchema
import PDKStandardViews

public struct StandardCellLibraryState: Sendable, Hashable, Codable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let libraryID: String
    public let pdkProcessID: String
    public let pdkVersion: String
    public let sourcePDK: PDKDatabaseFacetSourceBinding
    public let views: [StandardCellLibraryView]
    public let metadata: [String: String]

    public init(
        libraryID: String,
        pdk: PDKDatabaseProcessState,
        sourcePDK: PDKDatabaseFacetSourceBinding,
        views: [StandardCellLibraryView],
        metadata: [String: String] = [:]
    ) throws(StandardCellLibraryDatabaseSchemaError) {
        schemaVersion = Self.currentSchemaVersion
        self.libraryID = libraryID
        pdkProcessID = pdk.processID
        pdkVersion = pdk.version
        self.sourcePDK = sourcePDK
        self.views = views.sorted(by: Self.viewOrder)
        self.metadata = metadata
        try validate()
    }

    public func validate() throws(StandardCellLibraryDatabaseSchemaError) {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw .unsupportedSchemaVersion(schemaVersion)
        }
        guard !libraryID.isEmpty,
              !pdkProcessID.isEmpty,
              !pdkVersion.isEmpty else {
            throw .missingIdentity
        }
        do {
            try sourcePDK.validate()
        } catch {
            throw .invalidPDKSourceBinding(reason: String(describing: error))
        }
        guard views == views.sorted(by: Self.viewOrder) else {
            throw .nonCanonicalViewOrdering
        }
        var assetIDs = Set<String>()
        var formats = Set<PDKStandardViewFormat>()
        for view in views {
            try view.validate()
            guard assetIDs.insert(view.assetID).inserted else {
                throw .duplicateAssetID(view.assetID)
            }
            guard formats.insert(view.format).inserted else {
                throw .duplicateViewFormat(view.format)
            }
        }
        for required in [
            PDKStandardViewFormat.lef,
            .spice,
            .liberty,
        ] where !formats.contains(required) {
            throw .missingRequiredView(required)
        }
        guard formats.contains(.gdsii) || formats.contains(.oasis) else {
            throw .missingMaskView
        }
    }

    private static func viewOrder(
        _ lhs: StandardCellLibraryView,
        _ rhs: StandardCellLibraryView
    ) -> Bool {
        (lhs.format.rawValue, lhs.assetID) < (rhs.format.rawValue, rhs.assetID)
    }
}
