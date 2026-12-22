import Foundation
import Testing
@testable import DataKit

@Suite("Password hashing (PBKDF2)")
struct PasswordHashingTests {
    @Test func verifiesTheRightPasswordOnly() {
        let stored = PasswordHashing.hash("demo123")
        #expect(stored.hasPrefix("pbkdf2-sha256$\(PasswordHashing.iterations)$"))
        #expect(PasswordHashing.verify("demo123", against: stored))
        #expect(!PasswordHashing.verify("demo124", against: stored))
    }

    @Test func usesARandomSaltEachTime() {
        #expect(PasswordHashing.hash("same") != PasswordHashing.hash("same"))
    }

    @Test func rejectsMissingOrMalformedHashes() {
        #expect(!PasswordHashing.verify("x", against: nil))
        #expect(!PasswordHashing.verify("x", against: "plain-sha256-hex"))
        #expect(!PasswordHashing.verify("x", against: "pbkdf2-sha256$abc$AAAA$AAAA"))
    }
}
