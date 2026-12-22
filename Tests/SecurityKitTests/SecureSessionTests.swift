import Foundation
import Testing
@testable import SecurityKit

@Suite("Secure session")
struct SecureSessionTests {
    @Test func usesEphemeralTLS12SessionWithoutCaches() {
        let session = SecureSession.make(policy: PinningPolicy(pinsByHost: [:]))
        let configuration = session.configuration
        #expect(configuration.tlsMinimumSupportedProtocolVersion == .TLSv12)
        #expect(configuration.urlCache == nil)
        #expect(configuration.httpCookieStorage == nil)
        #expect(session.delegate is PinnedSessionDelegate)
    }

    @Test func keepsOnlyWellFormedSHA256Pins() {
        let good = Data(repeating: 7, count: 32).base64EncodedString()
        let policy = SecureSession.policy(from: ["API.Example.com": [good, "not-a-pin", "AAAA"]])
        #expect(policy.pins(for: "api.example.com") == [good])
        #expect(policy.pins(for: "other.com") == nil)
    }
}
