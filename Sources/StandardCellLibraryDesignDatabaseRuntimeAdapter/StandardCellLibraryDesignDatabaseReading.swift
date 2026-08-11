import DesignDatabaseCore

public protocol StandardCellLibraryDesignDatabaseReading: Sendable {
    func readState(
        from snapshot: any DesignReadSnapshot,
        budget: StandardCellLibraryReadBudget
    ) async throws -> StandardCellLibrarySnapshotState
}
