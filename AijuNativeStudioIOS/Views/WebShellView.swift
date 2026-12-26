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

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, UIDocumentPickerDelegate, WKScriptMessageHandler, URLSessionDownloadDelegate {
        weak var webView: WKWebView?
        private var openPanelCompletion: (([URL]?) -> Void)?
        private var lastForegroundCheck: TimeInterval = 0
        private var galleryProgressView: UIView?
        private var galleryProgressLabel: UILabel?
        private var galleryProgressBar: UIProgressView?
        private var galleryBgSession: URLSession?
        private var galleryBgTask: URLSessionDownloadTask?
        private var galleryPendingName: String = ""
        private var galleryBgResumeCount: Int = 0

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

        private func buildGalleryProgressViewIfNeeded() {
            if galleryProgressView != nil { return }
            guard let host = topController()?.view else { return }
            let box = UIView()
            box.backgroundColor = UIColor(red: 1.0, green: 0.992, blue: 0.976, alpha: 1.0)
            box.layer.cornerRadius = 16
            box.layer.borderWidth = 1
            box.layer.borderColor = UIColor(red: 0.91, green: 0.86, blue: 0.82, alpha: 1.0).cgColor
            box.layer.shadowColor = UIColor.black.cgColor
            box.layer.shadowOpacity = 0.16
            box.layer.shadowRadius = 12
            box.layer.shadowOffset = CGSize(width: 0, height: 4)
            box.translatesAutoresizingMaskIntoConstraints = false
            let label = UILabel()
            label.font = UIFont.systemFont(ofSize: 14, weight: .medium)
            label.textColor = UIColor(red: 0.13, green: 0.09, blue: 0.07, alpha: 1.0)
            label.text = "正在保存到相册 0%"
            label.translatesAutoresizingMaskIntoConstraints = false
            let bar = UIProgressView(progressViewStyle: .bar)
            bar.progressTintColor = UIColor(red: 1.0, green: 0.416, blue: 0.169, alpha: 1.0)
            bar.trackTintColor = UIColor(red: 0.95, green: 0.91, blue: 0.87, alpha: 1.0)
            bar.translatesAutoresizingMaskIntoConstraints = false
            box.addSubview(label)
            box.addSubview(bar)
            host.addSubview(box)
            NSLayoutConstraint.activate([
                box.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 16),
                box.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -16),
                box.bottomAnchor.constraint(equalTo: host.safeAreaLayoutGuide.bottomAnchor, constant: -96),
                label.topAnchor.constraint(equalTo: box.topAnchor, constant: 12),
                label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 16),
                label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -16),
                bar.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 8),
                bar.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 16),
                bar.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -16),
                bar.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -12)
            ])
            galleryProgressView = box
            galleryProgressLabel = label
            galleryProgressBar = bar
        }

        private func showGalleryProgress(_ pct: Double, text: String? = nil) {
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.buildGalleryProgressViewIfNeeded()
                let p = max(0.0, min(100.0, pct))
                self.galleryProgressView?.isHidden = false
                self.galleryProgressBar?.setProgress(Float(p / 100.0), animated: true)
                self.galleryProgressLabel?.text = text ?? "正在保存到相册 \(Int(p))%"
            }
        }

        private func hideGalleryProgress() {
            DispatchQueue.main.async { [weak self] in
                self?.galleryProgressView?.isHidden = true
            }
        }

        private func directVideoURL(_ raw: String) -> URL? {
            guard let url = URL(string: raw) else { return nil }
            if url.path == "/api/download",
               let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let file = comps.queryItems?.first(where: { $0.name == "file" })?.value,
               !file.isEmpty {
                let baseName = (file as NSString).lastPathComponent
                if let encoded = baseName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) {
                    var portPart = ""
                    if let port = url.port { portPart = ":\(port)" }
                    if let direct = URL(string: "\(url.scheme ?? "https")://\(url.host ?? "ainiseo.com")\(portPart)/mj/files/\(encoded)") {
                        return direct
                    }
                }
            }
            return url
        }

        private func fmtStorageMB(_ bytes: Int64) -> String {
            String(format: "%.1fMB", Double(bytes) / 1048576.0)
        }

        private func probeVideoSize(_ url: URL) async throws -> Int64 {
            var req = URLRequest(url: url)
            req.timeoutInterval = 30
            req.setValue("bytes=0-0", forHTTPHeaderField: "Range")
            req.setValue("Mozilla/5.0 AijuStudio/1.2.37", forHTTPHeaderField: "User-Agent")
            let (_, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                throw NSError(domain: "aiju.gallery", code: 1, userInfo: [NSLocalizedDescriptionKey: "服务器没有返回视频信息"])
            }
            if http.statusCode == 206,
               let cr = http.value(forHTTPHeaderField: "Content-Range"),
               let totalPart = cr.split(separator: "/").last,
               let total = Int64(String(totalPart).trimmingCharacters(in: .whitespaces)) {
                return total
            }
            if (200..<300).contains(http.statusCode) && http.expectedContentLength > 0 {
                return http.expectedContentLength
            }
            throw NSError(domain: "aiju.gallery", code: 2, userInfo: [NSLocalizedDescriptionKey: "获取视频大小失败 HTTP \(http.statusCode)"])
        }

        private func downloadVideoChunked(url: URL, total: Int64, to dest: URL, progress: @escaping (Double) -> Void) async throws {
            if total <= 0 { throw NSError(domain: "aiju.gallery", code: 3, userInfo: [NSLocalizedDescriptionKey: "视频大小无效"]) }
            let fm = FileManager.default
            if !fm.createFile(atPath: dest.path, contents: nil, attributes: nil) {
                throw NSError(domain: "aiju.gallery", code: 4, userInfo: [NSLocalizedDescriptionKey: "无法创建临时文件"])
            }
            let fh = try FileHandle(forWritingTo: dest)
            defer { try? fh.close() }
            try fh.truncate(atOffset: UInt64(total))
            let chunkSize: Int64 = 3 * 1024 * 1024
            var start: Int64 = 0
            while start < total {
                let end = min(total - 1, start + chunkSize - 1)
                var pos = start
                var attempt = 0
                var lastErr: Error?
                while pos <= end && attempt < 12 {
                    attempt += 1
                    do {
                        var req = URLRequest(url: url)
                        req.timeoutInterval = 120
                        req.setValue("Mozilla/5.0 AijuStudio/1.2.37", forHTTPHeaderField: "User-Agent")
                        req.setValue("bytes=\(pos)-\(end)", forHTTPHeaderField: "Range")
                        let (data, resp) = try await URLSession.shared.data(for: req)
                        guard let http = resp as? HTTPURLResponse else {
                            throw NSError(domain: "aiju.gallery", code: 5, userInfo: [NSLocalizedDescriptionKey: "网络响应异常"])
                        }
                        guard http.statusCode == 206 else {
                            throw NSError(domain: "aiju.gallery", code: 5, userInfo: [NSLocalizedDescriptionKey: "下载失败 HTTP \(http.statusCode)"])
                        }
                        if let cr = http.value(forHTTPHeaderField: "Content-Range"),
                           let rangePart = cr.split(separator: " ").last,
                           let startPart = rangePart.split(separator: "-").first,
                           let gotStart = Int64(String(startPart)),
                           gotStart != pos {
                            throw NSError(domain: "aiju.gallery", code: 5, userInfo: [NSLocalizedDescriptionKey: "分片位置不一致"])
                        }
                        guard !data.isEmpty else {
                            throw NSError(domain: "aiju.gallery", code: 5, userInfo: [NSLocalizedDescriptionKey: "连接中断"])
                        }
                        try fh.seek(toOffset: UInt64(pos))
                        try fh.write(contentsOf: data)
                        pos += Int64(data.count)
                        progress(Double(pos) * 100.0 / Double(total))
                        if pos <= end {
                            throw NSError(domain: "aiju.gallery", code: 5, userInfo: [NSLocalizedDescriptionKey: "连接中断，继续重试"])
                        }
                    } catch {
                        lastErr = error
                        if attempt < 12 {
                            let ns = UInt64(600_000_000 * min(attempt, 4))
                            try? await Task.sleep(nanoseconds: ns)
                        }
                    }
                }
                if pos <= end {
                    throw lastErr ?? NSError(domain: "aiju.gallery", code: 6, userInfo: [NSLocalizedDescriptionKey: "下载分片超时"])
                }
                start = end + 1
            }
        }

        private func getGalleryBgSession() -> URLSession {
            if let s = galleryBgSession { return s }
            let cfg = URLSessionConfiguration.background(withIdentifier: "com.aiju.studio.ios.gallery")
            cfg.sessionSendsLaunchEvents = true
            cfg.isDiscretionary = false
            cfg.waitsForConnectivity = true
            cfg.timeoutIntervalForRequest = 120
            cfg.timeoutIntervalForResource = 3600
            let s = URLSession(configuration: cfg, delegate: self, delegateQueue: OperationQueue.main)
            galleryBgSession = s
            return s
        }

        private func saveVideoToPhotos(urlString: String, fileName: String) {
            /* 20261226 ios_bg_download: 后台 URLSession 下载，返回桌面/锁屏继续下载，完成后写入系统相册 */
            guard let url = directVideoURL(urlString) else {
                showGalleryToast("视频地址无效")
                return
            }
            if let old = galleryBgTask {
                old.cancel()
                galleryBgTask = nil
            }
            galleryPendingName = fileName
            galleryBgResumeCount = 0
            showGalleryProgress(0, text: "正在准备保存到相册…")
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
                guard let self = self else { return }
                guard status == .authorized || status == .limited else {
                    self.hideGalleryProgress()
                    self.showGalleryToast("请在系统设置中允许访问相册")
                    return
                }
                DispatchQueue.main.async {
                    var req = URLRequest(url: url)
                    req.timeoutInterval = 120
                    req.setValue("Mozilla/5.0 AijuStudio/1.2.37", forHTTPHeaderField: "User-Agent")
                    let session = self.getGalleryBgSession()
                    let task = session.downloadTask(with: req)
                    self.galleryBgTask = task
                    self.showGalleryProgress(0, text: "正在下载并保存到相册 0%")
                    task.resume()
                }
            }
        }

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
            guard downloadTask == galleryBgTask, totalBytesExpectedToWrite > 0 else { return }
            let pct = min(100.0, max(0.0, Double(totalBytesWritten) * 100.0 / Double(totalBytesExpectedToWrite)))
            showGalleryProgress(pct, text: "正在下载并保存到相册 \(Int(pct))%")
        }

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
            guard downloadTask == galleryBgTask else { return }
            var name = galleryPendingName.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty { name = "aiju_video.mp4" }
            name = name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "\\", with: "_")
            let lower = name.lowercased()
            if !(lower.hasSuffix(".mp4") || lower.hasSuffix(".mov") || lower.hasSuffix(".m4v")) {
                name += ".mp4"
            }
            let dest = FileManager.default.temporaryDirectory.appendingPathComponent("aiju_\(Int(Date().timeIntervalSince1970 * 1000))_\(name)")
            try? FileManager.default.removeItem(at: dest)
            do {
                try FileManager.default.moveItem(at: location, to: dest)
            } catch {
                hideGalleryProgress()
                showGalleryToast("保存到相册失败：无法写入临时文件")
                return
            }
            showGalleryProgress(100, text: "正在写入相册 100%")
            let bg = UIApplication.shared.beginBackgroundTask(withName: "aiju_save_photo") {}
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: dest)
            }) { [weak self] success, error in
                try? FileManager.default.removeItem(at: dest)
                DispatchQueue.main.async {
                    self?.hideGalleryProgress()
                    self?.galleryBgTask = nil
                    if success {
                        self?.showGalleryToast("视频已保存到相册")
                    } else {
                        self?.showGalleryToast("保存到相册失败：" + (error?.localizedDescription ?? "未知错误"))
                    }
                    UIApplication.shared.endBackgroundTask(bg)
                }
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            guard let error = error else { return }
            guard task == galleryBgTask else { return }
            let ns = error as NSError
            if ns.code == NSURLErrorCancelled { return }
            if let resumeData = ns.userInfo[NSURLSessionDownloadTaskResumeData] as? Data,
               galleryBgResumeCount < 4 {
                galleryBgResumeCount += 1
                let next = session.downloadTask(withResumeData: resumeData)
                galleryBgTask = next
                next.resume()
                return
            }
            hideGalleryProgress()
            galleryBgTask = nil
            showGalleryToast("保存到相册失败：" + error.localizedDescription)
        }

    }
}
