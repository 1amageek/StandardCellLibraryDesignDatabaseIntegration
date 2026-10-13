import CircuiteFoundation
import StandardCellLibraryDesignDatabaseSchema

public enum StandardCellLibraryReadError: Error, Sendable, Hashable {
    case unsupportedSnapshotImplementation
    case invalidBudget
    case pageBudgetExceeded(limit: Int)
    case documentByteBudgetExceeded(limit: Int, requested: UInt64)
    case missingFacetPages
    case inconsistentPageMetadata
    case nonContiguousPages
    case byteCountMismatch(expected: UInt64, actual: UInt64)
    case facetRootMismatch(expected: ContentDigest, actual: ContentDigest)
    case decodeFailed(StandardCellLibraryDatabaseSchemaError)
}
