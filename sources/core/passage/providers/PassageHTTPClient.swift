import Foundation

/// Keeps rate limits separate for each host, including across cancelled picker requests.
actor PassageHTTPClient {
    private static let userAgent: String = {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return "TypingPractice/\(version ?? "1.0") (https://github.com/BOSSDAI/TypingPractice)"
    }()

    private let session: URLSession
    private var retryDates: [String: Date] = [:]

    /// Creates a transport without persistent cookies or cached responses.
    ///
    /// - Parameter timeout: Maximum duration of each download in seconds.
    /// - Parameter session: Optional replacement transport for tests.
    init(timeout: TimeInterval, session: URLSession? = nil) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForResource = timeout
        self.session = session ?? URLSession(configuration: configuration)
    }

    /// Fetches one catalog page or edition without waiting on a rate-limited host.
    ///
    /// - Parameter url: HTTPS endpoint of the source.
    /// - Returns: The body of a successful response from the requested host.
    /// - Throws: A transport or cancellation error, or a URL error for an unavailable source.
    func fetch(_ url: URL) async throws -> Data {
        try Task.checkCancellation()
        guard let host = url.host, url.scheme == "https" else {
            throw URLError(.badURL)
        }
        if let retryDate = retryDates[host], retryDate > Date() {
            throw URLError(.resourceUnavailable)
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse, response.url?.host == host,
            response.url?.scheme == "https"
        else {
            throw URLError(.badServerResponse)
        }
        guard response.statusCode == 200 else {
            if response.statusCode == 404 {
                throw URLError(.fileDoesNotExist)
            }
            if let date = retryDate(for: response) {
                retryDates[host] = date
            }
            throw URLError(.badServerResponse)
        }
        return data
    }

    private func retryDate(for response: HTTPURLResponse) -> Date? {
        if let value = response.value(forHTTPHeaderField: "Retry-After") {
            if let seconds = Int(value), seconds >= 0 {
                return Date().addingTimeInterval(TimeInterval(seconds))
            }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss z"
            if let date = formatter.date(from: value) {
                return date
            }
        }
        if response.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0",
            let reset = response.value(forHTTPHeaderField: "X-RateLimit-Reset"),
            let seconds = TimeInterval(reset)
        {
            return Date(timeIntervalSince1970: seconds)
        }
        return response.statusCode == 429 ? Date().addingTimeInterval(60) : nil
    }
}
