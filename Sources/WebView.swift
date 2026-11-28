import SwiftUI
import UIKit
import WebKit

enum AppConfig {
    /// App 启动时加载的地址。
    ///
    /// 默认是 DeepSeek 官方的开源 API 前端：https://github.com/deepseek-ai/chat-demo
    /// 想换成自己的部署（例如 NextChat / LobeChat 自建页面）时，只改这一行即可。
    static let startURL = URL(string: "https://cdn.deepseek.com/chat-demo/")!

    /// 允许留在 App 内打开的域名，其余链接交给 Safari。
    /// 注意这里按「域名及其子域名」匹配，所以 api.deepseek.com 也被覆盖。
    static let trustedDomains = [
        "deepseek.com",
        "deepseek.ai"
    ]

    static func trusts(url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return trustedDomains.contains { domain in
            host == domain || host.hasSuffix("." + domain)
        }
    }
}

/// 一个最小的 WKWebView 宿主：全屏、持久化存储、下拉刷新、外链用 Safari 打开。
struct WebView: UIViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.allowsInlineMediaPlayback = true

        // 让「思考过程」默认折叠，长对话打开时少渲染一大坨 Markdown
        ThinkingFold.install(on: configuration)

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        webView.backgroundColor = .systemBackground
        webView.scrollView.backgroundColor = .systemBackground
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic

        let refreshControl = UIRefreshControl()
        refreshControl.addTarget(context.coordinator,
                                 action: #selector(Coordinator.refresh(_:)),
                                 for: .valueChanged)
        webView.scrollView.refreshControl = refreshControl

        context.coordinator.webView = webView
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        weak var webView: WKWebView?

        @objc func refresh(_ sender: UIRefreshControl) {
            webView?.reload()
        }

        // MARK: - WKNavigationDelegate

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.scrollView.refreshControl?.endRefreshing()
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            webView.scrollView.refreshControl?.endRefreshing()
        }

        func webView(_ webView: WKWebView,
                     didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) {
            webView.scrollView.refreshControl?.endRefreshing()
            let nsError = error as NSError
            // 主动取消（例如外链被拦截）不算失败
            guard !(nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled) else {
                return
            }
            showOfflinePage(in: webView)
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let targetURL = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }

            let scheme = targetURL.scheme?.lowercased() ?? ""

            if scheme == "http" || scheme == "https" {
                let isSubFrame = navigationAction.targetFrame?.isMainFrame == false
                if isSubFrame || AppConfig.trusts(url: targetURL) {
                    decisionHandler(.allow)
                } else {
                    UIApplication.shared.open(targetURL)
                    decisionHandler(.cancel)
                }
                return
            }

            if scheme == "about" || scheme == "data" || scheme == "blob" || scheme == "javascript" {
                decisionHandler(.allow)
                return
            }

            // mailto:、tel:、weixin: 等交给系统
            UIApplication.shared.open(targetURL)
            decisionHandler(.cancel)
        }

        // MARK: - WKUIDelegate

        func webView(_ webView: WKWebView,
                     createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let targetURL = navigationAction.request.url {
                if AppConfig.trusts(url: targetURL) {
                    webView.load(navigationAction.request)
                } else {
                    UIApplication.shared.open(targetURL)
                }
            }
            return nil
        }

        func webView(_ webView: WKWebView,
                     runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping () -> Void) {
            guard let presenter = topViewController(from: webView) else {
                completionHandler()
                return
            }
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler() })
            presenter.present(alert, animated: true)
        }

        func webView(_ webView: WKWebView,
                     runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping (Bool) -> Void) {
            guard let presenter = topViewController(from: webView) else {
                completionHandler(false)
                return
            }
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
            alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler(true) })
            presenter.present(alert, animated: true)
        }

        func webView(_ webView: WKWebView,
                     runJavaScriptTextInputPanelWithPrompt prompt: String,
                     defaultText: String?,
                     initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping (String?) -> Void) {
            guard let presenter = topViewController(from: webView) else {
                completionHandler(defaultText)
                return
            }
            let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
            alert.addTextField { textField in
                textField.text = defaultText
            }
            alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(nil) })
            alert.addAction(UIAlertAction(title: "好", style: .default) { _ in
                completionHandler(alert.textFields?.first?.text)
            })
            presenter.present(alert, animated: true)
        }

        // MARK: - Helpers

        private func topViewController(from view: UIView) -> UIViewController? {
            guard var controller = view.window?.rootViewController else { return nil }
            while let presented = controller.presentedViewController {
                controller = presented
            }
            return controller
        }

        /// 断网 / 加载失败时的兜底页面（纯 HTML，带一个重试链接）。
        private func showOfflinePage(in webView: WKWebView) {
            let html = """
            <!doctype html>
            <html lang="zh-CN">
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
            <style>
              :root { color-scheme: light dark; }
              html, body { height: 100%; }
              body {
                margin: 0;
                display: flex;
                flex-direction: column;
                align-items: center;
                justify-content: center;
                gap: 10px;
                font-family: -apple-system, "PingFang SC", sans-serif;
                background: #ffffff;
                color: #111111;
              }
              @media (prefers-color-scheme: dark) {
                body { background: #17181c; color: #e8e8ea; }
              }
              h1 { font-size: 19px; font-weight: 600; margin: 0; }
              p { font-size: 14px; opacity: 0.55; margin: 0; }
              a { margin-top: 18px; font-size: 16px; color: #4d6bfe; text-decoration: none; }
            </style>
            </head>
            <body>
              <h1>页面加载失败</h1>
              <p>请检查网络连接后重试</p>
              <a href="\(AppConfig.startURL.absoluteString)">重新加载</a>
            </body>
            </html>
            """
            webView.loadHTMLString(html, baseURL: nil)
        }
    }
}
