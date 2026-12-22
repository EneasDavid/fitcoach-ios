import CommonCrypto
import Foundation
import Security

/// Senhas guardadas localmente (diretório de demonstração) com PBKDF2-HMAC-SHA256 e sal aleatório,
/// no formato `pbkdf2-sha256$<iterações>$<sal base64>$<hash base64>`.
/// Um hash simples (SHA-256) seria rápido demais para quem tentasse adivinhar a senha por força bruta.
enum PasswordHashing {
    static let iterations: UInt32 = 120_000
    private static let saltLength = 16
    private static let keyLength = 32

    static func hash(_ password: String) -> String {
        var salt = [UInt8](repeating: 0, count: saltLength)
        if SecRandomCopyBytes(kSecRandomDefault, saltLength, &salt) != errSecSuccess {
            salt = (0..<saltLength).map { _ in UInt8.random(in: .min ... .max) }
        }
        let key = derive(password, salt: salt, iterations: iterations)
        return "pbkdf2-sha256$\(iterations)$\(Data(salt).base64EncodedString())$\(Data(key).base64EncodedString())"
    }

    static func verify(_ password: String, against stored: String?) -> Bool {
        guard let parts = stored?.split(separator: "$"), parts.count == 4, parts[0] == "pbkdf2-sha256",
              let rounds = UInt32(parts[1]),
              let salt = Data(base64Encoded: String(parts[2])),
              let expected = Data(base64Encoded: String(parts[3])) else { return false }
        let actual = derive(password, salt: [UInt8](salt), iterations: rounds)
        guard actual.count == expected.count else { return false }
        var difference: UInt8 = 0                                       // comparação em tempo constante
        for (a, b) in zip(actual, expected) { difference |= a ^ b }
        return difference == 0
    }

    private static func derive(_ password: String, salt: [UInt8], iterations: UInt32) -> [UInt8] {
        let passwordBytes = Array(password.utf8)
        var derived = [UInt8](repeating: 0, count: keyLength)
        let status = passwordBytes.withUnsafeBufferPointer { pw in
            pw.withMemoryRebound(to: Int8.self) { pwChars in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),
                                     pwChars.baseAddress, passwordBytes.count,
                                     salt, salt.count,
                                     CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), iterations,
                                     &derived, keyLength)
            }
        }
        precondition(status == kCCSuccess, "PBKDF2 falhou")
        return derived
    }
}
