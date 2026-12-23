import Domain
import Foundation

/// Asks our backend to erase the signed-in student's account (`deleteAccount`): every document about them, then the login itself.
/// The server only accepts a sign-in from the last few minutes, so the caller confirms the password right before.
public struct AccountDeletionClient: Sendable {
    private let baseURL: URL
    private let credentials: any BackendCredentialProviding
    private let http: any HTTPRequesting

    public init(baseURL: URL, credentials: any BackendCredentialProviding, http: any HTTPRequesting = URLSessionRequester()) {
        self.baseURL = baseURL
        self.credentials = credentials
        self.http = http
    }

    public func deleteAccount() async throws {
        var request = URLRequest(url: baseURL.appendingPathComponent("deleteAccount"), timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (name, value) in try await credentials.headers() { request.setValue(value, forHTTPHeaderField: name) }
        request.httpBody = Data(#"{"confirm":true}"#.utf8)
        let response: HTTPURLResponse
        do { (_, response) = try await http.send(request) } catch is URLError { throw AccountDeletionError.offline }
        switch response.statusCode {
        case 200..<300: return
        case 401: throw AccountDeletionError.wrongPassword                 // the sign-in is too old: confirm the password again
        default: throw AccountDeletionError.failed
        }
    }
}
