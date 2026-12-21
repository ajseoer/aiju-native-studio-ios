import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import AVFoundation
import CoreMedia

private struct RealCloneSegment: Identifiable {
    let id: String
    var summary: String
    var prompt: String
    var seconds: Int
    var videoUrl: String = ""
}

struct RealMotionCloneFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void

    @State private var showVideoPicker = false
    @State private var uploadingVideo = false
    @State private var uploadLabel = ""
    @State private var refVideoName = ""
    @State private var refVideoUrl = ""
    @State private var refVideoPath = ""
    @State private var sourceSeconds = 0.0
    @State private var linkInput = ""
    @State private var linkBusy = false
    @State private var showImagePicker = false
    @State private var imagePickerItems: [PhotosPickerItem] = []
    @State private var uploadingImages = false
    @State private var refImages: [RealUploadItem] = []
    @State private var notes = ""
    @State private var analysis: [String: Any] = [:]
    @State private var segments: [RealCloneSegment] = []
    @State private var models: [RealVideoModel] = []
    @State private var modelName = ""
    @State private var busy = false
    @State private var busyLabel = ""
    @State private var statusText = ""
    @State private var progress = 0
    @State private var finalVideoUrl = ""
    @State private var projectId = rfNewId("vr")
    @State private var genTask: Task<Void, Never>?
    @State private var toastText = ""

    private var api: AijuVoiceApi { store.voiceApi }
    private var selectedModel: RealVideoModel? {
        models.first(where: { $0.name == modelName }) ?? models.first
    }
    private var hasSource: Bool {
        !refVideoUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !refVideoPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func toast(_ s: String) {
        toastText = s
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if toastText == s { toastText = "" }
        }
    }

    private func loadModels() async {
        do {
            let raw = try await api.videoModels()
            var parsed = rfParseModels(raw)
            let ve = parsed.filter { ($0.name + " " + $0.label).lowercased().contains("videoedit") || ($0.name + " " + $0.label).contains("动作迁移") }
            if !ve.isEmpty { parsed = ve }
            else {
                let hw = parsed.filter { $0.name.lowercased().contains("happywan") || $0.name.lowercased().contains("aimasker") }
                if !hw.isEmpty { parsed = hw }
            }
            if parsed.isEmpty {
                parsed = [RealVideoModel(name: "HappyWan VideoEdit", label: "HappyWan 动作迁移（原片编辑·换人）", minSec: 2, maxSec: 45)]
            }
            models = parsed
            if modelName.isEmpty || !parsed.contains(where: { $0.name == modelName }) {
                modelName = parsed.first?.name ?? ""
            }
        } catch {
            models = [RealVideoModel(name: "HappyWan VideoEdit", label: "HappyWan 动作迁移（原片编辑·换人）", minSec: 2, maxSec: 45)]
            if modelName.isEmpty { modelName = models[0].name }
        }
    }

    private func uploadVideo(_ url: URL) {
        guard store.isLoggedIn else {
            toast("请先登录后上传参考视频")
            onShowLogin()
            return
        }
        guard !uploadingVideo && !busy else { return }
        uploadingVideo = true
        uploadLabel = "正在读取视频…"
        Task { @MainActor in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let name = url.lastPathComponent.isEmpty ? "reference.mp4" : url.lastPathComponent
                let asset = AVURLAsset(url: url)
                let duration = try? await asset.load(.duration)
                let secs = duration.map { CMTimeGetSeconds($0) } ?? 0
                uploadLabel = "上传中 0%"
                let data = try Data(contentsOf: url)
                let up = try await api.uploadMedia(data: data, name: name, mime: rfImageMime(name, fallback: "video/mp4")) { pct in
                    Task { @MainActor in uploadLabel = "上传中 \(min(99, pct))%" }
                }
                refVideoName = up.name
                refVideoUrl = up.url
                refVideoPath = ""
                sourceSeconds = secs.isFinite && secs > 0 ? Double(secs) : 0
                uploadLabel = ""
                toast("参考视频已上传：\(up.name)")
            } catch {
                uploadLabel = ""
                toast("上传失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
            uploadingVideo = false
        }
    }

    private func importLink() {
        let raw = linkInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { toast("请输入抖音分享链接或视频直链"); return }
        guard store.isLoggedIn else { onShowLogin(); return }
        guard !linkBusy && !uploadingVideo && !busy else { return }
        linkBusy = true
        Task { @MainActor in
            do {
                let r = try await api.cloneFetch(url: raw)
                let u = rfStr(r, "url", "path")
                guard !u.isEmpty else { throw VoiceApiError("下载失败：没有返回视频地址") }
                refVideoName = rfStr(r, "name").isEmpty ? rfBasename(u) : rfStr(r, "name")
                refVideoUrl = u
                refVideoPath = rfStr(r, "path")
                sourceSeconds = rfDouble(r, "seconds")
                linkInput = ""
                toast("参考视频已导入：\(refVideoName)")
            } catch {
                toast("导入失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
            linkBusy = false
        }
    }

    private func loadPickedImages() async {
        guard !imagePickerItems.isEmpty else { return }
        uploadingImages = true
        let items = imagePickerItems
        imagePickerItems = []
        let errs = await rfUploadPickedImages(api, items: items, prefix: "clone_ref") { item in
            if refImages.count < 9 && !refImages.contains(where: { $0.url == item.url }) {
                refImages.append(item)
            }
        }
        uploadingImages = false
        if !errs.isEmpty { toast(errs.first ?? "参考图上传失败") }
    }

    private func analyzeAndPlan() {
        guard store.isLoggedIn else {
            toast("请先登录后使用动作复刻")
            onShowLogin()
            return
        }
        guard !busy else { return }
        guard hasSource else {
            toast("请先上传参考视频或导入视频链接")
            return
        }
        let sourceUrl = refVideoPath.isEmpty ? refVideoUrl : refVideoPath
        busy = true
        busyLabel = "AI 正在拆解参考视频…"
        statusText = busyLabel
        progress = 0
        Task { @MainActor in
            do {
                let analyzePayload: [String: Any] = [
                    "task": "video_replica_analyze",
                    "source_url": sourceUrl,
                    "source_seconds": sourceSeconds,
                    "notes": notes
                ]
                let ra = try await api.promoWait(payload: analyzePayload)
                let ad: [String: Any] = (ra["data"] as? [String: Any]) ?? ra
                analysis = ad
                busyLabel = "正在生成分镜方案…"
                statusText = busyLabel
                let planPayload: [String: Any] = [
                    "task": "video_replica_plan",
                    "fast": false,
                    "analysis": ad,
                    "source_seconds": sourceSeconds,
                    "notes": notes
                ]
                let rp = try await api.promoWait(payload: planPayload)
                let pd: [String: Any] = (rp["data"] as? [String: Any]) ?? rp
                let arr = (pd["segments"] as? [[String: Any]]) ?? []
                var parsed: [RealCloneSegment] = []
                for o in arr {
                    let summary = rfStr(o, "summary", "title")
                    let prompt = rfStr(o, "prompt")
                    if summary.isEmpty && prompt.isEmpty { continue }
                    let sec = max(2, min(45, rfInt(o, "seconds") == 0 ? 15 : rfInt(o, "seconds")))
                    parsed.append(RealCloneSegment(
                        id: rfNewId("vseg"),
                        summary: summary.isEmpty ? String(prompt.prefix(28)) : summary,
                        prompt: prompt.isEmpty ? summary : prompt,
                        seconds: sec
                    ))
                }
                if parsed.isEmpty {
                    let total = max(2.0, sourceSeconds > 0 ? sourceSeconds : 15.0)
                    let n = max(1, min(4, Int(ceil(total / 45.0))))
                    let per = max(2, min(45, Int(round(total / Double(n)))))
                    for i in 0..<n {
                        parsed.append(RealCloneSegment(
                            id: rfNewId("vseg"),
                            summary: "第 \(i + 1) 段",
                            prompt: "严格按参考视频顺序完成这一段的所有动作，人物使用图1原创角色，保持图1的长相、发型和服装；镜头、场景和光线参考参考视频。",
                            seconds: per
                        ))
                    }
                }
                segments = parsed
                busy = false
                busyLabel = ""
                statusText = "已拆解并生成 \(segments.count) 段视频分镜"
                toast(statusText)
            } catch {
                busy = false
                busyLabel = ""
                statusText = "拆解失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)"
                toast(statusText)
            }
        }
    }

    private func startGenerate() {
        guard store.isLoggedIn else {
            toast("请先登录后生成视频")
            onShowLogin()
            return
        }
        guard !busy else { return }
        guard hasSource else { toast("请先上传参考视频"); return }
        guard !refImages.isEmpty else { toast("请先上传角色参考图"); return }
        guard !segments.isEmpty else { toast("请先拆解参考视频生成分镜"); return }
        guard let model = selectedModel else { toast("未获取到可用视频模型"); return }
        let sourceUrl = refVideoPath.isEmpty ? refVideoUrl : refVideoPath
        let refUrls = refImages.map { $0.url }
        finalVideoUrl = ""
        progress = 0
        busy = true
        busyLabel = "正在生成第 1/\(segments.count) 段…"
        statusText = busyLabel
        genTask?.cancel()
        genTask = Task { @MainActor in
            do {
                var urls: [String] = []
                var segStart = 0.0
                for index in segments.indices {
                    if Task.isCancelled { return }
                    let seg = segments[index]
                    let sec = max(model.minSec, min(model.maxSec, seg.seconds))
                    busyLabel = "正在生成第 \(index + 1)/\(segments.count) 段…"
                    statusText = busyLabel
                    let prompt = "【视频复刻｜原片 \(String(format: "%.1f", segStart))-\(String(format: "%.1f", segStart + Double(sec))) 秒】" +
                        (seg.prompt.isEmpty ? (seg.summary.isEmpty ? "人物按参考视频完成动作" : seg.summary) : seg.prompt) +
                        "\n【声音与口型】人物全程不要说话、不要生成台词/对白/旁白/字幕，只做动作。只保留环境声和动作声。"
                    let segPayload: [String: Any] = [
                        "summary": seg.summary,
                        "beats": [["prompt": prompt, "line": ""] as [String: Any]]
                    ]
                    let payload: [String: Any] = [
                        "prompts": [prompt],
                        "images": [String](),
                        "character_refs": refUrls,
                        "image_prompt": "参考视频复刻画面，人物使用图1原创角色，保持参考图的长相、发型和服装，竖屏 9:16，真实摄影，无文字、字幕、水印。",
                        "project_id": projectId,
                        "source_url": sourceUrl,
                        "source_seconds": sourceSeconds,
                        "source_times": [segStart],
                        "compose_frames": true,
                        "seconds": sec,
                        "audio_b64": "",
                        "voice": "",
                        "narration": "",
                        "model": model.name,
                        "billing_seconds": sec,
                        "segments": [segPayload]
                    ]
                    let tid = try await api.submitVideo(payload: payload)
                    var done = false
                    var fails = 0
                    for _ in 0..<120 {
                        if Task.isCancelled { await api.cancelVideo(taskId: tid); return }
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        let q: [String: Any]
                        do {
                            q = try await api.queryVideo(taskId: tid)
                            fails = 0
                        } catch {
                            fails += 1
                            if fails >= 5 { throw error }
                            continue
                        }
                        let r = rfQueryResult(q)
                        if r.progress > 0 {
                            progress = min(99, Int((Double(index) + Double(r.progress) / 100.0) / Double(max(1, segments.count)) * 100))
                        }
                        if rfIsDoneStatus(r.status) {
                            guard !r.url.isEmpty else { throw VoiceApiError("生成完成但没有返回视频地址") }
                            urls.append(r.url)
                            if index < segments.count { segments[index].videoUrl = r.url }
                            done = true
                            break
                        }
                        if rfIsFailStatus(r.status) {
                            throw VoiceApiError(r.error.isEmpty ? "第 \(index + 1) 段生成失败" : r.error)
                        }
                        statusText = "第 \(index + 1)/\(segments.count) 段：AI 正在生成视频…"
                    }
                    if !done { throw VoiceApiError("第 \(index + 1) 段生成超时") }
                    segStart += Double(sec)
                    progress = Int(Double(index + 1) / Double(max(1, segments.count)) * 95)
                }
                busyLabel = "全部分段完成，正在合成成片…"
                statusText = busyLabel
                let merged: String
                if urls.count == 1 {
                    merged = urls[0]
                } else {
                    merged = try await api.mergeVideos(files: urls.map { rfBasename($0) }, audioUrl: refVideoUrl, projectId: projectId)
                }
                let full = rfResolve(merged)
                finalVideoUrl = full
                progress = 100
                busy = false
                let now = rfMs()
                let total = segments.reduce(0) { $0 + $1.seconds }
                let segArr: [[String: Any]] = segments.map { s in
                    [
                        "summary": s.summary, "prompt": s.prompt, "seconds": s.seconds, "video_url": s.videoUrl
                    ]
                }
                let planSegs: [[String: Any]] = segments.map { s in
                    ["summary": s.summary, "prompt": s.prompt, "seconds": s.seconds]
                }
                let sourcePayload: [String: Any] = [
                    "name": refVideoName, "url": refVideoUrl, "path": refVideoPath, "seconds": sourceSeconds
                ]
                let planPayload: [String: Any] = [
                    "title": "视频分镜", "seconds": total, "segments": planSegs
                ]
                let prodPayload: [String: Any] = [
                    "video": ["url": merged, "remote": full] as [String: Any],
                    "job": ["status": "done"] as [String: Any],
                    "clips": [String: Any]()
                ]
                let item: [String: Any] = [
                    "id": projectId,
                    "step": 3,
                    "name": "视频复刻 · \(rfStamp())",
                    "nameLocked": false,
                    "source": sourcePayload,
                    "refs": refImages.map { ["name": $0.name, "url": $0.url] as [String: Any] },
                    "notes": notes,
                    "analysis": analysis,
                    "plan": planPayload,
                    "segments": segArr,
                    "model": model.name,
                    "prod": prodPayload,
                    "updated": now,
                    "archivedAt": now
                ]
                let saved = await rfSaveCloudArray(api, key: "aiju_video_replica_projects", item: item)
                if let d = try? JSONSerialization.data(withJSONObject: item), let s = String(data: d, encoding: .utf8) {
                    _ = try? await api.userDataSave(data: ["aiju_video_replica_state": s])
                }
                statusText = saved ? "成片已生成，已保存到云端项目管理" : "成片已生成，云端保存失败"
                toast(statusText)
            } catch {
                busy = false
                busyLabel = ""
                statusText = "生成失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)"
                toast(statusText)
            }
        }
    }

    private func splitSource() -> String {
        refVideoUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? refVideoPath : refVideoUrl
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    RealPageHeader(title: "动作复刻", subtitle: "参考视频 + 角色参考图，拆解动作并生成同款 AI 视频", onBack: onBack)
                    StudioFlowHeaderView(
                        steps: ["参考资料", "视频分镜", "生成成片"],
                        activeStep: !finalVideoUrl.isEmpty ? 2 : (segments.isEmpty ? 0 : (busy ? 2 : 1)),
                        statusText: busy ? "生成中 \(progress)%" : (!finalVideoUrl.isEmpty ? "已成片" : (segments.isEmpty ? (hasSource ? "待拆解" : "待上传参考") : "分镜已就绪")),
                        onNewProject: onNewProject,
                        onStatusClick: segments.isEmpty ? { analyzeAndPlan() } : { startGenerate() },
                        onStepClick: { _ in }
                    )
                    if !store.isLoggedIn {
                        FeatureGuestBannerView(onShowLogin: onShowLogin)
                    }

                    RealCard("参考视频", subtitle: "上传本地视频，或粘贴抖音分享链接 / 视频直链") {
                        Button {
                            if !uploadingVideo && !busy { showVideoPicker = true }
                        } label: {
                            VStack(spacing: 5) {
                                Image(systemName: "video.badge.plus").font(.system(size: 26)).foregroundColor(AijuTheme.textSecondary)
                                Text(uploadingVideo ? (uploadLabel.isEmpty ? "上传中…" : uploadLabel) : (hasSource ? "重新选择参考视频" : "选择本地参考视频"))
                                    .font(.system(size: 13, weight: .bold)).foregroundColor(AijuTheme.text)
                                if !refVideoName.isEmpty {
                                    Text("\(refVideoName)" + (sourceSeconds > 0 ? " · \(String(format: "%.1f", sourceSeconds)) 秒" : ""))
                                        .font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary).lineLimit(1)
                                }
                            }
                            .padding(.vertical, 15)
                            .frame(maxWidth: .infinity)
                            .background(AijuTheme.bg.opacity(0.55))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(AijuTheme.line.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(uploadingVideo || busy)
                        HStack(spacing: 8) {
                            AijuTextField(title: "抖音分享链接 / 视频直链", text: $linkInput)
                                .disabled(busy || linkBusy)
                            Button(linkBusy ? "导入中…" : "导入") { importLink() }
                                .buttonStyle(AijuOutlineButtonStyle())
                                .disabled(busy || linkBusy)
                        }
                    }

                    RealCard("角色参考图", subtitle: "上传原创角色图锁定人物长相、发型与服装（建议 1–2 张）") {
                        Button {
                            if !uploadingImages && !busy { showImagePicker = true }
                        } label: {
                            Text(uploadingImages ? "正在上传参考图…" : (refImages.isEmpty ? "选择角色参考图" : "继续添加参考图 \(refImages.count)/9"))
                                .font(.system(size: 13, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                        }
                        .buttonStyle(AijuOutlineButtonStyle())
                        .disabled(uploadingImages || busy)
                        RealUploadStrip(items: refImages) { item in
                            if !busy { refImages.removeAll(where: { $0.id == item.id }) }
                        }
                        AijuTextEditor(text: $notes, placeholder: "补充说明（选填）：人物、场景、动作要求…", minHeight: 66)
                            .disabled(busy)
                        Button(busy && busyLabel.contains("拆解") ? "AI 正在拆解…" : "AI 拆解参考视频并生成分镜") {
                            analyzeAndPlan()
                        }
                        .buttonStyle(AijuPrimaryButtonStyle())
                        .disabled(!store.isLoggedIn || busy || uploadingVideo || uploadingImages || !hasSource)
                        .opacity(store.isLoggedIn && !busy && !uploadingVideo && !uploadingImages && hasSource ? 1 : 0.45)
                    }

                    if !segments.isEmpty {
                        RealCard("视频分镜", subtitle: "共 \(segments.count) 段 · 可修改提示词与秒数") {
                            ForEach(segments.indices, id: \.self) { idx in
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text("第 \(idx + 1) 段").font(.system(size: 12, weight: .bold))
                                        Spacer()
                                        Text(segments[idx].videoUrl.isEmpty ? "未生成" : "已生成")
                                            .font(.system(size: 10))
                                            .foregroundColor(segments[idx].videoUrl.isEmpty ? AijuTheme.textSecondary : AijuTheme.green)
                                    }
                                    TextField("摘要", text: Binding(
                                        get: { segments[idx].summary },
                                        set: { if !busy { segments[idx].summary = $0 } }
                                    ))
                                    .font(.system(size: 12))
                                    .padding(8)
                                    .background(AijuTheme.bg.opacity(0.5))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    TextEditor(text: Binding(
                                        get: { segments[idx].prompt },
                                        set: { if !busy { segments[idx].prompt = $0 } }
                                    ))
                                    .font(.system(size: 12))
                                    .frame(minHeight: 70)
                                    .padding(4)
                                    .background(AijuTheme.bg.opacity(0.5))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    HStack {
                                        Text("秒数").font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                                        TextField("15", text: Binding(
                                            get: { String(segments[idx].seconds) },
                                            set: { if !busy { segments[idx].seconds = max(2, min(45, Int($0) ?? segments[idx].seconds)) } }
                                        ))
                                        .keyboardType(.numberPad)
                                        .font(.system(size: 12))
                                        .frame(width: 60)
                                        .padding(6)
                                        .background(AijuTheme.bg.opacity(0.5))
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                }
                                .padding(9)
                                .background(AijuTheme.surface)
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(AijuTheme.line.opacity(0.6), lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                    }

                    RealCard("生成成片") {
                        Text("视频模型")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                        PickerBoxView(
                            selectedValue: modelName,
                            options: models.map { PickerOption(value: $0.name, label: $0.label) },
                            onSelect: { modelName = $0 }
                        )
                        .disabled(busy)
                        if busy {
                            ProgressView(value: Double(max(0, min(100, progress))), total: 100).tint(AijuTheme.primary)
                        }
                        if !statusText.isEmpty {
                            Text(statusText)
                                .font(.system(size: 12))
                                .foregroundColor(statusText.contains("失败") ? Color(hex: "B42318") : AijuTheme.textSecondary)
                        }
                        Button(busy ? (busyLabel.isEmpty ? "正在生成…" : busyLabel) : "开始生成视频") {
                            startGenerate()
                        }
                        .buttonStyle(AijuPrimaryButtonStyle())
                        .disabled(!store.isLoggedIn || busy || uploadingVideo || uploadingImages || segments.isEmpty || refImages.isEmpty)
                        .opacity(store.isLoggedIn && !busy && !uploadingVideo && !uploadingImages && !segments.isEmpty && !refImages.isEmpty ? 1 : 0.45)
                        if busy {
                            Button("停止生成") {
                                genTask?.cancel()
                                genTask = nil
                                busy = false
                                statusText = "已停止生成"
                            }
                            .buttonStyle(AijuOutlineButtonStyle())
                        }
                    }

                    if !finalVideoUrl.isEmpty {
                        RealCard("成片", subtitle: "已保存到项目管理 · 视频复刻") {
                            DemoVideoPlayerView(urlString: finalVideoUrl)
                            HStack(spacing: 8) {
                                Button("打开 / 下载成片") {
                                    if let u = URL(string: finalVideoUrl) { UIApplication.shared.open(u) }
                                }
                                .buttonStyle(AijuPrimaryButtonStyle())
                                Button("复制地址") {
                                    UIPasteboard.general.string = finalVideoUrl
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
        .fileImporter(isPresented: $showVideoPicker, allowedContentTypes: [.movie]) { result in
            switch result {
            case .success(let url): uploadVideo(url)
            case .failure(let err): toast("选择视频失败：\(err.localizedDescription)")
            }
        }
        .photosPicker(isPresented: $showImagePicker, selection: $imagePickerItems, matching: .images)
        .onChange(of: imagePickerItems) { _ in Task { await loadPickedImages() } }
        .task { await loadModels() }
        .onDisappear {
            genTask?.cancel()
            genTask = nil
        }
    }
}
