import CircuiteFoundation
import DesignDatabaseCore

public enum StandardCellLibraryDatabaseFacet:
    String,
    Sendable,
    Hashable,
    Codable,
    CaseIterable
{
    case library = "standard-cell.library"

    public var designFacetID: DesignFacetID {
        get throws {
            try DesignFacetID(rawValue: rawValue)
        }
    }
}
