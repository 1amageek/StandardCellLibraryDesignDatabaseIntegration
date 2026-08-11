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
import StandardCellLibraryDesignDatabaseSchema

public struct StandardCellLibraryDesignDatabaseRuntimeAdapter:
    DesignDatabaseRuntimeMutationAdapter,
    Sendable
{
    public let schemaID: DesignSchemaID
    public let schemaVersion = SchemaVersion.v1
    public let adapterVersion = StandardCellLibraryDesignDatabaseSchema.adapterVersion
    public let supportedFacets: Set<DesignFacetID>

    public init() throws {
        schemaID = try StandardCellLibraryDesignDatabaseSchema.schemaID
        supportedFacets = [
            try StandardCellLibraryDatabaseFacet.library.designFacetID,
        ]
    }

    public func contribution() throws -> DesignDatabaseRuntimeContribution {
        let bindingDigest = try SHA256ContentDigester().digest(
            data: Data(StandardCellLibraryDesignDatabaseSchema.bindingManifest.utf8)
        )
        return try DesignDatabaseRuntimeContribution(
            id: DesignDatabaseRuntimeContributionID(
                "lsi.standard-cell-library-design-database"
            ),
            designSchemaMember: DesignSchemaBundleMember(
                schemaID: schemaID,
                version: schemaVersion,
                canonicalDigest: bindingDigest
            ),
            bindingDigest: bindingDigest,
            entities: [try StandardCellLibraryFacetPage.schemaEntity],
            entityRuntimes: [
                try DatabaseFrameworkRuntime.entity(StandardCellLibraryFacetPage.self),
            ],
            mutationAdapter: self,
            physicalWriteReclaimers: [self]
        )
    }

    public func validate(
        _ segment: DesignMutationPlanSegment,
        in context: DesignDatabaseRuntimeMutationValidation
    ) async throws(DesignDatabaseRuntimeMutationAdapterError)
        -> DesignDatabaseRuntimeValidatedMutation {
        let libraryFacetID: DesignFacetID
        do {
            libraryFacetID = try StandardCellLibraryDatabaseFacet.library.designFacetID
        } catch {
            throw .invalidPayload(reason: String(describing: error))
        }
        guard segment.schemaID == schemaID,
              segment.schemaVersion == schemaVersion,
              segment.adapterVersion == adapterVersion,
              segment.targetFacet == libraryFacetID else {
            throw .invalidPayload(
                reason: "The standard-cell library segment binding is not registered."
            )
        }
        let state: StandardCellLibraryState
        do {
            state = try StandardCellLibraryCanonicalCodec.decode(
                Data(segment.payload)
            )
        } catch let error {
            throw .invalidPayload(reason: String(describing: error))
        }
        try validateSourcePDK(
            state.sourcePDK,
            context: context,
            diagnosticsDigest: segment.payloadDigest
        )
        let pdkState: PDKDatabaseProcessState
        do {
            pdkState = try await PDKDatabaseRuntimeProcessReader().read(
                expectedRoot: state.sourcePDK.sourceRootDigest,
                from: context.reads,
                budget: PDKDatabaseReadBudget()
            )
        } catch DesignDatabaseRuntimeReadError.budgetExceeded(
            let limit,
            let requested
        ) {
            throw .budgetExceeded(limit: limit, requested: requested)
        } catch {
            throw .invalidPayload(
                reason: "The exact base PDK process state could not be read: \(error)"
            )
        }
        guard state.pdkProcessID == pdkState.processID,
              state.pdkVersion == pdkState.version else {
            throw .validationFailed(
                diagnostics: [
                    DesignDiagnostic(
                        code: .trusted("STANDARD_CELL_PDK_IDENTITY_MISMATCH"),
                        severity: .error,
                        summary: "The standard-cell library PDK identity does not match the exact base PDK state.",
                        detail: "Expected \(state.pdkProcessID)@\(state.pdkVersion), actual \(pdkState.processID)@\(pdkState.version)."
                    ),
                ],
                diagnosticsDigest: segment.payloadDigest
            )
        }
        try validateViews(
            state.views,
            against: pdkState,
            diagnosticsDigest: segment.payloadDigest
        )
        let document: StandardCellLibraryCanonicalDocument
        do {
            document = try StandardCellLibraryCanonicalDocument(state: state)
        } catch {
            throw .invalidPayload(reason: String(describing: error))
        }
        guard document.pages.count == segment.expectedWriteCount else {
            throw .invalidPayload(
                reason: "The declared write count does not match the canonical page count."
            )
        }
        let observedPayloadDigest: ContentDigest
        do {
            observedPayloadDigest = try DesignMutationPlanDigest.payload(
                segment.payload,
                using: SHA256ContentDigester()
            )
        } catch {
            throw .invalidPayload(reason: String(describing: error))
        }
        guard observedPayloadDigest == segment.payloadDigest,
              document.facetRootDigest == segment.payloadDigest else {
            throw .invalidPayload(
                reason: "The canonical standard-cell payload digest does not match the segment."
            )
        }
        return DesignDatabaseRuntimeValidatedMutation(
            segmentID: segment.id,
            materializationPayload: segment.payload
        )
    }

    public func materializeValidatedMutation(
        _ validation: DesignDatabaseRuntimeValidatedMutationRecord,
        for segment: DesignMutationPlanSegment,
        in context: DesignDatabaseRuntimeMutationRestoration
    ) throws(DesignDatabaseRuntimeMutationAdapterError)
        -> any DesignDatabaseRuntimePreparedMutation {
        _ = context
        do {
            guard validation.materializationPayloadDigest
                    == validation.segmentPayloadDigest else {
                throw DesignDatabaseRuntimeMutationAdapterError.invalidPayload(
                    reason: "The validated standard-cell capsule is not the canonical segment payload."
                )
            }
            let materialization = try StandardCellLibraryCanonicalDocument
                .materializeValidated(
                    canonicalData: Data(validation.materializationPayload)
                )
            guard UInt64(materialization.pages.count) == segment.expectedWriteCount,
                  materialization.facetRootDigest == segment.payloadDigest else {
                throw DesignDatabaseRuntimeMutationAdapterError.invalidPayload(
                    reason: "The materialized standard-cell pages do not match the validated segment."
                )
            }
            return StandardCellLibraryPreparedMutation(
                segmentID: validation.segmentID,
                pages: materialization.pages,
                facetRootDigest: materialization.facetRootDigest,
                changeContributionDigest: materialization.facetRootDigest
            )
        } catch let error as DesignDatabaseRuntimeMutationAdapterError {
            throw error
        } catch {
            throw .invalidPayload(
                reason: "The validated standard-cell input could not be materialized: \(error)"
            )
        }
    }

    private func validateSourcePDK(
        _ binding: PDKDatabaseFacetSourceBinding,
        context: DesignDatabaseRuntimeMutationValidation,
        diagnosticsDigest: ContentDigest
    ) throws(DesignDatabaseRuntimeMutationAdapterError) {
        guard binding.sourceRevision == context.baseRevision else {
            throw .validationFailed(
                diagnostics: [
                    DesignDiagnostic(
                        code: .trusted("STANDARD_CELL_PDK_REVISION_MISMATCH"),
                        severity: .error,
                        summary: "The standard-cell library is not bound to the exact base revision.",
                        detail: "Bound \(binding.sourceRevision.revisionID.description), exact base \(context.baseRevision.revisionID.description)."
                    ),
                ],
                diagnosticsDigest: diagnosticsDigest
            )
        }
        let pdkFacetID: DesignFacetID
        do {
            pdkFacetID = try PDKDatabaseFacet.process.designFacetID
        } catch {
            throw .invalidPayload(reason: String(describing: error))
        }
        guard let actualRoot = context.baseFacetRoots.first(where: {
            $0.facetID == pdkFacetID
        })?.digest else {
            throw .validationFailed(
                diagnostics: [
                    DesignDiagnostic(
                        code: .trusted("STANDARD_CELL_PDK_SOURCE_MISSING"),
                        severity: .error,
                        summary: "The exact base revision has no canonical PDK process facet."
                    ),
                ],
                diagnosticsDigest: diagnosticsDigest
            )
        }
        guard actualRoot == binding.sourceRootDigest else {
            throw .validationFailed(
                diagnostics: [
                    DesignDiagnostic(
                        code: .trusted("STANDARD_CELL_PDK_ROOT_MISMATCH"),
                        severity: .error,
                        summary: "The standard-cell library is stale for the exact PDK process root.",
                        detail: "Expected \(binding.sourceRootDigest.hexadecimalValue), actual \(actualRoot.hexadecimalValue)."
                    ),
                ],
                diagnosticsDigest: diagnosticsDigest
            )
        }
    }

    private func validateViews(
        _ views: [StandardCellLibraryView],
        against pdkState: PDKDatabaseProcessState,
        diagnosticsDigest: ContentDigest
    ) throws(DesignDatabaseRuntimeMutationAdapterError) {
        let manifest: PDKManifest
        do {
            manifest = try pdkState.validationManifest()
        } catch {
            throw .invalidPayload(
                reason: "The canonical PDK process state could not be projected for validation: \(error)"
            )
        }
        var diagnostics: [DesignDiagnostic] = []
        for view in views {
            guard let canonicalAsset = pdkState.assets.first(where: {
                $0.assetID == view.assetID
            }), canonicalAsset.content == view.sourceArtifact else {
                diagnostics.append(
                    DesignDiagnostic(
                        code: .trusted("STANDARD_CELL_SOURCE_ARTIFACT_MISMATCH"),
                        severity: .error,
                        summary: "The standard-cell view source does not match the canonical PDK asset content identity.",
                        detail: view.assetID
                    )
                )
                continue
            }
            let inspection: PDKStandardViewIR
            do {
                inspection = try view.inspectionIR()
            } catch {
                throw .invalidPayload(reason: String(describing: error))
            }
            let report = PDKManifestViewBindingValidator().validate(
                manifest: manifest,
                assetID: view.assetID,
                format: view.format,
                inspection: inspection
            )
            diagnostics.append(contentsOf: report.findings.map(Self.diagnostic))
        }
        guard diagnostics.isEmpty else {
            throw .validationFailed(
                diagnostics: diagnostics,
                diagnosticsDigest: diagnosticsDigest
            )
        }
    }

    private static func diagnostic(_ finding: PDKValidationFinding) -> DesignDiagnostic {
        DesignDiagnostic(
            code: .trusted(finding.code),
            severity: finding.severity == .info
                ? .information
                : finding.severity == .warning ? .warning : .error,
            summary: finding.message,
            detail: finding.entity,
            suggestedActions: finding.suggestedActions.map {
                SuggestedAction(code: $0, summary: $0)
            }
        )
    }
}

