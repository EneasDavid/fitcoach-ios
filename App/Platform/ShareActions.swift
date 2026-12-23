import Domain
import PresentationKit
import SwiftUI
import UIKit

/// Turns a post into pixels and hands the picture to WhatsApp, Instagram or any other app.
///
/// How each one receives it:
///  * **WhatsApp** has no URL scheme for pictures (`whatsapp://send` takes text only), so the card goes through the system share sheet, where
///    WhatsApp is listed, with the caption next to it.
///  * **Instagram Stories** takes a picture straight from the pasteboard when the build has a Meta App ID. Without one the same picture goes
///    through the share sheet, where Instagram offers Story, Feed and Messages.
///  * Gymrats publishes no sharing API: the share sheet too.
/// Both URL schemes must be listed in `LSApplicationQueriesSchemes` (see project.yml).
@MainActor
struct ShareActions {
    let config: AppConfig

    /// A 1080-pixel-wide PNG of the card: 1080 × 1920 (story) or 1080 × 1350 (post).
    func image(for post: ActivityPost, design: CardDesign) -> UIImage? {
        let renderer = ImageRenderer(content: SharePosterView(post: post, design: design))
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }

    func isAvailable(_ destination: ShareDestination) -> Bool {
        switch destination {
        case .whatsapp: return UIApplication.shared.canOpenURL(URL(string: "whatsapp://")!)
        case .instagramStories: return UIApplication.shared.canOpenURL(URL(string: "instagram-stories://")!)
        case .gymrats, .more: return true
        }
    }

    /// - Parameter onShared: called once the card really left (the share sheet was completed, or Instagram opened).
    func share(_ post: ActivityPost, design: CardDesign, to destination: ShareDestination, onShared: @escaping @MainActor () -> Void) {
        guard let image = image(for: post, design: design) else { return }
        if destination == .instagramStories, design.format == .story, let appID = config.facebookAppID, let png = image.pngData(),
           let url = URL(string: "instagram-stories://share?source_application=\(appID)") {
            // Five minutes on this phone's pasteboard only: long enough for Instagram to read it, never on the student's other devices.
            UIPasteboard.general.setItems([["com.instagram.sharedSticker.backgroundImage": png]],
                                          options: [.expirationDate: Date().addingTimeInterval(300), .localOnly: true])
            UIApplication.shared.open(url) { opened in if opened { Task { @MainActor in onShared() } } }
            return
        }
        systemSheet(image, caption: ShareTextComposer.text(for: post), onShared: onShared)
    }

    private func systemSheet(_ image: UIImage, caption: String, onShared: @escaping @MainActor () -> Void) {
        let controller = UIActivityViewController(activityItems: [image, caption], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in if completed { Task { @MainActor in onShared() } } }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        guard let top else { return }
        // On iPad the sheet is a popover and must point at something.
        controller.popoverPresentationController?.sourceView = top.view
        controller.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 80, width: 1, height: 1)
        top.present(controller, animated: true)
    }
}
