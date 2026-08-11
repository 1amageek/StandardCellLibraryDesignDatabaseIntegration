import CircuiteFoundation
import CircuiteFoundationCrypto
import Database
import DatabaseTypesFoundation
import DesignDatabaseRuntime
import Foundation
import StandardCellLibraryDesignDatabaseSchema

public struct StandardCellLibraryDatabaseRuntimeStateReader: Sendable {
    public init() {}

    public func read(
        expectedRoot: ContentDigest,
        from reads: DesignDatabaseRuntimeReadSnapshot,
        budget: StandardCellLibraryReadBudget
    ) async throws -> StandardCellLibraryState {
        var partition = DirectoryPath<StandardCellLibraryFacetPage>()
        partition.set(
            StandardCellLibraryFacetPage.fields.facetID,
            to: StandardCellLibraryDatabaseFacet.library.rawValue
        )
        partition.set(
            StandardCellLibraryFacetPage.fields.documentDigest,
            to: expectedRoot.hexadecimalValue
        )
        var pages: [StandardCellLibraryFacetPage] = []
        pages.reserveCapacity(min(budget.maximumPageCount, budget.pageFetchLimit))
        var continuation: DatabaseScanContinuation?
        repeat {
            let page = try await reads.scan(
                StandardCellLibraryFacetPage.self,
                in: partition,
                after: continuation,
                limit: budget.pageFetchLimit
            )
            pages.append(contentsOf: page.items)
            guard pages.count <= budget.maximumPageCount else {
                throw StandardCellLibraryReadError.pageBudgetExceeded(
                    limit: budget.maximumPageCount
                )
            }
            continuation = page.continuation
        } while continuation != nil
        return try decode(pages: pages, expectedRoot: expectedRoot)
    }

    private func decode(
        pages: [StandardCellLibraryFacetPage],
        expectedRoot: ContentDigest
    ) throws -> StandardCellLibraryState {
        guard let first = pages.first else {
            throw StandardCellLibraryReadError.missingFacetPages
        }
        let ordered = pages.sorted { $0.ordinal < $1.ordinal }
        guard first.pageCount == UInt64(ordered.count),
              ordered.allSatisfy({ page in
                  page.facetID == StandardCellLibraryDatabaseFacet.library.rawValue
                      && page.pageCount == first.pageCount
                      && page.documentByteCount == first.documentByteCount
                      && page.documentDigest == first.documentDigest
              }) else {
            throw StandardCellLibraryReadError.inconsistentPageMetadata
        }
        for (index, page) in ordered.enumerated() {
            guard page.ordinal == UInt64(index) else {
                throw StandardCellLibraryReadError.nonContiguousPages
            }
        }
        guard let capacity = Int(exactly: first.documentByteCount) else {
            throw StandardCellLibraryReadError.inconsistentPageMetadata
        }
        var data = Data()
        data.reserveCapacity(capacity)
        for page in ordered {
            page.payload.withUnsafeBytes { bytes in
                data.append(bytes.bindMemory(to: UInt8.self))
            }
        }
        guard UInt64(data.count) == first.documentByteCount else {
            throw StandardCellLibraryReadError.byteCountMismatch(
                expected: first.documentByteCount,
                actual: UInt64(data.count)
            )
        }
        let actualRoot = try SHA256ContentDigester().digest(data: data)
        guard actualRoot == expectedRoot else {
            throw StandardCellLibraryReadError.facetRootMismatch(
                expected: expectedRoot,
                actual: actualRoot
            )
        }
        do {
            return try StandardCellLibraryCanonicalCodec.decode(data)
        } catch let error {
            throw StandardCellLibraryReadError.decodeFailed(error)
        }
    }
}