private extension StandardCellLibraryView {
    func inspectionIR() throws -> PDKStandardViewIR {
        let location = try ArtifactLocation(
            workspaceRelativePath: "standard-views/\(assetID).\(format.rawValue)"
        )
        let locator = ArtifactLocator(
            location: location,
            role: .input,
            kind: sourceArtifact.descriptor.kind,
            format: sourceArtifact.descriptor.format
        )
        return PDKStandardViewIR(
            format: format,
            source: locator,
            sourceArtifact: sourceArtifact,
            libraryName: sourceLibraryName,
            layerNames: layerNames,
            physicalLayerNumbers: physicalLayerNumbers,
            cellNames: cellNames,
            viaNames: viaNames,
            modelNames: modelNames,
            modelTypes: modelTypes,
            modelParameterNames: modelParameterNames,
            spiceModels: spiceModels,
            spiceSubcircuits: spiceSubcircuits,
            pinNames: pinNames,
            cornerNames: cornerNames,
            timingArcCount: timingArcCount,
            timingRelatedPinNames: timingRelatedPinNames,
            timingTableValueCount: timingTableValueCount,
            libertyCells: libertyCells,
            libertyTimingArcs: libertyTimingArcs,
            libertyTimingTables: libertyTimingTables,
            unitDeclarations: unitDeclarations,
            elementCount: elementCount,
            metadata: metadata
        )
    }
}
