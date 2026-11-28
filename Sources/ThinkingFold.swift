import Foundation
import WebKit

/// 让历史消息里的「思考过程 / 已思考（用时 N 秒）」区块在打开页面时默认折叠。
///
/// 为什么要在 App 里做：线上那套前端（deepseek-ai/chat-demo）把折叠状态写死成
/// `useState(true)`，既不持久化也没有设置项，所以只能在壳里注入脚本，替用户把
/// 它自己的折叠按钮点一次。
///
/// 做法（两道保险）：
/// 1. 首选：点一次标题行，让 React 自己卸载步骤子树 —— 折叠后这部分 Markdown
///    不再参与渲染，长对话滚动和流式输出都会明显变轻。
/// 2. 兜底：点完 240ms 后如果内容还在（说明页面结构变了、React 没响应），就给该
///    区块打上 `data-dsc-hidec`，用 CSS 把它藏起来，至少视觉上是收起的。
///    这种区块再点标题时由脚本自己把属性摘掉（并拦掉这次点击），不会出现
///    「点开又被折回去」或「点开一片空白」。
/// 3. 用户亲手点过的区块打 `data-dsc-user`，此后永不自动折叠。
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
          var SCAN_DELAY = 150;
          var VERIFY_DELAY = 240;
          var FIRST_PAINT_MS = 2500;
          var HIDE_ATTR = 'data-dsc-hidec';
          var USER_ATTR = 'data-dsc-user';
          var CSS_ID = '__dsc-fold-css';
          var FIRST_CSS_ID = '__dsc-fold-first';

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

          // 折叠 = 步骤容器被卸载，所以「有没有第二个子元素」就是开合状态
          function isOpen(area) { return area.children.length > 1; }

          function isStreaming(area) { return !!area.querySelector('[class*="shimmer-"]'); }

          function hideByCSS(area) { area.setAttribute(HIDE_ATTR, '1'); }

          var handled = new WeakSet();

          function fold(area, title) {
            try { title.click(); } catch (error) {}
            window.setTimeout(function () {
              if (isOpen(area)) { hideByCSS(area); }
            }, VERIFY_DELAY);
          }

          function scan() {
            var titles = document.querySelectorAll('div[class*="title-"]');
            var count = 0;
            for (var i = 0; i < titles.length; i += 1) {
              var title = titles[i];
              var area = areaOf(title);
              if (!area || handled.has(area)) { continue; }
              if (area.getAttribute(USER_ATTR) === '1') { continue; }
              if (!isOpen(area)) { handled.add(area); continue; }
              if (!COLLAPSE_WHILE_STREAMING && isStreaming(area)) { continue; }
              handled.add(area);
              fold(area, title);
              count += 1;
            }
            if (count > 0 && window.console) {
              console.log('[thinking-fold] fold ' + count);
            }
          }

          var pending = null;
          function scheduleScan() {
            if (pending) { return; }
            pending = window.setTimeout(function () {
              pending = null;
              try { scan(); } catch (error) { /* 页面结构变了就安静退出 */ }
            }, SCAN_DELAY);
          }

          // 用户真实点击：打永久豁免；CSS 兜底折叠的区块则由这里负责展开
          document.addEventListener('click', function (event) {
            if (!event.isTrusted) { return; }
            var node = event.target;
            var title = null;
            while (node && node.nodeType === 1) {
              if (hasPrefix(node, 'title-')) { title = node; break; }
              node = node.parentElement;
            }
            if (!title) { return; }
            var area = areaOf(title);
            if (!area) { return; }
            area.setAttribute(USER_ATTR, '1');
            if (area.getAttribute(HIDE_ATTR) === '1') {
              // 这块是 CSS 藏起来的，React 那边仍是「展开」状态；
              // 若让 React 收到这次点击，它会卸载内容，用户点开就成了空白。
              area.removeAttribute(HIDE_ATTR);
              handled.add(area);
              event.stopPropagation();
              event.preventDefault();
            }
          }, true);

          // 首帧先整体遮住步骤区，避免「先展开一大片再收起来」的跳动
          function addStyle(id, css, isFirstPaint) {
            if (document.getElementById(id)) { return; }
            var style = document.createElement('style');
            style.id = id;
            style.textContent = css;
            (document.head || document.documentElement).appendChild(style);
            if (isFirstPaint) {
              window.setTimeout(function () {
                if (style.parentNode) { style.parentNode.removeChild(style); }
              }, FIRST_PAINT_MS);
            }
          }

          try {
            addStyle(FIRST_CSS_ID,
                     'div[class*="area-"] > div[class*="title-"] + div{display:none !important}',
                     true);
            addStyle(CSS_ID,
                     'div[class*="area-"][' + HIDE_ATTR + '="1"] > div[class*="title-"] + div{display:none !important}' +
                     'div[class*="area-"][' + HIDE_ATTR + '="1"] > div[class*="title-"] svg:last-of-type{transform:rotate(-90deg)}',
                     false);
          } catch (error) {}

          var observer = new MutationObserver(scheduleScan);
          var start = function () {
            observer.observe(document.body, { childList: true, subtree: true });
          };
          if (document.body) { start(); }
          else { document.addEventListener('DOMContentLoaded', start, { once: true }); }

          scan();
          window.setTimeout(scan, 400);
          window.setTimeout(scan, 1200);
        })();
        """
    }
}
