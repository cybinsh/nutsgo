#if canImport(UIKit)
import UIKit
import LinkPresentation

/// Presents `UIActivityViewController` directly on the topmost UIKit view controller instead of
/// wrapping it inside a SwiftUI `.sheet`. Hosting `UIActivityViewController` inside a SwiftUI sheet
/// (especially nested inside another sheet) can desynchronize UIKit's presentation/gesture state
/// on dismissal and leave underlying `List`/`ScrollView` instances unresponsive to scrolling.
@MainActor
enum SystemSharePresenter {
    static func present(items: [Any], onComplete: (() -> Void)? = nil) {
        guard let topVC = topMostViewController() else {
            onComplete?()
            return
        }

        let performPresentation: () -> Void = {
            guard let presenter = topMostViewController(),
                  !(presenter is UIActivityViewController),
                  presenter.presentedViewController == nil,
                  !presenter.isBeingDismissed,
                  !presenter.isBeingPresented else {
                onComplete?()
                return
            }

            let activityVC = UIActivityViewController(activityItems: items, applicationActivities: nil)
            activityVC.completionWithItemsHandler = { _, _, _, _ in
                Task { @MainActor in
                    onComplete?()
                }
            }

            if let popover = activityVC.popoverPresentationController {
                popover.sourceView = presenter.view
                popover.sourceRect = CGRect(
                    x: presenter.view.bounds.midX,
                    y: max(presenter.view.bounds.maxY - 60, 1),
                    width: 1,
                    height: 1
                )
                popover.permittedArrowDirections = []
            }

            presenter.present(activityVC, animated: true)
        }

        // Wait for any in-flight UIKit transition (e.g. closing menu or sheet animation)
        // before presenting the share sheet so UIKit doesn't corrupt touch/scroll state.
        if let coordinator = topVC.transitionCoordinator {
            coordinator.animate(alongsideTransition: nil) { _ in
                Task { @MainActor in
                    performPresentation()
                }
            }
        } else {
            performPresentation()
        }
    }

    private static func topMostViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        let keyWindow = activeScene?.windows.first(where: \.isKeyWindow) ?? activeScene?.windows.first
        guard var top = keyWindow?.rootViewController else { return nil }
        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}

/// Lightweight `UIActivityItemSource` for sharing rendered settlement card images.
/// Returning a tiny `UIImage()` placeholder avoids synchronous main-thread encoding of the full
/// high-res bitmap when opening or cancelling the share sheet, while still advertising an image
/// type so WeChat, Save Image, Copy, and AirDrop appear natively.
nonisolated final class ShareImageActivityItemSource: NSObject, UIActivityItemSource, @unchecked Sendable {
    private let image: UIImage
    private let title: String
    private let thumbnail: UIImage

    init(image: UIImage, title: String) {
        self.image = image
        self.title = title
        self.thumbnail = Self.makeThumbnail(from: image, maxDimension: 180)
        super.init()
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        UIImage()
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        itemForActivityType activityType: UIActivity.ActivityType?
    ) -> Any? {
        image
    }

    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = title
        metadata.imageProvider = NSItemProvider(object: thumbnail)
        metadata.iconProvider = NSItemProvider(object: thumbnail)
        return metadata
    }

    private static func makeThumbnail(from image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let scale = min(maxDimension / max(size.width, size.height), 1.0)
        let targetSize = CGSize(width: max(1, size.width * scale), height: max(1, size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}
#endif
