public struct StandardCellLibraryReadBudget: Sendable, Hashable {
    public let maximumPageCount: Int
    public let pageFetchLimit: Int
    public let maximumDocumentByteCount: Int

    public init(
        maximumPageCount: Int = 4_096,
        pageFetchLimit: Int = 64,
        maximumDocumentByteCount: Int = 4_096 * 64 * 1_024
    ) throws(StandardCellLibraryReadError) {
        guard maximumPageCount > 0,
              pageFetchLimit > 0,
              pageFetchLimit <= maximumPageCount,
              maximumDocumentByteCount > 0 else {
            throw .invalidBudget
        }
        self.maximumPageCount = maximumPageCount
        self.pageFetchLimit = pageFetchLimit
        self.maximumDocumentByteCount = maximumDocumentByteCount
    }

    func documentCapacity(_ byteCount: UInt64) throws(StandardCellLibraryReadError) -> Int {
        guard byteCount <= UInt64(maximumDocumentByteCount) else {
            throw .documentByteBudgetExceeded(limit: maximumDocumentByteCount, requested: byteCount)
        }
        return Int(byteCount)
    }

    func addingPayloadBytes(_ count: Int, to total: Int) throws(StandardCellLibraryReadError) -> Int {
        guard count <= maximumDocumentByteCount - total else {
            throw .documentByteBudgetExceeded(
                limit: maximumDocumentByteCount, requested: UInt64(total) + UInt64(count)
            )
        }
        return total + count
    }

    var runtimeReadCount: UInt64 {
        get throws {
            let (value, overflow) = maximumPageCount.addingReportingOverflow(
                pageFetchLimit
            )
            guard !overflow, let count = UInt64(exactly: value) else {
                throw StandardCellLibraryReadError.invalidBudget
            }
            return count
        }
    }
}
