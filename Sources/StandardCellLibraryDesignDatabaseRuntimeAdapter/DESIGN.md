# Standard Cell Library Database Runtime

## Purpose and Scope
Parent: [Package](../../DESIGN.md). No children. Own contribution, validated
materialization, exact library reads and PDK-root invalidation.

## Responsibilities and Boundaries
Validate library source revision/root and view artifacts against the exact base
PDK document. DesignDatabase owns authenticated admission, persistence, publication,
retention and snapshot leases. Host owns checked actual-cell source loading.

## Related Designs
| Design | Relationship | Contract Used | Summary | Cautions |
|---|---|---|---|---|
| [Package](../../DESIGN.md) | parent | Host integration | Composes schema/Runtime | No portable domain dependency reversal |
| [Schema](../StandardCellLibraryDesignDatabaseSchema/DESIGN.md) | depends on | Canonical state/pages/plans | Supplies immutable payloads | Preserve v1 persisted identity |
| [PDK Runtime](../../../PDKDesignDatabaseIntegration/Sources/PDKDesignDatabaseRuntimeAdapter/DESIGN.md) | depends on | Bounded process reader | Validates exact source PDK | Use public contribution/read contracts |
| [Database](../../../../Foundation/DesignDatabase/DESIGN.md) | depends on | Public Runtime admission and snapshot lifecycle | Owns storage and revision authority | No private storage bypass |

## Architecture
```text
exact PDK + library plan -> validate -> immutable pages -> candidate revision
authenticated snapshot -> live read scope -> bounded pages/assembly -> library
    -> compare exact PDK facet root -> current state or explicit invalidation
```

## Contracts and Invariants
Reader enters the public Runtime read scope before deciding a facet is absent.
Closed snapshots fail; authenticated handles own new snapshot read admission.
`StandardCellLibraryReadBudget` bounds page/fetch count and document bytes. The
default byte limit preserves 4,096 canonical 64-KiB pages; callers select positive
representable limits. Returned payload totals are checked before page retention,
and declared/actual bytes before assembly allocation. Root, metadata, contiguous
ordinal, byte-count and canonical-codec checks remain mandatory.
`readState` retains the existing explicit PDK-root invalidation; raw retained view
state does not prove it is current or that its source bytes are available.

## State, Ownership, and Lifecycle
Production readers/budgets are immutable Sendable values with operation-local
page counters and one codec assembly buffer. Caller owns snapshots/providers;
readers neither close them nor create storage. Framework row decoding precedes the
returned-page budget check and is not an integration allocation-admission claim.

## Failure, Concurrency, and Constraints
Typed read failures reject excess bytes and corruption without partial/default
state. No latest revision substitution or target-conditioned isolation is added.
Host-only Runtime evidence does not establish WASM/Embedded support or qualification.

## Verification and Change Impact
[Runtime tests](../../Tests/StandardCellLibraryDesignDatabaseIntegrationTests/StandardCellLibraryRuntimeTests.swift)
own public SQLite closed-absence refusal, exact byte limits/corruption, canonical
PDK/view binding rejection, PDK-root-change invalidation and retained reopen reads.
Changes require downstream Logic/Timing/DFT and Host exact-consumer checks.
