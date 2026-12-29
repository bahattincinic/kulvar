public enum GarminError: Error, Equatable {
    /// Garmin refused the key: mistyped, deleted or expired.
    case invalidKey
    case notFound
    /// Still throttled after every retry.
    case rateLimited
    case http(status: Int)
    case unexpectedResponse
}
