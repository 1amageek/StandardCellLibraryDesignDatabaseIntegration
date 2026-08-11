import StandardCellLibraryDesignDatabaseSchema

public struct StandardCellLibrarySnapshotState: Sendable, Hashable, Codable {
    public let library: StandardCellLibraryState?
    public let invalidation: StandardCellLibraryFacetInvalidation?

    public init(
        library: StandardCellLibraryState?,
        invalidation: StandardCellLibraryFacetInvalidation?
    ) {
        self.library = library
        self.invalidation = invalidation
    }

    public var isSemanticallyCurrent: Bool {
        invalidation == nil
    }
}
