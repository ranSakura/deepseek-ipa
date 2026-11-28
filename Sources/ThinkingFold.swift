import Foundation
import WebKit

/// 让历史消息里的「思考过程 / 已思考（用时 N 秒）」区块在打开页面时默认折叠。
///
/// 为什么要在 App 里做：线上那套前端（deepseek-ai/chat-demo）把折叠状态写死成
/// `useState(true)`，既不持久化也没有设置项，所以只能在壳里注入脚本，替用户把
/// 它自己的折叠按钮点一次。
///
/// 做法要点（都是照着源码来的）：
/// 1. 折叠 = React 卸载整个步骤子树，所以折叠后这部分 Markdown 不再参与渲染，
///    长对话滚动、流式输出都会明显变轻，不只是视觉上收起来。
/// 2. 标题行是普通 `div`（类名形如 `title-3f9a1c`），内容区是它的下一个兄弟节点，
///    所以用「有前缀的类名 + 父级 area」定位，不依赖被 hash 掉的完整类名。
/// 3. 用户亲手点过某个区块后打上 `data-dsc-user`，此后永不自动折叠，
///    避免「点开又被折回去」。
/// 4. 正在流式输出（标题带 shimmer 动画）的区块先不折，等这一轮结束再折。
enum ThinkingFold {

    /// 是否连正在流式输出的那一条也立刻折叠（默认不折，方便看实时思考）。
    static let collapseWhileStreaming = false

    /// 把折叠脚本装进 WebView 的配置里（只在主 frame、文档解析完成后执行一次）。
    static func install(on configuration: WKWebViewConfiguration) {
        let script = WKUserScript(source: source,
                                  injectionTime: .atDocumentEnd,
                                  forMainFrameOnly: true)
        configuration.userContentController.addUserScript(script)
    }

    private static var source: String {
        let streaming = collapseWhileStreaming ? "true" : "false"
        return """
        (function () {
          'use strict';
          if (window.__dscFoldInstalled) { return; }
          window.__dscFoldInstalled = true;

          var COLLAPSE_WHILE_STREAMING = \(streaming);
          var SCAN_DELAY = 120;
          var HIDE_CSS_ID = '__dsc-fold-hide';

          function hasPrefix(el, prefix) {
            if (!el || el.nodeType !== 1 || !el.classList) { return false; }
            for (var i = 0; i < el.classList.length; i += 1) {
              if (el.classList[i].indexOf(prefix) === 0) { return true; }
            }
            return false;
          }

          function areaOf(el) {
            var area = el.parentElement;
            return area && hasPrefix(area, 'area-') ? area : null;
          }

          function isOpen(area) { return area.children.length > 1; }

          function isStreaming(area) {
            return !!area.querySelector('[class*="shimmer-"]');
          }

          var handled = new WeakSet();

          function scan() {
            var titles = document.querySelectorAll('div[class*="title-"]');
            var count = 0;
            for (var i = 0; i < titles.length; i += 1) {
              var titleEl = titles[i];
              var area = areaOf(titleEl);
              if (!area || !isOpen(area) || handled.has(area)) { continue; }
              if (area.getAttribute('data-dsc-user') === '1') { continue; }
              if (!COLLAPSE_WHILE_STREAMING && isStreaming(area)) { continue; }
              handled.add(area);
              titleEl.click();
              count += 1;
            }
            if (count > 0 && window.console) {
              console.log('[thinking-fold] collapsed ' + count);
            }
          }

          var pending = null;
          function scheduleScan() {
            if (pending) { return; }
            pending = setTimeout(function () {
              pending = null;
              try { scan(); } catch (error) { /* 页面结构变了就安静退出 */ }
            }, SCAN_DELAY);
          }

          // 用户真实点过的区块永久豁免
          document.addEventListener('pointerdown', function (event) {
            if (!event.isTrusted) { return; }
            var node = event.target;
            while (node && node.nodeType === 1) {
              if (hasPrefix(node, 'title-')) {
                var area = areaOf(node);
                if (area) { area.setAttribute('data-dsc-user', '1'); }
                return;
              }
              node = node.parentElement;
            }
          }, true);

          // 首帧先用 CSS 遮住步骤区，避免「先展开一大片再收起来」的跳动
          function installHideCSS() {
            if (document.getElementById(HIDE_CSS_ID)) { return; }
            var style = document.createElement('style');
            style.id = HIDE_CSS_ID;
            style.textContent = 'div[class*="area-"] > div[class*="title-"] + div { display: none !important; }';
            (document.head || document.documentElement).appendChild(style);
          }

          function removeHideCSS() {
            var style = document.getElementById(HIDE_CSS_ID);
            if (style && style.parentNode) { style.parentNode.removeChild(style); }
          }

          try { installHideCSS(); } catch (error) {}
          // 无论折叠成功与否都要撤掉，避免脚本失效时内容永远看不见
          setTimeout(removeHideCSS, 2000);

          var observer = new MutationObserver(scheduleScan);
          var start = function () {
            observer.observe(document.body, { childList: true, subtree: true });
          };
          if (document.body) { start(); }
          else { document.addEventListener('DOMContentLoaded', start, { once: true }); }

          scan();
          setTimeout(scan, 300);
        })();
        """
    }
}
