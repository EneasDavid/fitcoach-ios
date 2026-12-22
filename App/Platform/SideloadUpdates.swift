import SecurityKit
import SwiftUI

/// Avisa, ao abrir o app, que há uma build mais nova do .ipa de demonstração.
///
/// Só fica ativo nas builds de sideload (geradas pelo workflow `ipa.yml` com a condição `SIDELOAD`).
/// Compara o número da build instalada (CFBundleVersion = número da execução do GitHub Actions)
/// com a linha `Build: N` da release fixa `ipa`. Não envia nada: só lê a release pública.
@MainActor
@Observable
final class SideloadUpdateChecker {
    struct Update: Identifiable, Equatable {
        let id: Int
    }

    var available: Update?

    static let installGuide = URL(string: "https://github.com/EneasDavid/fitcoach-ios/blob/main/docs/IPA.md")!
    static let ipaURL = "https://github.com/EneasDavid/fitcoach-ios/releases/download/ipa/FitCoach-demo-sem-assinatura.ipa"
    /// Abre direto no AltStore / SideStore, que reinstalam o .ipa com o Apple ID da pessoa.
    static let altStoreInstall = URL(string: "altstore://install?url=\(ipaURL)")!
    static let sideStoreInstall = URL(string: "sidestore://install?url=\(ipaURL)")!
    private static let releaseAPI = URL(string: "https://api.github.com/repos/EneasDavid/fitcoach-ios/releases/tags/ipa")!

    static var isEnabled: Bool {
        #if SIDELOAD
        return true
        #else
        return false
        #endif
    }

    func check() async {
        guard Self.isEnabled, available == nil,
              let installed = Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") else { return }
        var request = URLRequest(url: Self.releaseAPI, timeoutInterval: 8)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let result = try? await SecureSession.shared.data(for: request),
              (result.1 as? HTTPURLResponse)?.statusCode == 200,
              let latest = Self.buildNumber(inRelease: result.0),
              latest > installed else { return }
        available = Update(id: latest)
    }

    /// Lê `Build: N` do corpo da release.
    nonisolated static func buildNumber(inRelease data: Data) -> Int? {
        struct Release: Decodable { let body: String? }
        guard let body = (try? JSONDecoder().decode(Release.self, from: data))?.body,
              let range = body.range(of: #"Build:\s*\d+"#, options: .regularExpression) else { return nil }
        return Int(String(body[range].filter(\.isNumber)))
    }
}

struct SideloadUpdatePrompt: ViewModifier {
    @State private var checker = SideloadUpdateChecker()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .task { await checker.check() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await checker.check() } }
            }
            .alert("Nova versão disponível",
                   isPresented: Binding(get: { checker.available != nil },
                                        set: { if !$0 { checker.available = nil } }),
                   presenting: checker.available) { _ in
                Button("Instalar pelo AltStore") { openURL(SideloadUpdateChecker.altStoreInstall) }
                Button("Instalar pelo SideStore") { openURL(SideloadUpdateChecker.sideStoreInstall) }
                Button("Ver como instalar") { openURL(SideloadUpdateChecker.installGuide) }
                Button("Depois", role: .cancel) {}
            } message: { update in
                Text("A build \(update.id) do FitCoach já está pronta. Toque para reinstalar com o seu Apple ID.")
            }
    }
}

extension View {
    /// Mostra o aviso de nova versão nas builds de sideload; nas demais não faz nada.
    func sideloadUpdatePrompt() -> some View { modifier(SideloadUpdatePrompt()) }
}
