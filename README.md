# StandardCellLibraryDesignDatabaseIntegration

Host-only DesignDatabase integration for a coherent standard-cell library bound to an
exact canonical PDK process root.

```mermaid
flowchart LR
  Parsed["PDKStandardViewIR"] --> Strip["Remove locator; retain content identity"]
  Strip --> Library["LEF + mask + SPICE + Liberty"]
  PDK["Exact base pdk.process root"] --> Read["Bounded PDK snapshot read"]
  Read --> Validate["PDKManifestViewBindingValidator"]
  Library --> Validate
  Validate --> Candidate["standard-cell.library candidate"]
  Candidate --> Snapshot["Current or typed stale projection"]
```

The canonical `StandardCellLibraryView` preserves parsed logic, layout, circuit, and
timing semantics plus the exact source `ArtifactReference`; it excludes
`ArtifactLocator`. Admission requires LEF, GDSII or OASIS, SPICE, and Liberty views,
checks each source content identity against the exact base PDK state, and reruns the PDK
domain binding validator through a bounded Runtime read. A digest-only or asset-ID-only
match is insufficient.

`PDKDatabaseFacetSourceBinding` fixes the exact base revision and `pdk.process` root.
Changing the PDK root preserves the inherited library payload but projects a typed
`StandardCellLibraryFacetInvalidation`. Re-import with a stale root is rejected and
publishes no candidate.

The PDK integration and every other package dependency are exact remote releases.
Local sibling resolution is not part of the production or release contract.

## Build

```bash
swift build --target StandardCellLibraryDesignDatabaseSchema --jobs 1
swift build --target StandardCellLibraryDesignDatabaseRuntimeAdapter --jobs 1
swift build --target StandardCellLibraryDesignDatabaseIntegrationTests --jobs 1
```

Schema, runtime, and test targets compile. Migration, Native/WASM/Embedded domain
qualification, production performance evidence, and the generic multi-domain acceptance
corpus remain open.
