import CircuiteFoundation
import CircuiteFoundationCrypto
import CircuiteFoundationFoundation
import DesignDatabaseCore
import Foundation
import PDKCore
import PDKDesignDatabaseSchema
import PDKStandardViews
import Testing
@testable import StandardCellLibraryDesignDatabaseSchema

@Suite("Standard-cell library DesignDatabase schema")
struct StandardCellLibrarySchemaTests {
    @Test("canonical library state excludes standard-view locations")
    func canonicalStateExcludesLocations() throws {
        let fixture = try makeLibraryFixture()
        let data = try StandardCellLibraryCanonicalCodec.encode(fixture.library)
        let object = try #require(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        let views = try #require(object["views"] as? [[String: Any]])

        #expect(views.count == 4)
        #expect(views.allSatisfy { $0["source"] == nil })
        #expect(views.allSatisfy { $0["locator"] == nil })
        #expect(try StandardCellLibraryCanonicalCodec.decode(data) == fixture.library)
    }

    @Test("coherent library requires logic layout timing and circuit views")
    func allViewFamiliesAreRequired() throws {
        let fixture = try makeLibraryFixture()
        let incompleteViews = fixture.library.views.filter { $0.format != .liberty }

        #expect(throws: StandardCellLibraryDatabaseSchemaError.self) {
            try StandardCellLibraryState(
                libraryID: "fixture-library",
                pdk: fixture.pdk,
                sourcePDK: fixture.sourceBinding,
                views: incompleteViews
            )
        }
    }

    @Test("view import requires an exact source artifact identity")
    func sourceArtifactIsRequired() throws {
        let locator = try viewLocator(format: .lef)
        let inspection = PDKStandardViewIR(
            format: .lef,
            source: locator,
            libraryName: "LEF",
            cellNames: ["nmos"]
        )

        #expect(throws: StandardCellLibraryDatabaseSchemaError.self) {
            try StandardCellLibraryView(assetID: "lef", inspection: inspection)
        }
    }

    @Test("decoded set-like view semantics must already be canonical")
    func decodedSetLikeSemanticsMustBeCanonical() throws {
        let fixture = try makeLibraryFixture()
        let canonical = try StandardCellLibraryCanonicalCodec.encode(
            fixture.library
        )
        var object = try #require(
            JSONSerialization.jsonObject(with: canonical) as? [String: Any]
        )
        var views = try #require(object["views"] as? [[String: Any]])
        let lefIndex = try #require(views.firstIndex(where: {
            $0["format"] as? String == PDKStandardViewFormat.lef.rawValue
        }))
        views[lefIndex]["layerNames"] = ["M2", "M1"]
        object["views"] = views
        let nonCanonical = try JSONSerialization.data(withJSONObject: object)

        #expect(throws: StandardCellLibraryDatabaseSchemaError.self) {
            try StandardCellLibraryCanonicalCodec.decode(
                nonCanonical,
                requireCanonicalEncoding: false
            )
        }
    }
}

struct LibraryFixture {
    let pdk: PDKDatabaseProcessState
    let sourceBinding: PDKDatabaseFacetSourceBinding
    let library: StandardCellLibraryState
}

