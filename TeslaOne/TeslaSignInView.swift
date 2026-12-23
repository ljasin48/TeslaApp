import SwiftUI
import WebKit

struct TeslaSignInView: View {
    var session: TeslaOAuthSession
    var onCallback: (URL) -> Void
    var onCancel: () -> Void

    var body: some View {
        NavigationStack {
            TeslaSignInWebView(url: session.authorizationURL, onCallback: onCallback)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Sign in with Tesla")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", action: onCancel)
                    }
                }
        }
    }
}

private struct TeslaSignInWebView: UIViewRepresentable {
    var url: URL
    var onCallback: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCallback: onCallback)
    }

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .white
        webView.scrollView.backgroundColor = .white
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.onCallback = onCallback
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var onCallback: (URL) -> Void
        private var handled = false

        init(onCallback: @escaping (URL) -> Void) {
            self.onCallback = onCallback
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            if let url = navigationAction.request.url, TeslaOAuth.isCallback(url) {
                decisionHandler(.cancel)
                finish(url)
                return
            }
            decisionHandler(.allow)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationResponse: WKNavigationResponse,
            decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
        ) {
            if let url = navigationResponse.response.url, TeslaOAuth.isCallback(url) {
                decisionHandler(.cancel)
                finish(url)
                return
            }
            decisionHandler(.allow)
        }

        private func finish(_ url: URL) {
            guard !handled else { return }
            handled = true
            DispatchQueue.main.async {
                self.onCallback(url)
            }
        }
    }
}
