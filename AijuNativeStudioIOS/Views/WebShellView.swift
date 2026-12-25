import SwiftUI
import WebKit
import UniformTypeIdentifiers
import UIKit
import Photos

/// 纯网页壳模式：APP 直接承载 ainiseo.com 网页端工作台，网页端发布后 APP 实时生效。
struct WebShellView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        BackgroundAudioKeeper.shared.activate()
        let ucc = config.userContentController
        ucc.add(context.coordinator, name: "aijuNative")
        let bridgeJS = """
        (function(){
          try {
            if (!window.AijuNative) window.AijuNative = {};
            if (!window.AijuNative.setBackgroundTask) {
              window.AijuNative.setBackgroundTask = function(active){
                try { window.webkit.messageHandlers.aijuNative.postMessage({action:'setBackgroundTask', active: !!active}); } catch(e) {}
              };
            }
            if (!window.AijuNative.saveVideoToGallery) {
              window.AijuNative.saveVideoToGallery = function(url, name){
                try { window.webkit.messageHandlers.aijuNative.postMessage({action:'saveVideoToGallery', url:String(url||''), name:String(name||'')}); } catch(e) {}
              };
            }
          } catch(e) {}
        })();
        """
        ucc.addUserScript(WKUserScript(source: bridgeJS, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // 首次升级到网页壳时迁移老原生 APP 的登录 token 到网页 localStorage，避免重新登录。
        let defaults = UserDefaults.standard
        let oldToken = (defaults.string(forKey: "aiju_auth_token") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let migrated = defaults.bool(forKey: "aiju_ios_web_shell_token_migrated")
        if !migrated && !oldToken.isEmpty {
            defaults.set(true, forKey: "aiju_ios_web_shell_token_migrated")
            let escaped = oldToken
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "'", with: "\\'")
            let js = "try{if(!localStorage.getItem('aiju_auth_token')){localStorage.setItem('aiju_auth_token','\(escaped)');document.cookie='aiju_session='+encodeURIComponent('\(escaped)')+'; path=/; secure; SameSite=Lax';}}catch(e){}"
            config.userContentController.addUserScript(
                WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true)
            )
        }
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.keyboardDismissMode = .interactive
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 1, green: 0.98, blue: 0.95, alpha: 1)
        webView.scrollView.backgroundColor = UIColor(red: 1, green: 0.98, blue: 0.95, alpha: 1)
        let refresh = UIRefreshControl()
        refresh.addTarget(context.coordinator, action: #selector(Coordinator.handleRefresh(_:)), for: .valueChanged)
        webView.scrollView.refreshControl = refresh
        context.coordinator.webView = webView
        context.coordinator.loadHome()
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.appWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        NotificationCenter.default.removeObserver(coordinator)
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "aijuNative")
        uiView.stopLoading()
        uiView.navigationDelegate = nil
        uiView.uiDelegate = nil
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, UIDocumentPickerDelegate, WKScriptMessageHandler {
        weak var webView: WKWebView?
        private var openPanelCompletion: (([URL]?) -> Void)?
        private var lastForegroundCheck: TimeInterval = 0

        func loadHome() {
            let ts = Int(Date().timeIntervalSince1970 * 1000)
            guard let url = URL(string: "https://ainiseo.com/aiju/studio/?t=\(ts)") else { return }
            var req = URLRequest(url: url)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            webView?.load(req)
        }

        @objc func handleRefresh(_ sender: UIRefreshControl) {
            loadHome()
        }

        @objc func appWillEnterForeground() {
            let now = Date().timeIntervalSince1970
            guard now - lastForegroundCheck > 2 else { return }
            lastForegroundCheck = now
            checkWebUpdate()
        }

        private func checkWebUpdate() {
            guard let webView = webView else { return }
            let js = "(function(){try{return Array.from(document.scripts||[]).map(function(s){return s.src||''}).join(' ')}catch(e){return ''}})()"
            webView.evaluateJavaScript(js) { [weak self] result, _ in
                guard let self = self else { return }
                let current = (result as? String) ?? ""
                guard let url = URL(string: "https://ainiseo.com/aiju/studio/?t=\(Int(Date().timeIntervalSince1970 * 1000))") else { return }
                var req = URLRequest(url: url)
                req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
                req.timeoutInterval = 8
                URLSession.shared.dataTask(with: req) { data, _, _ in
                    var latest = ""
                    if let data = data, let html = String(data: data, encoding: .utf8),
                       let regex = try? NSRegularExpression(pattern: "app\\.latest\\.js\\?v=([^\"'&\\s]+)"),
                       let m = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
                       let r = Range(m.range(at: 1), in: html) {
                        latest = String(html[r])
                    }
                    DispatchQueue.main.async {
                        if !latest.isEmpty && !current.contains("v=" + latest) {
                            self.loadHome()
                        } else {
                            webView.evaluateJavaScript("window.__aijuRealtimeReconnect && window.__aijuRealtimeReconnect();", completionHandler: nil)
                        }
                    }
                }.resume()
            }
        }

        private func isInternal(_ url: URL) -> Bool {
            let scheme = (url.scheme ?? "").lowercased()
            if scheme == "about" || scheme == "blob" || scheme == "data" { return true }
            if scheme != "http" && scheme != "https" { return false }
            let host = (url.host ?? "").lowercased()
            return host == "ainiseo.com" || host.hasSuffix(".ainiseo.com")
        }

        private func openExternal(_ url: URL) {
            DispatchQueue.main.async {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }
        }

        private func topController() -> UIViewController? {
            var root: UIViewController?
            for scene in UIApplication.shared.connectedScenes {
                if let ws = scene as? UIWindowScene,
                   let w = ws.windows.first(where: { $0.isKeyWindow }) ?? ws.windows.first {
                    root = w.rootViewController
                    break
                }
            }
            var vc = root
            while let p = vc?.presentedViewController { vc = p }
            return vc
        }

        // MARK: - WKNavigationDelegate

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            let scheme = (url.scheme ?? "").lowercased()
            if scheme == "itms-services" || scheme == "tel" || scheme == "mailto" || scheme == "weixin" || scheme == "alipays" {
                openExternal(url)
                decisionHandler(.cancel)
                return
            }
            if scheme == "http" || scheme == "https" {
                if isInternal(url) {
                    decisionHandler(.allow)
                } else {
                    openExternal(url)
                    decisionHandler(.cancel)
                }
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url {
                if isInternal(url) {
                    webView.load(navigationAction.request)
                } else {
                    openExternal(url)
                }
            }
            return nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.scrollView.refreshControl?.endRefreshing()
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            webView.scrollView.refreshControl?.endRefreshing()
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            webView.scrollView.refreshControl?.endRefreshing()
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            loadHome()
        }

        // MARK: - WKUIDelegate

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            DispatchQueue.main.async {
                guard let vc = self.topController() else { completionHandler(); return }
                let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler() })
                vc.present(alert, animated: true)
            }
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            DispatchQueue.main.async {
                guard let vc = self.topController() else { completionHandler(false); return }
                let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
                alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in completionHandler(true) })
                vc.present(alert, animated: true)
            }
        }

        func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
            DispatchQueue.main.async {
                guard let vc = self.topController() else { completionHandler(nil); return }
                let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
                alert.addTextField { tf in tf.text = defaultText }
                alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(nil) })
                alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in
                    completionHandler(alert.textFields?.first?.text)
                })
                vc.present(alert, animated: true)
            }
        }

        @available(iOS 18.4, *)
        func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
            DispatchQueue.main.async {
                guard let vc = self.topController() else { completionHandler(nil); return }
                self.openPanelCompletion = completionHandler
                let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.item], asCopy: true)
                picker.delegate = self
                picker.allowsMultipleSelection = parameters.allowsMultipleSelection
                vc.present(picker, animated: true)
            }
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            openPanelCompletion?(urls)
            openPanelCompletion = nil
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            openPanelCompletion?(nil)
            openPanelCompletion = nil
        }

        // MARK: - WKScriptMessageHandler

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "aijuNative",
                  let body = message.body as? [String: Any],
                  let action = body["action"] as? String else { return }
            if action == "setBackgroundTask" {
                let active = (body["active"] as? Bool) ?? false
                BackgroundAudioKeeper.shared.setTaskActive(active)
            } else if action == "saveVideoToGallery" {
                let url = (body["url"] as? String) ?? ""
                let name = (body["name"] as? String) ?? ""
                saveVideoToPhotos(urlString: url, fileName: name)
            }
        }

        // MARK: - 保存视频到系统相册

        private func showGalleryToast(_ text: String) {
            DispatchQueue.main.async {
                guard let vc = self.topController() else { return }
                let alert = UIAlertController(title: nil, message: text, preferredStyle: .alert)
                vc.present(alert, animated: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    alert.dismiss(animated: true)
                }
            }
        }

        private func saveVideoToPhotos(urlString: String, fileName: String) {
            guard let url = URL(string: urlString),
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else {
                showGalleryToast("视频地址无效")
                return
            }
            showGalleryToast("正在保存视频到相册…")
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
                guard status == .authorized || status == .limited else {
                    self?.showGalleryToast("请在系统设置中允许访问相册")
                    return
                }
                let task = URLSession.shared.downloadTask(with: url) { tmpURL, _, error in
                    guard let tmpURL = tmpURL, error == nil else {
                        self?.showGalleryToast("视频下载失败：" + (error?.localizedDescription ?? "网络错误"))
                        return
                    }
                    var name = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if name.isEmpty { name = "aiju_video.mp4" }
                    name = name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "\\", with: "_")
                    let lower = name.lowercased()
                    if !(lower.hasSuffix(".mp4") || lower.hasSuffix(".mov") || lower.hasSuffix(".m4v")) {
                        name += ".mp4"
                    }
                    let dest = FileManager.default.temporaryDirectory.appendingPathComponent(name)
                    try? FileManager.default.removeItem(at: dest)
                    do {
                        try FileManager.default.moveItem(at: tmpURL, to: dest)
                    } catch {
                        self?.showGalleryToast("保存失败：无法写入临时文件")
                        return
                    }
                    PHPhotoLibrary.shared().performChanges({
                        PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: dest)
                    }) { success, error in
                        try? FileManager.default.removeItem(at: dest)
                        if success {
                            self?.showGalleryToast("视频已保存到相册")
                        } else {
                            self?.showGalleryToast("保存到相册失败：" + (error?.localizedDescription ?? "未知错误"))
                        }
                    }
                }
                task.resume()
            }
        }
    }
}
