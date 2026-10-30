#if DEBUG
import SwiftUI

/// @witness ModelViewControllerTests.testAPreviewDrawsTheContentAndFollowsASwitch
struct AppKitPreview: NSViewControllerRepresentable {
    @Environment(LocalizationManager.self) private var loc
    let make: @MainActor (LocalizationManager) -> ModelViewController

    func makeNSViewController(context: Context) -> ModelViewController { make(loc) }

    func updateNSViewController(_ controller: ModelViewController, context: Context) {
        controller.render()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: ModelViewController, context: Context) -> CGSize? {
        controller.view.fittingSize
    }
}
#endif
