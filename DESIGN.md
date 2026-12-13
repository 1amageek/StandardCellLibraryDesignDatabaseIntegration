# StandardCellLibraryDesignDatabaseIntegration

## Purpose and Scope

Host-only domain schema and runtime integration. Parent: [LSI](../../DESIGN.md).
This package owns canonical standard-cell view documents and their exact PDK
binding, immutable publication and bounded snapshot reading. SwiftPM target
boundaries are listed in [Package.swift](Package.swift). Children:
[Schema](Sources/StandardCellLibraryDesignDatabaseSchema/DESIGN.md) and
[Runtime](Sources/StandardCellLibraryDesignDatabaseRuntimeAdapter/DESIGN.md).

## Responsibilities and Boundaries

Schema targets own canonical domain state and exact source bindings. Runtime
adapters compose validated state with DesignDatabase's public runtime contracts.
Domain engines own algorithms; DesignDatabase owns storage and publication.

## Related Designs

| Design | Relationship | Contract Used | Summary | Cautions |
|---|---|---|---|---|
| [LSI](../../DESIGN.md) | parent | Integration boundary | Defines host composition | Host-only dependencies stay outside portable domains |
| [Schema](Sources/StandardCellLibraryDesignDatabaseSchema/DESIGN.md) | child | Canonical documents and plans | Owns retained view meaning | Persisted identities remain unchanged |
| [Runtime](Sources/StandardCellLibraryDesignDatabaseRuntimeAdapter/DESIGN.md) | child | Exact readers and invalidation | Owns publication/read integration | Caller owns snapshot lifetime and read budget |
| [PDKKit](../../Foundation/PDKKit/DESIGN.md) | depends on | Existing public products pinned by Package.swift | Supplies standard view semantics | Agree with the composing host revision |
| [PDKDesignDatabaseIntegration](../PDKDesignDatabaseIntegration/DESIGN.md) | depends on | Existing public products pinned by Package.swift | Supplies canonical process facets | Agree with the composing host revision |
| [DesignDatabase](../../Foundation/DesignDatabase/DESIGN.md) | depends on | Exact revision, facets and runtime contribution | Owns revision/storage authority | Fixed public database API |
| [Xcircuite](../../Platform/Xcircuite/DESIGN.md) | used by | Schema and runtime adapter products | Composes host consumers | Resolve exact revisions without overrides |

## Architecture

```text
Domain values + exact source facets -> schema/codec/plan
    -> runtime adapter -> DesignDatabase public runtime -> Xcircuite composition
```

## Contracts and Invariants

[Package.swift](Package.swift) retains immutable revisions shared with the composing
host. PDK identity belongs to [PDKCore](../../Foundation/PDKKit/Sources/PDKCore/Identity/DESIGN.md);
this package retains exact source references without inferring identity from
availability. Existing canonical codecs and source admission own domain state.
PDK input-only database admission does not become producer-output admission.

## Verification and Change Impact

The package manifest consumes the [CoreSpice host deployment contract](../../Products/CoreSpice/DESIGN.md#responsibilities-and-boundaries) through its exact dependency closure. Changes to that contract require resolution and affected host-product verification.

Existing schema/runtime tests own domain behavior. The Runtime child owns actual
public SQLite publication, exact PDK source refusal/invalidation, bounded reads and
retention/reopen evidence. These host integration proofs do not establish process
qualification, parsed source availability or the Host's actual-cell execution proof.

## Final Dependency Floor Compatibility

[Package.swift](Package.swift) owns the final exact CircuiteFoundation, database, PDK and
PDK integration selectors. Canonical standard-view and library source contracts
remain unchanged. The existing public SQLite `exactPDKBindingAndInvalidation`
method verifies this caller's exact PDK roots and view identity, explicit source
invalidation, bounded live reads, retained exact reopening and authorization.
Existing schema/reader evidence remains valid. This adoption changes no model,
codec, device-view meaning or parser law and does not qualify an actual cell or
manufacturing process.
