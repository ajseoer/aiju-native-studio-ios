import SwiftUI
import UniformTypeIdentifiers

struct RealSmartEditFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void

    @State private var mode = "concat"
    @State private var concatUrls = ""
    @State private var trimUrl = ""
    @State private var startSec = "0"
    @State private var endSec = "15"
    @State private var showUpload = false
    @State private var uploading = false
    @State private var uploadLabel = ""
    @State private var busy = false
    @State private var statusText = ""
    @State private var resultUrl = ""
    @State private var taskId = ""
    @State private var pollTask: Task<Void, Never>?
    @State private var toastText = ""

    private var api: AijuVoiceApi { store.voiceApi }

    private func toast(_ s: String) {
        toastText = s
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if toastText == s { toastText = "" }
        }
    }

    private func uploadFile(_ url: URL) {
        guard !uploading else { return }
        uploading = true
        uploadLabel = "正在读取视频…"
        Task { @MainActor in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let name = url.lastPathComponent.isEmpty ? "video.mp4" : url.lastPathComponent
                let up = try await api.uploadMedia(data: data, name: name, mime: rfImageMime(name, fallback: "video/mp4")) { pct in
                    Task { @MainActor in uploadLabel = "上传中 \(min(99, pct))%" }
                }
                let resolved = rfResolve(up.url)
                if mode == "concat" {
                    var lines = concatUrls.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                    lines.append(resolved)
                    concatUrls = lines.joined(separator: "\n")
                } else {
                    trimUrl = resolved
                }
                uploadLabel = ""
                toast("视频已上传：\(up.name)")
            } catch {
                uploadLabel = ""
                toast("上传失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
            uploading = false
        }
    }

    private func startEdit() {
        guard store.isLoggedIn else {
            toast("请先登录后使用视频剪辑")
            onShowLogin()
            return
        }
        guard !busy && !uploading else { return }
        var payload: [String: Any] = ["task": "mediakit_edit", "mode": mode]
        if mode == "concat" {
            let urls = concatUrls.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            guard urls.count >= 2 else {
                toast("视频拼接至少需要 2 个视频地址")
                return
            }
            payload["video_urls"] = urls
        } else {
            let url = trimUrl.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !url.isEmpty else {
                toast("请填写或上传要裁剪的视频")
                return
            }
            guard let a = Double(startSec.trimmingCharacters(in: .whitespacesAndNewlines)),
                  let b = Double(endSec.trimmingCharacters(in: .whitespacesAndNewlines)),
                  a >= 0, b > a else {
                toast("开始时间不能小于 0，结束时间必须大于开始时间")
                return
            }
            payload["video_url"] = url
            payload["start_time"] = a
            payload["end_time"] = b
        }
        resultUrl = ""
        taskId = ""
        busy = true
        statusText = "正在提交剪辑任务…"
        pollTask?.cancel()
        pollTask = Task { @MainActor in
            do {
                let jid = try await api.promoStart(payload: payload)
                if Task.isCancelled { return }
                taskId = jid
                statusText = "正在处理视频剪辑…"
                var fails = 0
                for _ in 0..<260 {
                    if Task.isCancelled { return }
                    try? await Task.sleep(nanoseconds: 1_800_000_000)
                    if Task.isCancelled { return }
                    let st: [String: Any]
                    do {
                        st = try await api.promoStatus(jobId: jid)
                        fails = 0
                    } catch {
                        fails += 1
                        if fails >= 8 { throw error }
                        continue
                    }
                    let status = rfStr(st, "status").lowercased()
                    if status == "done" {
                        let r = (st["result"] as? [String: Any]) ?? [:]
                        let d = (r["data"] as? [String: Any]) ?? r
                        let out = rfStr(d, "video_url", "url")
                        guard !out.isEmpty else { throw VoiceApiError("没有返回成片地址") }
                        let full = rfResolve(out)
                        resultUrl = full
                        busy = false
                        let kind = mode == "trim" ? "视频裁剪" : "视频拼接"
                        let now = rfMs()
                        let name = "智能剪辑 · \(kind) · \(rfStamp())"
                        let job: [String: Any] = [
                            "id": rfNewId("vedit"),
                            "kind": "edit",
                            "mode": mode,
                            "job_id": jid,
                            "task_id": rfStr(d, "task_id"),
                            "name": name,
                            "display_name": name,
                            "source_url": mode == "trim" ? trimUrl : concatUrls,
                            "video_url": out,
                            "videoUrl": full,
                            "url": full,
                            "status": "done",
                            "created": now,
                            "updated": now
                        ]
                        let saved = await rfSaveQuickJob(api, kind: "edit", job: job)
                        statusText = saved ? "剪辑完成，已保存到云端项目管理" : "剪辑完成，云端保存失败"
                        toast(statusText)
                        return
                    }
                    if status == "failed" {
                        let msg = rfStr(st, "error", "message")
                        throw VoiceApiError(msg.isEmpty ? "AI MediaKit 处理失败" : msg)
                    }
                    statusText = "正在处理视频剪辑…"
                }
                throw VoiceApiError("剪辑超时，请重试")
            } catch {
                busy = false
                statusText = "剪辑失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)"
                toast(statusText)
            }
        }
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    RealPageHeader(title: "智能剪辑", subtitle: "服务器极速拼接 / 裁剪 · AI MediaKit 兜底", onBack: onBack)
                    StudioFlowHeaderView(
                        steps: ["选择视频", "剪辑设置", "生成成片"],
                        activeStep: resultUrl.isEmpty ? (busy ? 2 : (mode == "concat" ? 0 : 1)) : 2,
                        statusText: busy ? "剪辑中" : (resultUrl.isEmpty ? "待剪辑" : "已剪辑"),
                        onNewProject: onNewProject,
                        onStatusClick: { startEdit() },
                        onStepClick: { _ in }
                    )
                    if !store.isLoggedIn {
                        FeatureGuestBannerView(onShowLogin: onShowLogin)
                    }

                    RealCard("视频来源", subtitle: "支持公网视频 URL 或上传本地视频；上传后自动填入。") {
                        HStack(spacing: 8) {
                            ChoiceChipView(label: "视频拼接", selected: mode == "concat") {
                                if !busy { mode = "concat" }
                            }
                            ChoiceChipView(label: "视频裁剪", selected: mode == "trim") {
                                if !busy { mode = "trim" }
                            }
                        }
                        if mode == "concat" {
                            AijuTextEditor(text: $concatUrls, placeholder: "每行一个视频地址，至少 2 个\nhttps://…/a.mp4\nhttps://…/b.mp4", minHeight: 110)
                                .disabled(busy)
                        } else {
                            AijuTextField(title: "要裁剪的视频地址", text: $trimUrl)
                                .disabled(busy)
                            HStack(spacing: 8) {
                                AijuTextField(title: "开始秒", text: $startSec)
                                    .keyboardType(.decimalPad)
                                AijuTextField(title: "结束秒", text: $endSec)
                                    .keyboardType(.decimalPad)
                            }
                            .disabled(busy)
                        }
                        Button {
                            if !uploading && !busy { showUpload = true }
                        } label: {
                            Text(uploading ? (uploadLabel.isEmpty ? "上传中…" : uploadLabel) : "上传本地视频")
                                .font(.system(size: 13, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                        }
                        .buttonStyle(AijuOutlineButtonStyle())
                        .disabled(uploading || busy)
                    }

                    RealCard("开始剪辑") {
                        if !statusText.isEmpty {
                            Text(statusText)
                                .font(.system(size: 12))
                                .foregroundColor(statusText.contains("失败") ? Color(hex: "B42318") : AijuTheme.textSecondary)
                        }
                        Button(busy ? "正在剪辑…" : "开始剪辑") { startEdit() }
                            .buttonStyle(AijuPrimaryButtonStyle())
                            .disabled(!store.isLoggedIn || busy || uploading)
                            .opacity(store.isLoggedIn && !busy && !uploading ? 1 : 0.45)
                    }

                    if !resultUrl.isEmpty {
                        RealCard("成片", subtitle: "已自动保存到项目管理 · 视频剪辑") {
                            DemoVideoPlayerView(urlString: resultUrl)
                            HStack(spacing: 8) {
                                Button("打开 / 下载成片") {
                                    if let u = URL(string: resultUrl) { UIApplication.shared.open(u) }
                                }
                                .buttonStyle(AijuPrimaryButtonStyle())
                                Button("复制地址") {
                                    UIPasteboard.general.string = resultUrl
                                    toast("成片地址已复制")
                                }
                                .buttonStyle(AijuOutlineButtonStyle())
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 30)
            }
            .background(AijuTheme.bg)
            RealToastOverlay(text: toastText)
        }
        .fileImporter(isPresented: $showUpload, allowedContentTypes: [.movie]) { result in
            switch result {
            case .success(let url): uploadFile(url)
            case .failure(let err): toast("选择视频失败：\(err.localizedDescription)")
            }
        }
        .onDisappear {
            pollTask?.cancel()
            pollTask = nil
        }
    }
}