func makeLibraryFixture() throws -> LibraryFixture {
    let formats: [(String, PDKAssetRole, ArtifactKind, ArtifactFormat)] = [
        ("lef", .lef, .technology, .lef),
        ("gds", .gdsii, .layout, .gdsii),
        ("spice", .spice, .model, .spice),
        ("liberty", .liberty, .model, .liberty),
    ]
    let manifest = PDKManifest(
        processID: "fixture-process",
        version: "1.0.0",
        assets: formats.map { id, role, kind, format in
            PDKAssetReference(
                assetID: id,
                role: role,
                path: "\(id).\(format.rawValue)",
                kind: kind,
                format: format,
                cornerIDs: id == "spice" || id == "liberty" ? ["tt"] : []
            )
        },
        layers: [
            PDKLayerDefinition(
                layerID: "metal1",
                name: "M1",
                number: 10,
                purpose: .metal,
                isRoutingLayer: true
            ),
        ],
        devices: [
            PDKDeviceDefinition(
                deviceID: "nmos",
                modelName: "nmos_model",
                terminals: [
                    PDKDeviceTerminal(name: "D", role: .output, order: 0),
                ]
            ),
        ],
        corners: [
            PDKCornerDefinition(
                cornerID: "tt",
                pvt: PDKPVTCondition(
                    process: PDKProcessCorner(name: "tt", nominal: true),
                    voltage: 1.8,
                    temperatureCelsius: 25
                ),
                assetIDs: ["spice", "liberty"]
            ),
        ],
        crossViewMappings: [
            PDKCrossViewMapping(
                mappingID: "lef-map",
                view: .lef,
                assetID: "lef",
                deviceIDs: ["nmos"]
            ),
            PDKCrossViewMapping(
                mappingID: "gds-map",
                view: .gdsii,
                assetID: "gds",
                layerIDs: ["metal1"]
            ),
            PDKCrossViewMapping(
                mappingID: "spice-map",
                view: .spice,
                assetID: "spice",
                deviceIDs: ["nmos"],
                cornerIDs: ["tt"]
            ),
            PDKCrossViewMapping(
                mappingID: "liberty-map",
                view: .liberty,
                assetID: "liberty",
                deviceIDs: ["nmos"],
                cornerIDs: ["tt"]
            ),
        ]
    )
    var assetArtifacts: [String: ArtifactReference] = [:]
    for (index, item) in formats.enumerated() {
        assetArtifacts[item.0] = try artifact(
            hexadecimalByte: String(format: "%02x", index + 16),
            kind: "pdk.\(item.2.rawValue)",
            format: item.3
        )
    }
    let pdk = try PDKDatabaseProcessState(
        manifest: manifest,
        manifestArtifact: artifact(
            hexadecimalByte: "0f",
            kind: "pdk.technology",
            format: .json
        ),
        assetArtifacts: assetArtifacts
    )
    let pdkDocument = try PDKDatabaseCanonicalDocument(state: pdk)
    let databaseID = try DesignDatabaseID(high: 1, low: 2)
    let revision = DesignRevisionReference(
        databaseID: databaseID,
        revisionID: DesignRevisionID(high: 3, low: 4)
    )
    let sourceBinding = try PDKDatabaseFacetSourceBinding(
        sourceRevision: revision,
        sourceRootDigest: pdkDocument.facetRootDigest
    )
    let views = try formats.map { id, _, kind, format in
        let standardFormat = try #require(
            PDKStandardViewFormat(rawValue: format.rawValue)
        )
        let inspection = PDKStandardViewIR(
            format: standardFormat,
            source: try viewLocator(format: standardFormat),
            sourceArtifact: try artifact(
                hexadecimalByte: id == "lef" ? "10"
                    : id == "gds" ? "11"
                    : id == "spice" ? "12" : "13",
                kind: "pdk.\(kind.rawValue)",
                format: format
            ),
            libraryName: id.uppercased(),
            layerNames: id == "lef" ? ["M1"] : [],
            physicalLayerNumbers: id == "gds" ? [10] : [],
            cellNames: id == "lef" || id == "liberty" ? ["nmos"] : [],
            modelNames: id == "spice" ? ["nmos_model"] : [],
            cornerNames: id == "spice" || id == "liberty" ? ["tt"] : [],
            libertyCells: id == "liberty"
                ? [PDKLibertyCell(name: "nmos", pinNames: ["D"], area: 1)]
                : [],
            elementCount: 1
        )
        return try StandardCellLibraryView(assetID: id, inspection: inspection)
    }
    let library = try StandardCellLibraryState(
        libraryID: "fixture-library",
        pdk: pdk,
        sourcePDK: sourceBinding,
        views: views
    )
    return LibraryFixture(
        pdk: pdk,
        sourceBinding: sourceBinding,
        library: library
    )
}

private func viewLocator(
    format: PDKStandardViewFormat
) throws -> ArtifactLocator {
    ArtifactLocator(
        location: try ArtifactLocation(
            workspaceRelativePath: "views/source.\(format.rawValue)"
        ),
        role: .input,
        kind: format == .gdsii ? .layout : .model,
        format: format.fileFormat
    )
}

func artifact(
    hexadecimalByte: String,
    kind: String,
    format: ArtifactFormat
) throws -> ArtifactReference {
    try ArtifactReference(
        digest: ContentDigest(
            algorithm: .sha256,
            hexadecimalValue: String(repeating: hexadecimalByte, count: 32)
        ),
        byteCount: 100,
        descriptor: ArtifactDescriptor(
            role: .input,
            kind: ArtifactKind(rawValue: kind),
            format: format
        )
    )
}
