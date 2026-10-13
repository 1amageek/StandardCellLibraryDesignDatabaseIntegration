import Database
import DesignDatabaseCore
import DesignDatabaseRuntime
import Foundation
import StandardCellLibraryDesignDatabaseSchema

/// Owns one test's SQLite container; corruption injection uses only public transactions.
actor StandardCellSQLiteTestContainerProvider: DesignDatabaseRuntimeContainerProviding {
    private let path: String
    private var container: DBContainer?

    init(path: String) { self.path = path }

    func openContainer(
        for locator: DesignDatabaseLocator,
        registration: DesignDatabaseRuntimeRegistrationBundle
    ) async throws(DesignDatabaseRuntimeError) -> DBContainer {
        do {
            let opened = try await DBContainer.sqlite(
                for: registration.schema, path: path,
                monotonicClock: StandardCellDatabaseTestMonotonicClock(),
                wallClock: StandardCellDatabaseTestWallClock(),
                runtimeConfiguration: registration.runtimeConfiguration,
                security: .disabled
            )
            container = opened
            return opened
        } catch { throw .containerProviderFailed(reason: String(describing: error)) }
    }

    func rewriteLibraryPage(_ page: StandardCellLibraryFacetPage) async throws {
        guard let container else {
            throw DesignDatabaseRuntimeError.containerProviderFailed(
                reason: "The test SQLite container is unavailable."
            )
        }
        try await container.newContext().withTransaction { transaction in
            try await transaction.save(page, precondition: .exists)
        }
    }
}
