import SwiftUI

extension View {
    /// For the main screen of a tab with its own NavigationStack. Inside the
    /// tab pager UIKit drops the large title's side margin; this restores it.
    func pagedTitleMargin() -> some View {
        background(NavigationHook { nav, _ in
            nav.navigationBar.layoutMargins.left = 16
            nav.navigationBar.layoutMargins.right = 16
        })
    }

    /// For a pushed screen that hides the navigation bar. UIKit turns off the
    /// swipe from the left edge there; this turns it back on.
    func swipeToGoBack() -> some View {
        background(NavigationHook { nav, hook in
            var swipes = [nav.interactivePopGestureRecognizer]
            // iOS 26 goes back with a second recognizer that covers the whole screen.
            if #available(iOS 26, *) { swipes.append(nav.interactiveContentPopGestureRecognizer) }
            for swipe in swipes {
                swipe?.isEnabled = true
                swipe?.delegate = hook
            }
        })
    }
}

/// Reaches the UINavigationController behind a NavigationStack.
private struct NavigationHook: UIViewControllerRepresentable {
    let apply: (UINavigationController, Hook) -> Void
    func makeUIViewController(context: Context) -> Hook { Hook(apply: apply) }
    func updateUIViewController(_ vc: Hook, context: Context) {}

    final class Hook: UIViewController, UIGestureRecognizerDelegate {
        private let apply: (UINavigationController, Hook) -> Void
        init(apply: @escaping (UINavigationController, Hook) -> Void) {
            self.apply = apply
            super.init(nibName: nil, bundle: nil)
        }
        required init?(coder: NSCoder) { fatalError("not used") }

        override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); run() }
        override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); run() }
        private func run() { if let nav = navigationController { apply(nav, self) } }

        /// Only with a screen to go back to: allowing it on the first one
        /// freezes the stack.
        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            (navigationController?.viewControllers.count ?? 0) > 1
        }
    }
}
