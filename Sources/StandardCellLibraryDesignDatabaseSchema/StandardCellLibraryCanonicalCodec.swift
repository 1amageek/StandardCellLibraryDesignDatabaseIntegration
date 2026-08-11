import Foundation

public enum StandardCellLibraryCanonicalCodec {
    public static func encode(
        _ state: StandardCellLibraryState
    ) throws(StandardCellLibraryDatabaseSchemaError) -> Data {
        try state.validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        do {
            return try encoder.encode(state)
        } catch {
            throw .encodingFailed(reason: String(describing: error))
        }
    }

    public static func decode(
        _ data: Data,
        requireCanonicalEncoding: Bool = true
    ) throws(StandardCellLibraryDatabaseSchemaError) -> StandardCellLibraryState {
        let state: StandardCellLibraryState
        do {
            state = try JSONDecoder().decode(StandardCellLibraryState.self, from: data)
        } catch {
            throw .decodingFailed(reason: String(describing: error))
        }
        try state.validate()
        if requireCanonicalEncoding {
            let canonical = try encode(state)
            guard canonical == data else {
                throw .nonCanonicalPayload
            }
        }
        return state
    }
}
