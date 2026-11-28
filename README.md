# DeepSeek API 版 iOS App（自签 IPA）

把 DeepSeek 官方的开源网页前端 [chat-demo](https://github.com/deepseek-ai/chat-demo)（线上地址 <https://cdn.deepseek.com/chat-demo/>）包进一个 WKWebView 壳，做成可以装在自己 iPhone / iPad 上的 App：

- 用**自己的 API Key** 聊天，不占用官方 App 的每日对话次数，也不受「长对话 7 天不活跃」这类限制；
- 有独立图标、全屏、无浏览器地址栏，支持导入从官方 App 导出的历史记录；
- 只依赖一个网页 + 一个很小的 Swift 壳，没有后端、没有第三方服务。

> 仅适合个人自用。chat-demo 是 MIT 协议，但「DeepSeek」是深度求索的商标，不要分发或上架。

---

## 为什么官方 App 不行

官方 App 用的是网页端账号额度：每天对话次数有上限、单次输入长度有上限、超时未活跃的长对话会被限制。它不提供「填 API Key 登录」的入口，所以想用 API 只能另找客户端。

而开放平台的 API 是按 token 计费的正规入口，没有每日次数限制——官方为此开源了 chat-demo 这个纯前端演示，只是它是个网页。本仓库就是把那个网页变成 App。

## 方案对比

| 方案 | 成本 | 代价 |
| --- | --- | --- |
| Safari「添加到主屏幕」 | 0 | 打开时仍带 Safari 界面，体验不像 App |
| App Store 第三方客户端（Chatbox、OpenCat、Pal Chat 等） | 0 或内购 | 要把 API Key 填进别人的 App |
| **本仓库：自签 IPA** | 0（免费 Apple ID，7 天重签）或 $99/年 | 需要一台电脑签名，免费证书 7 天到期 |
| TrollStore | 0，永久 | 只支持特定 iOS 版本（大致 14.0–17.0） |

## 这个壳做了什么

- 全屏 WKWebView，加载 `https://cdn.deepseek.com/chat-demo/`
- iPhone 与 iPad 通用（`TARGETED_DEVICE_FAMILY = 1,2`）：iPad 上全屏铺满而不是缩成手机大小，横竖屏、分屏、台前调度都会跟着窗口重新排版
- 持久化存储：API Key、聊天记录存在 App 沙盒里，重启不丢（重签覆盖安装也保留）
- 下拉刷新、侧滑前进/后退
- 站外链接（`deepseek.com` 之外）自动交给 Safari 打开
- 支持页面里的 `alert / confirm / prompt`，以及导入历史记录用的文件选择器
- 断网时显示一个可重试的兜底页，而不是白屏
- 自带 App 图标（`tools/make_icon.py` 生成，可改颜色/图形重新生成）
- **思考过程默认折叠**：注入脚本把每条历史消息的「已思考（用时 N 秒）」区块自动收起；折叠后那部分 Markdown 不再参与渲染，长对话打开和流式输出都更轻。点开过的消息不会再被自动折回去，刷新后恢复默认。

## 目录结构

```
project.yml                     # XcodeGen 工程描述（.xcodeproj 是生成的，不入库）
Support/Info.plist              # App 配置（名称、版本、方向等）
Sources/DeepSeekShellApp.swift  # App 入口
Sources/WebView.swift           # WKWebView 壳 + 地址配置
Sources/ThinkingFold.swift      # 让「思考过程」默认折叠的注入脚本
Sources/Assets.xcassets/        # AppIcon
scripts/build-ipa.sh            # macOS 本机构建脚本
tools/make_icon.py              # 生成图标
.github/workflows/build-ipa.yml # GitHub Actions 自动出 IPA
```

---

## 路线 A：没有 Mac，用 GitHub Actions 打包（推荐）

GitHub 提供免费的 macOS 构建机，公开仓库不消耗额度。

1. 注册/登录 GitHub，新建一个仓库（建议 **Public**，构建免费；Private 也够用）。
2. 把本目录整个上传上去（网页拖拽上传，或 `git init && git add . && git commit && git push`）。
3. 打开仓库的 **Actions** 页 → 左侧 **Build unsigned IPA** → **Run workflow**。
   首次 push 到 `main` 也会自动触发。
4. 等 3–5 分钟，构建完成后在该次运行的 **Artifacts** 里下载 `DeepSeek-unsigned-ipa`。
   下载到的是 zip，**解压**后得到 `DeepSeek.ipa`。
5. 把 IPA 装到 iPhone（Windows 电脑即可）：
   - **Sideloadly**：填 Apple ID 和密码（会生成专用密码），拖入 IPA，Start。免费证书 7 天有效。
   - **AltStore + AltServer**：同一 Wi-Fi 下自动续签，适合长期用。
   - **付费开发者账号（$99/年）**：签名有效 1 年，Xcode 或 Sideloadly 都可以签。
   - **TrollStore**：符合版本要求时永久有效、无需重签。
6. 首次打开若提示「未受信任的开发者」：设置 → 通用 → VPN 与设备管理 → 信任你的 Apple ID。

> 免费 Apple ID 的 7 天限制是苹果的证书策略，不是这个 App 的问题。到期后重新签一次、覆盖安装即可，App 内的聊天记录和 API Key 都会保留（保持同一 bundle id + 同一签名证书）。

## 路线 B：有 Mac

```bash
brew install xcodegen
./scripts/build-ipa.sh        # 产物：DeepSeek.ipa
```

也可以 `xcodegen generate` 后用 Xcode 打开 `DeepSeekShell.xcodeproj`，选自己的 Team 直接真机运行（这样签出来能用 7 天/1 年，取决于账号）。

---

## 装好之后

1. 打开 App，进设置页填入 API Key（`sk-` 开头，在 <https://platform.deepseek.com> 创建并充值）。
2. 直接开始聊天。费用按 token 计，不再有每日次数上限。
3. 想把官方 App 的历史搬过来：官方 App 里「设置 → 导出聊天记录」，得到一个 JSON；在 chat-demo 的导入入口选这个文件即可。
4. 换模型、温度等参数都在页面设置里。

## 想改点什么

| 想改 | 改哪里 |
| --- | --- |
| 启动地址（换成自建 NextChat/LobeChat 等） | `Sources/WebView.swift` → `AppConfig.startURL` |
| App 显示名 | `Support/Info.plist` → `CFBundleDisplayName` |
| 包名（换包名等于全新安装，数据不继承） | `project.yml` → `PRODUCT_BUNDLE_IDENTIFIER` |
| 支持哪些设备（是否含 iPad） | `project.yml` → `TARGETED_DEVICE_FAMILY`，并同步改 `Support/Info.plist` → `UIDeviceFamily` |
| 哪些链接留在 App 内 | `Sources/WebView.swift` → `AppConfig.trustedDomains` |
| 图标 | 改 `tools/make_icon.py` 里的颜色/图形后重新运行 |
| 思考过程是否默认折叠 | `Sources/WebView.swift` 里去掉 `ThinkingFold.install(on:)` 一行即关闭；`ThinkingFold.swift` → `collapseWhileStreaming` 控制「正在思考」的那条要不要也折 |

改完重新跑一次 Actions 就行。

## 常见问题

- **打开白屏/一直转圈**：先在手机 Safari 里打开 <https://cdn.deepseek.com/chat-demo/> 确认网络可达（该页在境外 CDN，通常国内可直连）。
- **7 天后打不开**：证书过期。重新签名覆盖安装，数据不丢。
- **提示无法验证 App**：设置 → 通用 → VPN 与设备管理 → 信任。
- **API Key 安全吗**：只存在 App 沙盒的 localStorage 里，不会上传到任何第三方；但手机丢了就等于丢了 Key，建议在开放平台随时吊销重建。
- **能上架 App Store 吗**：不能。WebView 套壳会被拒，而且涉及 DeepSeek 商标。自用即可。
- **为什么思考过程被自动收起了**：壳里注入的脚本会在页面打开后，把每条历史消息的思考区块按下它自己的折叠按钮收起来（这样那部分 Markdown 会被 React 卸载，长对话打开更快）。如果某次页面改版导致按钮点不动，脚本会退一步用 CSS 把这部分藏起来，视觉上一样是收起的。你手动点开的那一条会被记住，不会再被折回去。
- **页面改版后折叠失效了**：脚本靠「带 `title-` 前缀的类名 + 父级 `area-`」定位，前端若改结构会匹配不上——此时只会退化成「不折叠」，不会弄坏页面。如果发现新版类名前缀变了，改 `Sources/ThinkingFold.swift` 里的 `title-` / `area-` 前缀即可。
- **iPad 上只显示手机那么大一块**：旧工程只声明了 iPhone 设备族（`TARGETED_DEVICE_FAMILY = 1`），iPad 会按兼容模式缩放运行。现在改成 `1,2` 并补齐了 iPad 图标，重新装一遍新版 IPA 就是全屏了（同 bundle id 覆盖安装，记录和 Key 都在）。
