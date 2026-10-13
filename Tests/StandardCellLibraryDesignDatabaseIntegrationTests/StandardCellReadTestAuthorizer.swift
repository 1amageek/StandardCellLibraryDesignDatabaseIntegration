import CircuiteFoundation
import DesignDatabaseCore

actor StandardCellReadTestAuthorizer: DesignDatabaseAuthorizing {
    private var readAllowed = true

    func setReadAllowed(_ allowed: Bool) { readAllowed = allowed }

    func authorizeRequestedGrants(
        _ requestedGrants: DesignDatabaseAuthorizationGrantSet,
        for subjectScopeID: DesignAuthorizationSubjectScopeID
    ) async throws(DesignDatabaseError) -> DesignDatabaseAuthorizationGrantSet { requestedGrants }

    func authorize(
        _ grant: DesignDatabaseAuthorizationGrant,
        for subjectScopeID: DesignAuthorizationSubjectScopeID
    ) async throws(DesignDatabaseError) {
        if grant == .read, !readAllowed {
            throw .unauthorized(grant: grant, subjectScopeID: subjectScopeID)
        }
    }
}
