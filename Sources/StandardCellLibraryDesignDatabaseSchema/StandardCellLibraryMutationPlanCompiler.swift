import CircuiteFoundation
import CircuiteFoundationCrypto
import DesignDatabaseCore

public struct StandardCellLibraryMutationPlanCompiler: Sendable {
    public init() {}

    public func compile(
        _ state: StandardCellLibraryState,
        segmentID: DesignMutationPlanSegmentID,
        databaseID: DesignDatabaseID,
        baseRevision: DesignRevisionReference,
        designSchemaBundleDigest: ContentDigest,
        dependencyRootDigest: ContentDigest,
        semanticDependencyGraphDigest: ContentDigest,
        sourceEvidenceDigest: ContentDigest,
        maximumPDKValidationPageCount: UInt64 = 4_160
    ) throws -> DesignMutationPlan {
        let canonicalData = try StandardCellLibraryCanonicalCodec.encode(state)
        let payload = Array(canonicalData)
        let digester = SHA256ContentDigester()
        let payloadDigest = try DesignMutationPlanDigest.payload(
            payload,
            using: digester
        )
        let writeCount = try StandardCellLibraryCanonicalDocument.pageCount(
            forByteCount: canonicalData.count
        )
        let segment = try DesignMutationPlanSegment(
            id: segmentID,
            schemaID: try StandardCellLibraryDesignDatabaseSchema.schemaID,
            schemaVersion: .v1,
            adapterVersion: StandardCellLibraryDesignDatabaseSchema.adapterVersion,
            targetFacet: try StandardCellLibraryDatabaseFacet.library.designFacetID,
            payload: payload,
            payloadDigest: payloadDigest,
            expectedWriteCount: writeCount
        )
        let budget = try DesignMutationPlanBudget(
            maximumSegmentCount: 1,
            maximumPayloadByteCount: UInt64(canonicalData.count),
            maximumPreparedWriteCount: writeCount,
            maximumValidationReadCount: maximumPDKValidationPageCount
        )
        let planDigest = try DesignMutationPlanDigest.plan(
            databaseID: databaseID,
            baseRevision: baseRevision,
            designSchemaBundleDigest: designSchemaBundleDigest,
            dependencyRootDigest: dependencyRootDigest,
            semanticDependencyGraphDigest: semanticDependencyGraphDigest,
            sourceEvidenceDigest: sourceEvidenceDigest,
            budget: budget,
            segments: [segment],
            using: digester
        )
        return DesignMutationPlan(
            databaseID: databaseID,
            baseRevision: baseRevision,
            designSchemaBundleDigest: designSchemaBundleDigest,
            dependencyRootDigest: dependencyRootDigest,
            semanticDependencyGraphDigest: semanticDependencyGraphDigest,
            sourceEvidenceDigest: sourceEvidenceDigest,
            budget: budget,
            segments: [segment],
            planDigest: planDigest
        )
    }
}
