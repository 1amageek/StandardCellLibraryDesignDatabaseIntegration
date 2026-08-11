import CircuiteFoundation

public struct StandardCellLibraryFacetSourceBinding:
    Sendable,
    Hashable,
    Codable
{
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let sourceRevision: DesignRevisionReference
    public let sourceFacet: StandardCellLibraryDatabaseFacet
    public let sourceRootDigest: ContentDigest

    public init(
        sourceRevision: DesignRevisionReference,
        sourceFacet: StandardCellLibraryDatabaseFacet = .library,
        sourceRootDigest: ContentDigest
    ) throws(StandardCellLibraryDatabaseSchemaError) {
        guard sourceFacet == .library else {
            throw .missingIdentity
        }
        schemaVersion = Self.currentSchemaVersion
        self.sourceRevision = sourceRevision
        self.sourceFacet = sourceFacet
        self.sourceRootDigest = sourceRootDigest
    }

    public func validate() throws(StandardCellLibraryDatabaseSchemaError) {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw .unsupportedSchemaVersion(schemaVersion)
        }
        guard sourceFacet == .library else {
            throw .missingIdentity
        }
    }
}
