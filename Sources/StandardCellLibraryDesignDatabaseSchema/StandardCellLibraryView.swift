import CircuiteFoundation
import PDKStandardViews

public struct StandardCellLibraryView: Sendable, Hashable, Codable {
    public let assetID: String
    public let format: PDKStandardViewFormat
    public let sourceArtifact: ArtifactReference
    public let sourceLibraryName: String
    public let layerNames: [String]
    public let physicalLayerNumbers: [Int]
    public let cellNames: [String]
    public let viaNames: [String]
    public let modelNames: [String]
    public let modelTypes: [String]
    public let modelParameterNames: [String]
    public let spiceModels: [PDKSpiceModel]
    public let spiceSubcircuits: [PDKSpiceSubcircuit]
    public let pinNames: [String]
    public let cornerNames: [String]
    public let timingArcCount: Int
    public let timingRelatedPinNames: [String]
    public let timingTableValueCount: Int
    public let libertyCells: [PDKLibertyCell]
    public let libertyTimingArcs: [PDKLibertyTimingArc]
    public let libertyTimingTables: [PDKLibertyTimingTable]
    public let unitDeclarations: [String: String]
    public let elementCount: Int
    public let metadata: [String: String]

    public init(
        assetID: String,
        inspection: PDKStandardViewIR
    ) throws(StandardCellLibraryDatabaseSchemaError) {
        guard let sourceArtifact = inspection.sourceArtifact else {
            throw .missingSourceArtifact(assetID: assetID)
        }
        guard sourceArtifact.descriptor.role == .input,
              sourceArtifact.descriptor.format == inspection.format.fileFormat else {
            throw .sourceArtifactDescriptorMismatch(assetID: assetID)
        }
        self.assetID = assetID
        format = inspection.format
        self.sourceArtifact = sourceArtifact
        sourceLibraryName = inspection.libraryName
        layerNames = inspection.layerNames
        physicalLayerNumbers = inspection.physicalLayerNumbers
        cellNames = inspection.cellNames
        viaNames = inspection.viaNames
        modelNames = inspection.modelNames
        modelTypes = inspection.modelTypes
        modelParameterNames = inspection.modelParameterNames
        spiceModels = inspection.spiceModels
        spiceSubcircuits = inspection.spiceSubcircuits
        pinNames = inspection.pinNames
        cornerNames = inspection.cornerNames
        timingArcCount = inspection.timingArcCount
        timingRelatedPinNames = inspection.timingRelatedPinNames
        timingTableValueCount = inspection.timingTableValueCount
        libertyCells = inspection.libertyCells
        libertyTimingArcs = inspection.libertyTimingArcs
        libertyTimingTables = inspection.libertyTimingTables
        unitDeclarations = inspection.unitDeclarations
        elementCount = inspection.elementCount
        metadata = inspection.metadata
        try validate()
    }

    public func validate() throws(StandardCellLibraryDatabaseSchemaError) {
        guard !assetID.isEmpty else {
            throw .emptyAssetID
        }
        guard sourceArtifact.descriptor.role == .input,
              sourceArtifact.descriptor.format == format.fileFormat else {
            throw .sourceArtifactDescriptorMismatch(assetID: assetID)
        }
        guard timingArcCount >= 0,
              timingTableValueCount >= 0,
              elementCount >= 0 else {
            throw .negativeSemanticCount(assetID: assetID)
        }
        guard spiceModels.allSatisfy({ model in
            model.parameters.allSatisfy { !$0.isExpression }
        }) else {
            throw .unsupportedSpiceExpression(assetID: assetID)
        }
        guard libertyTimingTables.allSatisfy(\.hasConsistentDimensions) else {
            throw .invalidTimingTableDimensions(assetID: assetID)
        }
        guard layerNames == Self.sortedUnique(layerNames),
              physicalLayerNumbers == Array(Set(physicalLayerNumbers)).sorted(),
              cellNames == Self.sortedUnique(cellNames),
              viaNames == Self.sortedUnique(viaNames),
              modelNames == Self.sortedUnique(modelNames),
              modelTypes == Self.sortedUnique(modelTypes),
              modelParameterNames == Self.sortedUnique(modelParameterNames),
              pinNames == Self.sortedUnique(pinNames),
              cornerNames == Self.sortedUnique(cornerNames),
              timingRelatedPinNames == Self.sortedUnique(timingRelatedPinNames),
              spiceModels == spiceModels.sorted(by: { $0.name < $1.name }),
              spiceModels.allSatisfy({ model in
                  model.parameters == model.parameters.sorted(by: {
                      $0.name < $1.name
                  })
              }),
              spiceSubcircuits == spiceSubcircuits.sorted(by: {
                  $0.name < $1.name
              }),
              spiceSubcircuits.allSatisfy({ subcircuit in
                  subcircuit.parameterNames == Self.sortedUnique(
                      subcircuit.parameterNames
                  )
              }),
              libertyCells == libertyCells.sorted(by: { $0.name < $1.name }),
              libertyCells.allSatisfy({ cell in
                  cell.pinNames == Self.sortedUnique(cell.pinNames)
              }),
              libertyTimingArcs == libertyTimingArcs.sorted(by: {
                  ($0.cellName, $0.pinName, $0.relatedPinName ?? "")
                      < ($1.cellName, $1.pinName, $1.relatedPinName ?? "")
              }),
              libertyTimingArcs.allSatisfy({ arc in
                  arc.tables == arc.tables.sorted(by: {
                      ($0.kind, $0.pinName) < ($1.kind, $1.pinName)
                  })
              }),
              libertyTimingTables == libertyTimingTables.sorted(by: {
                  ($0.cellName, $0.pinName, $0.kind)
                      < ($1.cellName, $1.pinName, $1.kind)
              }) else {
            throw .nonCanonicalViewSemantics(assetID: assetID)
        }
    }

    private static func sortedUnique(_ values: [String]) -> [String] {
        Array(Set(values.filter { !$0.isEmpty })).sorted()
    }
}
