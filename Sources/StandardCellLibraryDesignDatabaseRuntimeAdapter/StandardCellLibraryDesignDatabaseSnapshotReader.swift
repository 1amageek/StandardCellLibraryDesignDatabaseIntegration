import CircuiteFoundation
import DesignDatabaseCore
import DesignDatabaseRuntime
import PDKDesignDatabaseSchema
import StandardCellLibraryDesignDatabaseSchema

public struct StandardCellLibraryDesignDatabaseSnapshotReader:
    StandardCellLibraryDesignDatabaseReading,
    Sendable
{
    public init() {}

    public func readState(
        from snapshot: any DesignReadSnapshot,
        budget: StandardCellLibraryReadBudget
    ) async throws -> StandardCellLibrarySnapshotState {
        let library = try await readLibrary(from: snapshot, budget: budget)
        guard let library else {
            return StandardCellLibrarySnapshotState(
                library: nil,
                invalidation: nil
            )
        }
        let pdkFacetID = try PDKDatabaseFacet.process.designFacetID
        let actualPDKRoot = snapshot.facetRoots.first(where: {
            $0.facetID == pdkFacetID
        })?.digest
        let invalidation: StandardCellLibraryFacetInvalidation?
        if let actualPDKRoot {
            invalidation = actualPDKRoot == library.sourcePDK.sourceRootDigest
                ? nil
                : StandardCellLibraryFacetInvalidation(
                    observedRevision: snapshot.revision,
                    sourceBinding: library.sourcePDK,
                    actualSourceRootDigest: actualPDKRoot,
                    reason: .sourceRootChanged
                )
        } else {
            invalidation = StandardCellLibraryFacetInvalidation(
                observedRevision: snapshot.revision,
                sourceBinding: library.sourcePDK,
                actualSourceRootDigest: nil,
                reason: .sourceFacetMissing
            )
        }
        return StandardCellLibrarySnapshotState(
            library: library,
            invalidation: invalidation
        )
    }

    public func readLibrary(
        from snapshot: any DesignReadSnapshot,
        budget: StandardCellLibraryReadBudget
    ) async throws -> StandardCellLibraryState? {
        let facetID = try StandardCellLibraryDatabaseFacet.library.designFacetID
        guard let expectedRoot = snapshot.facetRoots.first(where: {
            $0.facetID == facetID
        })?.digest else {
            return nil
        }
        guard let runtimeSnapshot = snapshot as? DesignDatabaseRuntimeSnapshot else {
            throw StandardCellLibraryReadError.unsupportedSnapshotImplementation
        }
        return try await runtimeSnapshot.withRuntimeReads(
            maximumReadCount: try budget.runtimeReadCount
        ) { reads in
            try await StandardCellLibraryDatabaseRuntimeStateReader().read(
                expectedRoot: expectedRoot,
                from: reads,
                budget: budget
            )
        }
    }
}
