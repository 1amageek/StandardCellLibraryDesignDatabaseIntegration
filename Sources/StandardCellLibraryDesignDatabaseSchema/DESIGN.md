# Standard Cell Library Database Schema

## Purpose and Scope
Parent: [Package](../../DESIGN.md). No children. Own canonical view state, exact
PDK source binding, codec, immutable pages and mutation-plan compilation.

## Responsibilities and Boundaries
Persist content identity and standard-view meaning without availability locators.
PDKKit owns view semantics; DesignDatabase owns storage and revision publication.
Persisted view data does not grant Host actual-cell or execution authority.

## Related Designs
| Design | Relationship | Contract Used | Summary | Cautions |
|---|---|---|---|---|
| [Package](../../DESIGN.md) | parent | Integration scope | Composes schema and Runtime | Host-only targets |
| [Runtime](../StandardCellLibraryDesignDatabaseRuntimeAdapter/DESIGN.md) | used by | Canonical codec/pages/plans | Validates exact base and publishes documents | Do not infer live availability from state |
| [PDK schema](../../../PDKDesignDatabaseIntegration/Sources/PDKDesignDatabaseSchema/DESIGN.md) | depends on | Process state and exact source binding | Supplies canonical PDK identity | Preserve exact source root |

## Architecture
```text
PDK state + standard view values + exact binding -> canonical codec -> pages/plan
```

## Contracts and Invariants
State requires locator-free input artifact identities and LEF, mask, SPICE and
Liberty views. Canonical ordering, descriptor and semantic validation precede
encoding. Existing v1 schema, binding manifest, 64-KiB pages and content-addressed
physical identities remain unchanged. Decode requires canonical bytes.

## Verification and Change Impact
[Schema tests](../../Tests/StandardCellLibraryDesignDatabaseIntegrationTests/StandardCellLibrarySchemaTests.swift)
own canonical encoding and descriptor/required-view refusal. Runtime tests own
binding to persisted exact PDK state. Schema changes require rechecking both targets
and downstream Logic/Timing/DFT/Host consumers.
