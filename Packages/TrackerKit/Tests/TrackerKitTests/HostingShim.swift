import SwiftUI

// The layout tests measure views with the Mac's NSHostingView and NSHostingController. So the very
// same test code also runs on an iPhone simulator, these two names exist there too, backed by the
// iPhone's own hosting controller. On the Mac this file adds nothing.
#if !os(macOS)
import UIKit

@MainActor
struct NSHostingView<Content: View> {
    let rootView: Content
    init(rootView: Content) { self.rootView = rootView }

    /// The size the view wants when nothing limits it, like AppKit's fittingSize.
    var fittingSize: CGSize {
        UIHostingController(rootView: rootView)
            .sizeThatFits(in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude))
    }
}

typealias NSHostingController = UIHostingController
#endif
