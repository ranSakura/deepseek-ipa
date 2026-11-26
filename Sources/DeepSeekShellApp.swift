import SwiftUI
import UIKit

@main
struct DeepSeekShellApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .background(Color(uiColor: .systemBackground))
        }
    }
}

struct ContentView: View {
    var body: some View {
        WebView(url: AppConfig.startURL)
            // 让 WKWebView 自己处理键盘，避免 SwiftUI 与 WebKit 双重位移
            .ignoresSafeArea(.keyboard)
    }
}
