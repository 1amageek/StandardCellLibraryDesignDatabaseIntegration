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
    @Test("PDK-bound library round-trips and becomes stale after a PDK root change", .timeLimit(.minutes(1)))
    func exactPDKBindingAndInvalidation() async throws {
        let fixture = try makeLibraryFixture()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("standard-cell-runtime-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: directory) }
            catch { Issue.record("The SQLite fixture could not remove its directory: \(error)") }
        }
        let containers = StandardCellSQLiteTestContainerProvider(
            path: directory.appendingPathComponent("database.sqlite").path
        )
        let authorizer = StandardCellReadTestAuthorizer()
        let harness = try await makeHarness(containerProvider: containers, authorizer: authorizer)
        let handle = harness.handle
        defer {
            _ = await handle.close()
            _ = await harness.provider.close()
        }
        let genesis = handle.genesisRevision
        let closedGenesis = try await handle.openSnapshot(at: genesis)
        #expect(await closedGenesis.close() == .closed)
        do {
            _ = try await StandardCellLibraryDesignDatabaseSnapshotReader().readState(
                from: closedGenesis, budget: StandardCellLibraryReadBudget()
            )
            Issue.record("A closed absent library facet returned successful state.")
        } catch DesignDatabaseRuntimeReadError.snapshotClosed {}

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
        defer { _ = await currentSnapshot.close() }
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
        let document = try StandardCellLibraryCanonicalDocument(state: library)
        let exactBudget = try StandardCellLibraryReadBudget(maximumDocumentByteCount: document.canonicalData.count)
        #expect(try await StandardCellLibraryDesignDatabaseSnapshotReader().readState(
            from: currentSnapshot, budget: exactBudget
        ) == currentLibrary)
        do {
            _ = try await StandardCellLibraryDesignDatabaseSnapshotReader().readState(
                from: currentSnapshot,
                budget: StandardCellLibraryReadBudget(maximumDocumentByteCount: document.canonicalData.count - 1)
            )
            Issue.record("Library bytes exceeded the caller limit.")
        } catch StandardCellLibraryReadError.documentByteBudgetExceeded {}
        let originalPage = try #require(document.pages.first)
        #expect(document.pages.count == 1)
        var corruptPage = originalPage
        corruptPage.documentByteCount = UInt64.max
        try await containers.rewriteLibraryPage(corruptPage)
        do {
            _ = try await StandardCellLibraryDesignDatabaseSnapshotReader().readState(from: currentSnapshot, budget: exactBudget)
            Issue.record("Unbounded library metadata reached buffer reservation.")
        } catch StandardCellLibraryReadError.documentByteBudgetExceeded {}
        corruptPage.documentByteCount = 1
        try await containers.rewriteLibraryPage(corruptPage)
        do {
            _ = try await StandardCellLibraryDesignDatabaseSnapshotReader().readState(
                from: currentSnapshot, budget: StandardCellLibraryReadBudget(maximumDocumentByteCount: 1)
            )
            Issue.record("Returned library payload exceeded cumulative admission.")
        } catch StandardCellLibraryReadError.documentByteBudgetExceeded {}
        corruptPage = originalPage
        corruptPage.documentByteCount -= 1
        try await containers.rewriteLibraryPage(corruptPage)
        do {
            _ = try await StandardCellLibraryDesignDatabaseSnapshotReader().readState(from: currentSnapshot, budget: exactBudget)
            Issue.record("Declared library bytes did not match the complete payload.")
        } catch StandardCellLibraryReadError.byteCountMismatch {}
        corruptPage = originalPage
        corruptPage.payload = ByteString(repeating: 0, count: originalPage.payload.count)
        try await containers.rewriteLibraryPage(corruptPage)
        do {
            _ = try await StandardCellLibraryDesignDatabaseSnapshotReader().readState(from: currentSnapshot, budget: exactBudget)
            Issue.record("Library payload corruption passed the exact facet root.")
        } catch StandardCellLibraryReadError.facetRootMismatch {}
        corruptPage = originalPage
        corruptPage.ordinal = 1
        try await containers.rewriteLibraryPage(corruptPage)
        do {
            _ = try await StandardCellLibraryDesignDatabaseSnapshotReader().readState(from: currentSnapshot, budget: exactBudget)
            Issue.record("Noncontiguous library pages were accepted.")
        } catch StandardCellLibraryReadError.nonContiguousPages {}
        try await containers.rewriteLibraryPage(originalPage)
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
        defer { _ = await staleSnapshot.close() }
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
        let operation = try DesignDatabaseOperationID(rawValue: "retain-standard-library")
        let claimID = try DesignRevisionRetentionID(rawValue: "exact-standard-library")
        let reason = try DesignRevisionRetentionReason(rawValue: "domain-input")
        let request = DesignRevisionRetentionRequest(
            operationID: operation, claimID: claimID, revision: libraryReceipt.candidateRevision,
            reason: reason, evidenceDigest: document.facetRootDigest,
            requestDigest: try DesignRevisionRetentionDigest.retainingRequest(
                operationID: operation, claimID: claimID, revision: libraryReceipt.candidateRevision,
                reason: reason, evidenceDigest: document.facetRootDigest, using: SHA256ContentDigester()
            )
        )
        guard case .applied = try await handle.retain(request) else {
            throw StandardCellRuntimeTestFailure("The exact library retention was not applied.")
        }
        #expect(await handle.close() == .closed)
        #expect(await harness.provider.close() == .closed)
        let reopenedProvider = DesignDatabaseRuntimeProvider(
            registration: harness.registration, containerProvider: containers,
            authorizationSubjectScopeID: harness.scope,
            creationRequestedAuthorization: DesignDatabaseAuthorizationGrantSet([.read]),
            authorizer: authorizer
        )
        let reopened = try await reopenedProvider.open(DesignDatabaseOpenRequest(
            locator: harness.locator, expectedDatabaseID: handle.databaseID,
            requiredFeatureCapabilities: DesignCapabilitySet([]),
            requestedAuthorization: DesignDatabaseAuthorizationGrantSet([.read])
        ))
        defer {
            _ = await reopened.close()
            _ = await reopenedProvider.close()
        }
        let retained = try #require(await reopened.currentRetentionClaim(claimID: claimID))
        #expect(retained.revision == libraryReceipt.candidateRevision)
        #expect(retained.ownerSubjectScopeID == harness.scope)
        #expect(retained.state == .active && retained.generation == 1)
        let retainedSnapshot = try await reopened.openSnapshot(at: retained.revision)
        defer { _ = await retainedSnapshot.close() }
        #expect(try await StandardCellLibraryDesignDatabaseSnapshotReader().readState(
            from: retainedSnapshot, budget: exactBudget
        ) == currentLibrary)
        #expect(await retainedSnapshot.close() == .closed)
        await authorizer.setReadAllowed(false)
        do {
            _ = try await reopened.openSnapshot(at: retained.revision)
            Issue.record("Revoked library read admission opened a new snapshot.")
        } catch DesignDatabaseError.unauthorized {}
        #expect(await reopened.close() == .closed)
        #expect(await reopenedProvider.close() == .closed)
    }

    private func makeHarness(
        containerProvider: any DesignDatabaseRuntimeContainerProviding,
        authorizer: any DesignDatabaseAuthorizing
    ) async throws -> (
        provider: DesignDatabaseRuntimeProvider,
        handle: any DesignDatabaseHandle,
        registration: DesignDatabaseRuntimeRegistrationBundle,
        locator: DesignDatabaseLocator,
        scope: DesignAuthorizationSubjectScopeID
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
            containerProvider: containerProvider,
            authorizationSubjectScopeID: subjectScopeID,
            creationRequestedAuthorization: DesignDatabaseAuthorizationGrantSet([
                .read,
                .proposeCandidate,
                .inspectOwnOperationOutcome,
                .retain,
            ]),
            authorizer: authorizer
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
        return (provider, handle, registration, locator, subjectScopeID)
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
