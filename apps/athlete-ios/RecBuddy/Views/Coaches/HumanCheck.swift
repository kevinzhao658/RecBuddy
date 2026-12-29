import SwiftUI
import WebKit

/// The website's human check, shown inside coach sign-up. Each token works
/// once, so change the view's `id` to get a new one.
struct HumanCheck: UIViewRepresentable {
    let onToken: (String) -> Void

    /// On the same website as the confirmation page.
    static let page: URL = {
        let confirmed = (Bundle.main.object(forInfoDictionaryKey: "EmailConfirmRedirect") as? String).flatMap(URL.init(string:))
        let site = confirmed?.host() == nil ? URL(string: "https://recbuddy.app/confirmed")! : confirmed!
        return URL(string: "/human-check", relativeTo: site)!.absoluteURL
    }()

    func makeCoordinator() -> Coordinator { Coordinator(onToken: onToken) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(context.coordinator, name: "humanCheck")
        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        view.navigationDelegate = context.coordinator
        view.load(URLRequest(url: Self.page))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) { context.coordinator.onToken = onToken }

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "humanCheck")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var onToken: (String) -> Void
        init(onToken: @escaping (String) -> Void) { self.onToken = onToken }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, let token = message.body as? String else { return }
            onToken(token)
        }

        /// Cloudflare's links open in Safari, so this never turns into a browser.
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard action.navigationType == .linkActivated, let url = action.request.url else { return .allow }
            await UIApplication.shared.open(url)
            return .cancel
        }
    }
}
