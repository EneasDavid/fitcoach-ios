import Foundation

/// A única `URLSession` que o app usa para o seu próprio tráfego HTTP (backend e parceiros).
///
/// - TLS 1.2 no mínimo e ATS sempre ligado (o Info.plist não abre exceções).
/// - Validação do sistema **e** pinning de SPKI (`PinnedSessionDelegate`) para os hosts com pins configurados.
///   Pins vêm da chave `FCPinnedSPKI` do Info.plist (`host → [pin base64]`), sempre com um pin reserva.
/// - Sessão efêmera: sem cache em disco, sem cookies e sem credenciais persistidas.
///
/// Chamadas ao backend ainda levam o ID token do Firebase e o token do App Check (JWTs assinados,
/// verificados no servidor), então uma requisição forjada ou alterada no caminho é recusada.
public enum SecureSession {
    public static let shared: URLSession = make(policy: policyFromInfoPlist())

    public static func make(policy: PinningPolicy) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.tlsMinimumSupportedProtocolVersion = .TLSv12
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 20
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration, delegate: PinnedSessionDelegate(policy: policy), delegateQueue: nil)
    }

    /// Lê `FCPinnedSPKI` (dicionário host → lista de pins). Sem a chave, nenhum host é pinado (só a validação do sistema vale).
    public static func policyFromInfoPlist(_ bundle: Bundle = .main) -> PinningPolicy {
        let raw = bundle.object(forInfoDictionaryKey: "FCPinnedSPKI") as? [String: [String]] ?? [:]
        return policy(from: raw)
    }

    static func policy(from raw: [String: [String]]) -> PinningPolicy {
        var pins: [String: Set<String>] = [:]
        for (host, values) in raw {
            let valid = Set(values.filter { Data(base64Encoded: $0)?.count == 32 })
            if !valid.isEmpty { pins[host.lowercased()] = valid }
        }
        return PinningPolicy(pinsByHost: pins)
    }
}
