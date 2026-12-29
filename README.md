# StandardCellLibraryDesignDatabaseIntegration

Host-only DesignDatabase integration for coherent standard-cell logic, layout,
circuit, timing, and source-content views bound to an exact PDK process root.

## Responsibility

| This package owns | This package does not own |
|---|---|
| `StandardCellLibraryDesignDatabaseSchema`: coherent canonical view binding, validation, and paging | Parsing or authoring LEF/GDS/OASIS/SPICE/Liberty formats |
| `StandardCellLibraryDesignDatabaseRuntimeAdapter`: exact-base import planning and bounded snapshots | PDK discovery, tool execution, or backend selection |
| Exact source content and PDK-root binding validation | Workspace policy, approval, promotion, or release |
| Typed invalidation when an inherited library no longer matches the PDK root | Silent re-import or source substitution |

Invalid or stale view sets publish no candidate.

## Verification

```bash
swift build --build-tests -j 4 \
  -Xswiftc -Xfrontend -Xswiftc -disable-round-trip-debug-types
```
