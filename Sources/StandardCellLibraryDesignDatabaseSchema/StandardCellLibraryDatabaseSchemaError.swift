import PDKStandardViews

public enum StandardCellLibraryDatabaseSchemaError:
    Error,
    Sendable,
    Hashable
{
    case missingSourceArtifact(assetID: String)
    case sourceArtifactDescriptorMismatch(assetID: String)
    case emptyAssetID
    case negativeSemanticCount(assetID: String)
    case unsupportedSpiceExpression(assetID: String)
    case invalidTimingTableDimensions(assetID: String)
    case nonCanonicalViewSemantics(assetID: String)
    case unsupportedSchemaVersion(Int)
    case missingIdentity
    case invalidPDKSourceBinding(reason: String)
    case nonCanonicalViewOrdering
    case duplicateAssetID(String)
    case duplicateViewFormat(PDKStandardViewFormat)
    case missingRequiredView(PDKStandardViewFormat)
    case missingMaskView
    case encodingFailed(reason: String)
    case decodingFailed(reason: String)
    case nonCanonicalPayload
    case invalidPageByteCount(Int)
    case pageCountOverflow
}
