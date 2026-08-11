import CircuiteFoundation
import CircuiteFoundationCrypto
import CircuiteFoundationFoundation
import Database
import DesignDatabaseCore
import DesignDatabaseRuntime
import Foundation
import PDKCore
import PDKDesignDatabaseRuntimeAdapter
import PDKDesignDatabaseSchema
import PDKStandardViews
import StandardCellLibraryDesignDatabaseRuntimeAdapter
import StandardCellLibraryDesignDatabaseSchema
import Testing

@Suite("Standard-cell library DesignDatabase runtime")
struct StandardCellLibraryRuntimeTests {
    @Test("PDK-bound library round-trips and becomes stale after a PDK root change")
    func exactPDKBindingAndInvalidation() async throws {
        let fixture = try makeLibraryFixture()
        let harness = try await makeHarness()
        let handle = harness.handle
        let genesis = handle.genesisRevision

        let pdkReceipt = try await commitPDK(
            fixture.pdk,
            operation: "import-pdk-v1",
            segment: "pdk-v1",
            base: genesis,
            handle: handle
        )
        let library = try boundLibrary(
            fixture,
            revision: pdkReceipt.candidateRevision,
            facetRoots: pdkReceipt.facetRoots
        )
        let forgedLibrary = try replacingLEFSourceArtifact(
            in: library,
            pdk: fixture.pdk
        )
        let forgedPlan = try await libraryPlan(
            forgedLibrary,
            segment: "forged-standard-cell-library",
            base: pdkReceipt.candidateRevision,
            handle: handle
        )
        let forgedOperationID = try DesignDatabaseOperationID(
            rawValue: "import-forged-standard-cell-library"
        )
        let forgedSubmission = DesignCommitSubmission(
            operationID: forgedOperationID,
            plan: forgedPlan,
            requestDigest: try DesignMutationPlanDigest.request(
                operationID: forgedOperationID,
                planDigest: forgedPlan.planDigest,
                using: SHA256ContentDigester()
            )
        )
        switch try await handle.submit(forgedSubmission) {
        case .rejected(let rejection):
            guard case .validationFailed(let diagnostics, _) = rejection.reason else {
                Issue.record("The forged view rejection lacked typed diagnostics.")
                break
            }
            #expect(diagnostics.contains {
                $0.code.rawValue == "STANDARD_CELL_SOURCE_ARTIFACT_MISMATCH"
            })
        case .committed:
            Issue.record("A forged standard-cell source artifact was committed.")
        case .outcomeUnknown:
            Issue.record("The in-memory forged source outcome was unknown.")
        }
        let libraryReceipt = try await commitLibrary(
            library,
            operation: "import-standard-cell-library",
            segment: "standard-cell-library",
            base: pdkReceipt.candidateRevision,
            handle: handle
        )

        let currentSnapshot = try await handle.openSnapshot(
            at: libraryReceipt.candidateRevision
        )
        let currentPDK = try await PDKDesignDatabaseSnapshotReader().readProcess(
            from: currentSnapshot,
            budget: PDKDatabaseReadBudget()
        )
        let currentLibrary = try await StandardCellLibraryDesignDatabaseSnapshotReader()
            .readState(
                from: currentSnapshot,
                budget: StandardCellLibraryReadBudget()
            )
        #expect(currentPDK == fixture.pdk)
        #expect(currentLibrary.library == library)
        #expect(currentLibrary.invalidation == nil)
        #expect(currentLibrary.isSemanticallyCurrent)
        #expect(await currentSnapshot.close() == .closed)

        var changedManifest = try fixture.pdk.validationManifest()
        changedManifest.version = "1.0.1"
        let changedPDK = try PDKDatabaseProcessState(
            manifest: changedManifest,
            manifestArtifact: artifact(
                hexadecimalByte: "2f",
                kind: "pdk.technology",
                format: .json
            ),
            assetArtifacts: Dictionary(
                uniqueKeysWithValues: fixture.pdk.assets.map {
                    ($0.assetID, $0.content)
                }
            )
        )
        let changedPDKReceipt = try await commitPDK(
            changedPDK,
            operation: "import-pdk-v2",
            segment: "pdk-v2",
            base: libraryReceipt.candidateRevision,
            handle: handle
        )
        let changedPDKRoot = try facetRoot(
            .process,
            in: changedPDKReceipt.facetRoots
        )
        let staleSnapshot = try await handle.openSnapshot(
            at: changedPDKReceipt.candidateRevision
        )
        let staleState = try await StandardCellLibraryDesignDatabaseSnapshotReader()
            .readState(
                from: staleSnapshot,
                budget: StandardCellLibraryReadBudget()
            )
        #expect(staleState.library == library)
        #expect(staleState.invalidation?.reason == .sourceRootChanged)
        #expect(staleState.invalidation?.actualSourceRootDigest == changedPDKRoot)
        #expect(!staleState.isSemanticallyCurrent)
        #expect(await staleSnapshot.close() == .closed)

        let staleBinding = try PDKDatabaseFacetSourceBinding(
            sourceRevision: changedPDKReceipt.candidateRevision,
            sourceRootDigest: library.sourcePDK.sourceRootDigest
        )
        let staleImport = try StandardCellLibraryState(
            libraryID: library.libraryID,
            pdk: fixture.pdk,
            sourcePDK: staleBinding,
            views: library.views
        )
        let stalePlan = try await libraryPlan(
            staleImport,
            segment: "stale-standard-cell-library",
            base: changedPDKReceipt.candidateRevision,
            handle: handle
        )
        let staleOperationID = try DesignDatabaseOperationID(
            rawValue: "import-stale-standard-cell-library"
        )
        let staleSubmission = DesignCommitSubmission(
            operationID: staleOperationID,
            plan: stalePlan,
            requestDigest: try DesignMutationPlanDigest.request(
                operationID: staleOperationID,
                planDigest: stalePlan.planDigest,
                using: SHA256ContentDigester()
            )
        )
        switch try await handle.submit(staleSubmission) {
        case .rejected(let rejection):
            guard case .validationFailed(let diagnostics, _) = rejection.reason else {
                Issue.record("The stale standard-cell import lacked typed diagnostics.")
                break
            }
            #expect(diagnostics.contains {
                $0.code.rawValue == "STANDARD_CELL_PDK_ROOT_MISMATCH"
            })
            #expect(
                try await handle.commitStatus(
                    operation: rejection.operation,
                    requestDigest: staleSubmission.requestDigest
                ) == .rejected(rejection)
            )
        case .committed:
            Issue.record("The stale standard-cell import published a candidate.")
        case .outcomeUnknown:
            Issue.record("The in-memory stale standard-cell outcome was unknown.")
        }
        #expect(try await handle.resolve(.named(.main)) == genesis)
        #expect(await handle.close() == .closed)
        #expect(await harness.provider.close() == .closed)
    }

    private func makeHarness() async throws -> (
        provider: DesignDatabaseRuntimeProvider,
        handle: any DesignDatabaseHandle
    ) {
        let registration = try DesignDatabaseRuntimeRegistrationBuilder().build(
            schemaVersion: Schema.Version(1, 0, 0),
            contributions: [
                try PDKDesignDatabaseRuntimeAdapter().contribution(),
                try StandardCellLibraryDesignDatabaseRuntimeAdapter().contribution(),
            ]
        )
        let locator = try DesignDatabaseLocator(
            namespace: "tests",
            segments: ["standard-cell-integration"]
        )
        let databaseID = try DesignDatabaseID(high: 11, low: 12)
        let genesisRevisionID = DesignRevisionID(high: 0, low: 1)
        let subjectScopeID = try DesignAuthorizationSubjectScopeID(high: 13, low: 14)
        let operationID = try DesignDatabaseOperationID(
            rawValue: "create-standard-cell"
        )
        let capabilities = try DesignCapabilitySet([])
        let canonical = try DesignDatabaseRuntimeGenesisRequest(
            locator: locator,
            databaseID: databaseID,
            genesisRevisionID: genesisRevisionID,
            authorizationSubjectScopeID: subjectScopeID,
            operationID: operationID,
            declaredFeatureCapabilities: capabilities,
            initialSchemaBundle: registration.designSchemaBundle,
            registrationDigest: registration.registrationDigest
        )
        let provider = DesignDatabaseRuntimeProvider(
            registration: registration,
            containerProvider: StandardCellDatabaseTestContainerProvider(),
            authorizationSubjectScopeID: subjectScopeID,
            creationRequestedAuthorization: DesignDatabaseAuthorizationGrantSet([
                .read,
                .proposeCandidate,
                .inspectOwnOperationOutcome,
            ]),
            authorizer: StandardCellDatabaseTestAuthorizer()
        )
        let handle = try await provider.create(
            DesignDatabaseCreateRequest(
                locator: locator,
                databaseID: databaseID,
                genesisRevisionID: genesisRevisionID,
                operationID: operationID,
                initialSchemaBundle: registration.designSchemaBundle,
                declaredFeatureCapabilities: capabilities,
                requestDigest: canonical.requestDigest
            )
        )
        return (provider, handle)
    }

    private func commitPDK(
        _ state: PDKDatabaseProcessState,
        operation: String,
        segment: String,
        base: DesignRevisionReference,
        handle: any DesignDatabaseHandle
    ) async throws -> DesignCommitReceipt {
        let snapshot = try await handle.openSnapshot(at: base)
        let plan: DesignMutationPlan
        do {
            plan = try PDKDatabaseMutationPlanCompiler().compile(
                state,
                segmentID: DesignMutationPlanSegmentID(rawValue: segment),
                databaseID: handle.databaseID,
                baseRevision: base,
                designSchemaBundleDigest: snapshot.designSchemaBundleDigest,
                dependencyRootDigest: snapshot.dependencyRootDigest,
                semanticDependencyGraphDigest: snapshot.semanticDependencyGraphDigest,
                sourceEvidenceDigest: try digest("\(operation)-evidence")
            )
            _ = await snapshot.close()
        } catch {
            _ = await snapshot.close()
            throw error
        }
        return try await submit(
            plan,
            operation: operation,
            handle: handle
        )
    }

    private func commitLibrary(
        _ state: StandardCellLibraryState,
        operation: String,
        segment: String,
        base: DesignRevisionReference,
        handle: any DesignDatabaseHandle
    ) async throws -> DesignCommitReceipt {
        try await submit(
            libraryPlan(
                state,
                segment: segment,
                base: base,
                handle: handle
            ),
            operation: operation,
            handle: handle
        )
    }

    private func libraryPlan(
        _ state: StandardCellLibraryState,
        segment: String,
        base: DesignRevisionReference,
        handle: any DesignDatabaseHandle
    ) async throws -> DesignMutationPlan {
        let snapshot = try await handle.openSnapshot(at: base)
        do {
            let plan = try StandardCellLibraryMutationPlanCompiler().compile(
                state,
                segmentID: DesignMutationPlanSegmentID(rawValue: segment),
                databaseID: handle.databaseID,
                baseRevision: base,
                designSchemaBundleDigest: snapshot.designSchemaBundleDigest,
                dependencyRootDigest: snapshot.dependencyRootDigest,
                semanticDependencyGraphDigest: snapshot.semanticDependencyGraphDigest,
                sourceEvidenceDigest: try digest("\(segment)-evidence")
            )
            _ = await snapshot.close()
            return plan
        } catch {
            _ = await snapshot.close()
            throw error
        }
    }

    private func submit(
        _ plan: DesignMutationPlan,
        operation: String,
        handle: any DesignDatabaseHandle
    ) async throws -> DesignCommitReceipt {
        let operationID = try DesignDatabaseOperationID(rawValue: operation)
        let submission = DesignCommitSubmission(
            operationID: operationID,
            plan: plan,
            requestDigest: try DesignMutationPlanDigest.request(
                operationID: operationID,
                planDigest: plan.planDigest,
                using: SHA256ContentDigester()
            )
        )
        switch try await handle.submit(submission) {
        case .committed(let receipt):
            return receipt
        case .rejected(let rejection):
            throw StandardCellRuntimeTestFailure(
                "Candidate rejected: \(rejection)"
            )
        case .outcomeUnknown:
            throw StandardCellRuntimeTestFailure("Candidate outcome was unknown.")
        }
    }

    private func boundLibrary(
        _ fixture: LibraryFixture,
        revision: DesignRevisionReference,
        facetRoots: [DesignFacetRoot]
    ) throws -> StandardCellLibraryState {
        let binding = try PDKDatabaseFacetSourceBinding(
            sourceRevision: revision,
            sourceRootDigest: facetRoot(.process, in: facetRoots)
        )
        return try StandardCellLibraryState(
            libraryID: fixture.library.libraryID,
            pdk: fixture.pdk,
            sourcePDK: binding,
            views: fixture.library.views
        )
    }

    private func replacingLEFSourceArtifact(
        in library: StandardCellLibraryState,
        pdk: PDKDatabaseProcessState
    ) throws -> StandardCellLibraryState {
        var views = library.views
        guard let index = views.firstIndex(where: { $0.format == .lef }) else {
            throw StandardCellRuntimeTestFailure("The LEF view is missing.")
        }
        let original = views[index]
        let forgedArtifact = try artifact(
            hexadecimalByte: "ff",
            kind: original.sourceArtifact.descriptor.kind.rawValue,
            format: original.format.fileFormat
        )
        let inspection = PDKStandardViewIR(
            format: original.format,
            source: ArtifactLocator(
                location: try ArtifactLocation(
                    workspaceRelativePath: "forged/\(original.assetID).lef"
                ),
                role: .input,
                kind: forgedArtifact.descriptor.kind,
                format: forgedArtifact.descriptor.format
            ),
            sourceArtifact: forgedArtifact,
            libraryName: original.sourceLibraryName,
            layerNames: original.layerNames,
            physicalLayerNumbers: original.physicalLayerNumbers,
            cellNames: original.cellNames,
            viaNames: original.viaNames,
            modelNames: original.modelNames,
            modelTypes: original.modelTypes,
            modelParameterNames: original.modelParameterNames,
            spiceModels: original.spiceModels,
            spiceSubcircuits: original.spiceSubcircuits,
            pinNames: original.pinNames,
            cornerNames: original.cornerNames,
            timingArcCount: original.timingArcCount,
            timingRelatedPinNames: original.timingRelatedPinNames,
            timingTableValueCount: original.timingTableValueCount,
            libertyCells: original.libertyCells,
            libertyTimingArcs: original.libertyTimingArcs,
            libertyTimingTables: original.libertyTimingTables,
            unitDeclarations: original.unitDeclarations,
            elementCount: original.elementCount,
            metadata: original.metadata
        )
        views[index] = try StandardCellLibraryView(
            assetID: original.assetID,
            inspection: inspection
        )
        return try StandardCellLibraryState(
            libraryID: library.libraryID,
            pdk: pdk,
            sourcePDK: library.sourcePDK,
            views: views,
            metadata: library.metadata
        )
    }

    private func facetRoot(
        _ facet: PDKDatabaseFacet,
        in roots: [DesignFacetRoot]
    ) throws -> ContentDigest {
        let facetID = try facet.designFacetID
        guard let root = roots.first(where: { $0.facetID == facetID })?.digest else {
            throw StandardCellRuntimeTestFailure("The PDK facet root is missing.")
        }
        return root
    }

    private func digest(_ value: String) throws -> ContentDigest {
        try SHA256ContentDigester().digest(data: Data(value.utf8))
    }
}

private struct StandardCellRuntimeTestFailure: Error {
    let message: String

    init(_ message: String) {
        self.message = message
    }
}
