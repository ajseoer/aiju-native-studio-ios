import SwiftUI
import PhotosUI

private struct RealMerchantSegment: Identifiable {
    let id: String
    var summary: String
    var prompt: String
    var voiceover: String
    var seconds: Int
    var videoUrl: String = ""
}

struct RealMerchantFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void
    let onOpenTab: (Int) -> Void

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showPicker = false
    @State private var uploading = false
    @State private var images: [RealUploadItem] = []
    @State private var product = ""
    @State private var sellingInput = ""
    @State private var audience = ""
    @State private var platform = "抖音"
    @State private var points: [String] = []
    @State private var hookText = ""
    @State private var hookObject: [String: Any]?
    @State private var scriptTitle = ""
    @State private var script = ""
    @State private var segments: [RealMerchantSegment] = []
    @State private var models: [RealVideoModel] = []
    @State private var modelName = ""
    @State private var busy = false
    @State private var busyLabel = ""
    @State private var statusText = ""
    @State private var progress = 0
    @State private var finalVideoUrl = ""
    @State private var toastText = ""
    @State private var genTask: Task<Void, Never>?

    private let platforms = ["抖音", "视频号", "小红书", "快手", "淘宝"]
    private var api: AijuVoiceApi { store.voiceApi }
    private var selectedModel: RealVideoModel? {
        models.first(where: { $0.name == modelName }) ?? models.first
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
            var parsed = rfParseModels(try await api.videoModels())
            let prefer = parsed.filter { $0.name.lowercased().contains("happywan") || $0.name.lowercased().contains("aimasker") }
            if !prefer.isEmpty { parsed = prefer }
            if parsed.isEmpty {
                parsed = [RealVideoModel(name: "aimasker-happywan-hh", label: "HappyWan 满血（480P）", minSec: 4, maxSec: 45)]
            }
            models = parsed
            if modelName.isEmpty || !parsed.contains(where: { $0.name == modelName }) {
                modelName = parsed.first?.name ?? ""
            }
        } catch {
            models = [RealVideoModel(name: "aimasker-happywan-hh", label: "HappyWan 满血（480P）", minSec: 4, maxSec: 45)]
            if modelName.isEmpty { modelName = models[0].name }
        }
    }

    private func loadPicked() async {
        guard !pickerItems.isEmpty else { return }
        uploading = true
        let items = pickerItems
        pickerItems = []
        let errs = await rfUploadPickedImages(api, items: items, prefix: "merchant") { item in
            if images.count < 9 && !images.contains(where: { $0.url == item.url }) {
                images.append(item)
            }
        }
        uploading = false
        if !errs.isEmpty { toast(errs.first ?? "图片上传失败") }
    }

    private func splitScript(_ text: String, parts: Int) -> [String] {
        let clean = text.replacingOccurrences(of: "\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return [] }
        if parts <= 1 { return [clean] }
        var units = clean.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if units.count < parts {
            let sentences = clean.components(separatedBy: CharacterSet(charactersIn: "。！？!?；;\n")).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            units = sentences.count >= parts ? sentences : clean.split(separator: "\n").map(String.init)
        }
        if units.count <= 1 { return [clean] }
        var out = Array(repeating: "", count: parts)
        let per = max(1, Int(ceil(Double(units.count) / Double(parts))))
        for i in 0..<parts {
            let start = i * per
            if start >= units.count { break }
            let end = min(units.count, start + per)
            out[i] = units[start..<end].joined(separator: " ")
        }
        return out.filter { !$0.isEmpty }
    }

    private func parseSegments(_ d: [String: Any]) -> [RealMerchantSegment] {
        let arr = (d["segments"] as? [[String: Any]]) ?? []
        var out: [RealMerchantSegment] = []
        for o in arr {
            let summary = rfStr(o, "summary", "title")
            let prompt = rfStr(o, "prompt", "visual_prompt")
            if summary.isEmpty && prompt.isEmpty { continue }
            let rawSec = rfInt(o, "seconds")
            let sec = (rawSec >= 1 && rawSec <= 45) ? rawSec : 45
            out.append(RealMerchantSegment(
                id: rfNewId("mseg"),
                summary: summary.isEmpty ? String(prompt.prefix(30)) : summary,
                prompt: prompt.isEmpty ? summary : prompt,
                voiceover: rfStr(o, "voiceover", "dialogue", "narration"),
                seconds: sec
            ))
            if out.count >= 4 { break }
        }
        return out
    }

    private func aiGenerateScript() {
        guard store.isLoggedIn else {
            toast("请先登录爱剧账号")
            onShowLogin()
            return
        }
        guard !busy && !uploading else { return }
        guard !product.isEmpty || !sellingInput.isEmpty || !images.isEmpty else {
            toast("先上传商品图，或填写商品名称 / 商品卖点")
            return
        }
        busy = true
        busyLabel = "AI 正在识别商品并生成带货脚本…"
        statusText = busyLabel
        Task { @MainActor in
            do {
                let imageUrls = images.map { $0.url }
                let analyzePayload: [String: Any] = [
                    "task": "merchant_cf_analyze",
                    "merchant_name": "",
                    "industry": "通用",
                    "product": product.trimmingCharacters(in: .whitespacesAndNewlines),
                    "selling_points": sellingInput.trimmingCharacters(in: .whitespacesAndNewlines),
                    "audience": audience.trimmingCharacters(in: .whitespacesAndNewlines),
                    "offer": "",
                    "competitor": "",
                    "goal": "商品转化",
                    "platform": platform,
                    "template": "通用",
                    "script_style": "auto",
                    "notes": "",
                    "pic_images": imageUrls,
                    "person_image": ""
                ]
                let ra = try await api.promoWait(payload: analyzePayload)
                let ad = (ra["data"] as? [String: Any]) ?? ra
                var parsedPoints: [String] = []
                if let arr = ad["selling_points"] as? [Any] {
                    for item in arr {
                        if let s = item as? String, !s.trimmingCharacters(in: .whitespaces).isEmpty {
                            parsedPoints.append(s.trimmingCharacters(in: .whitespacesAndNewlines))
                        } else if let o = item as? [String: Any] {
                            let t = rfStr(o, "title", "name", "point")
                            let b = rfStr(o, "benefit", "desc", "description")
                            let line = [t, b].filter { !$0.isEmpty }.joined(separator: "：")
                            if !line.isEmpty { parsedPoints.append(line) }
                        }
                        if parsedPoints.count >= 5 { break }
                    }
                }
                if parsedPoints.isEmpty && !sellingInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    parsedPoints = [sellingInput.trimmingCharacters(in: .whitespacesAndNewlines)]
                }
                points = parsedPoints
                let pointsText = parsedPoints.isEmpty ? sellingInput : parsedPoints.joined(separator: "\n")

                let hookPayload: [String: Any] = [
                    "task": "merchant_hooks",
                    "merchant_name": "",
                    "industry": "通用",
                    "product": product,
                    "selling_points": pointsText,
                    "audience": audience,
                    "offer": "",
                    "goal": "商品转化",
                    "style": "",
                    "notes": ""
                ]
                if let rh = try? await api.promoWait(payload: hookPayload) {
                    let hd: [String: Any] = (rh["data"] as? [String: Any]) ?? rh
                    if let hooks = hd["hooks"] as? [[String: Any]],
                       let first = hooks.first(where: { rfBool($0, "recommended") }) ?? hooks.first {
                        hookText = rfStr(first, "line", "text")
                        hookObject = first
                    }
                }

                let hookValue: Any
                if let h = hookObject {
                    hookValue = h
                } else if hookText.isEmpty {
                    hookValue = NSNull()
                } else {
                    hookValue = ["type": "3秒钩子", "line": hookText, "text": hookText] as [String: Any]
                }
                let sellingValue: Any = parsedPoints.isEmpty ? sellingInput : parsedPoints
                let scriptPayload: [String: Any] = [
                    "task": "merchant_cf_script",
                    "merchant_name": "",
                    "industry": "通用",
                    "product": product,
                    "offer": "",
                    "audience": audience,
                    "competitor": "",
                    "goal": "商品转化",
                    "platform": platform,
                    "template": "通用",
                    "script_style": "auto",
                    "person_image": "",
                    "total_seconds": 90,
                    "seconds": 45,
                    "core_points": parsedPoints,
                    "selling_points": sellingValue,
                    "hook": hookValue,
                    "notes": sellingInput.isEmpty ? "" : "商品卖点：\(sellingInput)",
                    "image_count": images.count,
                    "style": ""
                ]
                let rs = try await api.promoWait(payload: scriptPayload)
                let sd = (rs["data"] as? [String: Any]) ?? rs
                scriptTitle = rfStr(sd, "title").isEmpty ? "\(product.isEmpty ? "商品" : product) · 带货脚本" : rfStr(sd, "title")
                script = rfStr(sd, "script")
                var parsed = parseSegments(sd)
                if parsed.isEmpty {
                    let fallbackScript = script.isEmpty ? pointsText : script
                    let chunks = splitScript(fallbackScript, parts: 2)
                    parsed = chunks.enumerated().map { idx, chunk in
                        RealMerchantSegment(
                            id: rfNewId("mseg"),
                            summary: String(chunk.prefix(30)),
                            prompt: chunk,
                            voiceover: chunk,
                            seconds: 45
                        )
                    }
                }
                segments = parsed
                if script.isEmpty {
                    script = parsed.map { $0.voiceover.isEmpty ? $0.summary : $0.voiceover }.joined(separator: "\n")
                }
                busy = false
                busyLabel = ""
                statusText = "已生成 \(segments.count) 段卖点分镜"
                toast(statusText)
            } catch {
                busy = false
                busyLabel = ""
                statusText = "生成失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)"
                toast(statusText)
            }
        }
    }

    private func generateVideo() {
        guard store.isLoggedIn else {
            toast("请先登录爱剧账号")
            onShowLogin()
            return
        }
        guard !busy && !uploading else { return }
        guard !segments.isEmpty else {
            toast("请先生成带货脚本与卖点分镜")
            return
        }
        guard let model = selectedModel else {
            toast("未获取到可用视频模型")
            return
        }
        let jobId = rfNewId("q")
        let imageUrls = images.map { $0.url }
        finalVideoUrl = ""
        progress = 0
        busy = true
        busyLabel = "正在生成第 1/\(segments.count) 段…"
        statusText = busyLabel
        genTask?.cancel()
        genTask = Task { @MainActor in
            do {
                var urls: [String] = []
                for index in segments.indices {
                    if Task.isCancelled { return }
                    let seg = segments[index]
                    busyLabel = "正在生成第 \(index + 1)/\(segments.count) 段…"
                    statusText = busyLabel
                    let sec = max(model.minSec, min(model.maxSec, seg.seconds))
                    let narration = seg.voiceover.trimmingCharacters(in: .whitespacesAndNewlines)
                    let rawPrompt = seg.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? (seg.summary.isEmpty ? "竖屏9:16电商带货短视频" : seg.summary) : seg.prompt
                    let prompt = narration.isEmpty ? rawPrompt : "<d>[Chinese] \(narration)</d>\n\n\(rawPrompt)"
                    let segPayload: [String: Any] = [
                        "summary": seg.summary,
                        "beats": [["prompt": rawPrompt, "line": narration] as [String: Any]]
                    ]
                    let payload: [String: Any] = [
                        "prompts": [prompt],
                        "images": imageUrls.isEmpty ? [""] : imageUrls,
                        "person_image": "",
                        "seconds": sec,
                        "audio_b64": "",
                        "voice": "",
                        "narration": String(narration.prefix(4000)),
                        "model": model.name,
                        "billing_seconds": sec,
                        "project_id": jobId,
                        "segment_index": index,
                        "segments": [segPayload],
                        "client_task_id": "local_\(rfMs())_\(String(UUID().uuidString.prefix(6)).lowercased())"
                    ]
                    let tid = try await api.submitVideo(payload: payload)
                    var done = false
                    var fails = 0
                    for _ in 0..<120 {
                        if Task.isCancelled {
                            await api.cancelVideo(taskId: tid)
                            return
                        }
                        try? await Task.sleep(nanoseconds: 2_500_000_000)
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
                            if index < segments.count {
                                segments[index].videoUrl = r.url
                            }
                            done = true
                            break
                        }
                        if rfIsFailStatus(r.status) {
                            throw VoiceApiError(r.error.isEmpty ? "第 \(index + 1) 段生成失败" : r.error)
                        }
                        statusText = "第 \(index + 1)/\(segments.count) 段：\(r.error.isEmpty ? "AI 正在生成视频…" : r.error)"
                    }
                    if !done { throw VoiceApiError("第 \(index + 1) 段生成超时") }
                    progress = Int(Double(index + 1) / Double(max(1, segments.count)) * 95)
                }
                busyLabel = "分段完成，正在合成成片…"
                statusText = busyLabel
                let merged: String
                if urls.count == 1 {
                    merged = urls[0]
                } else {
                    merged = try await api.mergeVideos(files: urls.map { rfBasename($0) }, projectId: jobId)
                }
                let full = rfResolve(merged)
                finalVideoUrl = full
                progress = 100
                busy = false
                let now = rfMs()
                let name = scriptTitle.isEmpty ? "商家带货视频 · \(rfStamp())" : scriptTitle
                let segArr: [[String: Any]] = segments.map { s in
                    [
                        "summary": s.summary,
                        "prompt": s.prompt,
                        "voiceover": s.voiceover,
                        "seconds": s.seconds,
                        "video_url": s.videoUrl
                    ]
                }
                let job: [String: Any] = [
                    "id": jobId,
                    "kind": "merchant",
                    "created": now,
                    "updated": now,
                    "status": "done",
                    "name": name,
                    "display_name": name,
                    "script": script,
                    "video_url": merged,
                    "url": full,
                    "total_seconds": segments.reduce(0) { $0 + $1.seconds },
                    "segments": segArr,
                    "prod": ["video": ["url": merged, "remote": full]],
                    "merchant": ["product": product, "name": product, "script": script]
                ]
                let saved = await rfSaveQuickJob(api, kind: "merchant", job: job)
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

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    RealPageHeader(title: "商家带货视频", subtitle: "按产品与真实卖点生成带货脚本、分镜并逐段生成视频", onBack: onBack)
                    StudioFlowHeaderView(
                        steps: ["商品与卖点", "卖点分镜", "生成成片"],
                        activeStep: !finalVideoUrl.isEmpty ? 2 : (segments.isEmpty ? 0 : (busy ? 2 : 1)),
                        statusText: busy ? "生成中 \(progress)%" : (!finalVideoUrl.isEmpty ? "已成片" : (segments.isEmpty ? "待生成脚本" : "分镜已就绪")),
                        onNewProject: onNewProject,
                        onStatusClick: selectedModel == nil ? { aiGenerateScript() } : { generateVideo() },
                        onStepClick: { _ in }
                    )
                    if !store.isLoggedIn {
                        FeatureGuestBannerView(onShowLogin: onShowLogin)
                    }

                    RealCard("商品与卖点", subtitle: "上传商品图并填写卖点，AI 会按网页端 ClipForge 规则生成脚本与分镜") {
                        Button {
                            if !busy && !uploading { showPicker = true }
                        } label: {
                            Text(uploading ? "正在上传商品图…" : (images.isEmpty ? "上传商品图（最多 9 张）" : "继续添加商品图 \(images.count)/9"))
                                .font(.system(size: 13, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(AijuTheme.bg.opacity(0.55))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(AijuTheme.line.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(busy || uploading)
                        RealUploadStrip(items: images) { item in
                            if !busy { images.removeAll(where: { $0.id == item.id }) }
                        }
                        AijuTextField(title: "商品名称", text: $product).disabled(busy)
                        AijuTextEditor(text: $sellingInput, placeholder: "商品卖点、价格、优惠、适用人群…", minHeight: 78).disabled(busy)
                        AijuTextField(title: "目标人群（选填）", text: $audience).disabled(busy)
                        Text("发布平台")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                        PickerBoxView(selectedValue: platform, options: platforms.map { PickerOption(value: $0, label: $0) }, onSelect: { platform = $0 })
                            .disabled(busy)
                        if !points.isEmpty {
                            Text("已提炼卖点：\(points.joined(separator: "；"))")
                                .font(.system(size: 11))
                                .foregroundColor(AijuTheme.textSecondary)
                        }
                        if !hookText.isEmpty {
                            Text("3 秒钩子：\(hookText)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(AijuTheme.primary)
                        }
                        Button(busy && busyLabel.contains("生成带货脚本") ? "AI 正在生成…" : "AI 识别商品并生成脚本") {
                            aiGenerateScript()
                        }
                        .buttonStyle(AijuPrimaryButtonStyle())
                        .disabled(!store.isLoggedIn || busy || uploading)
                        .opacity(store.isLoggedIn && !busy && !uploading ? 1 : 0.45)
                    }

                    if !segments.isEmpty {
                        RealCard("卖点分镜", subtitle: "共 \(segments.count) 段 · 可直接修改每段提示词与口播") {
                            AijuTextField(title: "脚本标题", text: $scriptTitle).disabled(busy)
                            AijuTextEditor(text: $script, placeholder: "带货脚本", minHeight: 100).disabled(busy)
                            ForEach(segments.indices, id: \.self) { idx in
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text("第 \(idx + 1) 段").font(.system(size: 12, weight: .bold))
                                        Text("\(segments[idx].seconds) 秒").font(.system(size: 10)).foregroundColor(AijuTheme.textSecondary)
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
                                    .frame(minHeight: 62)
                                    .padding(4)
                                    .background(AijuTheme.bg.opacity(0.5))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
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
                        Button(busy ? (busyLabel.isEmpty ? "正在生成…" : busyLabel) : "开始生成带货视频") {
                            generateVideo()
                        }
                        .buttonStyle(AijuPrimaryButtonStyle())
                        .disabled(!store.isLoggedIn || busy || uploading || segments.isEmpty)
                        .opacity(store.isLoggedIn && !busy && !uploading && !segments.isEmpty ? 1 : 0.45)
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
                        RealCard("成片", subtitle: "已保存到项目管理 · 商家带货视频") {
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
        .photosPicker(isPresented: $showPicker, selection: $pickerItems, matching: .images)
        .onChange(of: pickerItems) { _ in Task { await loadPicked() } }
        .task { await loadModels() }
        .onDisappear {
            genTask?.cancel()
            genTask = nil
        }
    }
}
