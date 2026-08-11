import CircuiteFoundation
import DesignDatabaseCore

public enum StandardCellLibraryDesignDatabaseSchema {
    public static let adapterVersion = "1.0.0"
    public static let bindingManifest = """
    lsi.standard-cell-library-design-database-schema/v1
    entity=StandardCellLibraryFacetPage
    directory=design-database/standard-cell-library-facets/{facetID}/{documentDigest}/pages
    fields=id,facetID,ordinal,pageCount,documentByteCount,documentDigest,payload
    facets=standard-cell.library
    sourceBinding=exact-base-revision+pdk.process+facet-root
    canonicalViews=locator-free-lef+mask+spice+liberty
    pageByteCount=65536
    """

    public static var schemaID: DesignSchemaID {
        get throws {
            try DesignSchemaID(rawValue: "lsi.standard-cell-library")
        }
    }
}
