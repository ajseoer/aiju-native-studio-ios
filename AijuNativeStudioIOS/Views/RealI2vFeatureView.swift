import SwiftUI
import PhotosUI

struct RealI2vFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showPicker = false
    @State private var uploading = false
    @State private var images: [RealUploadItem] = []
    @State private var prompt = ""
    @State private var scene = "通用"
    @State private var models: [RealVideoModel] = []
    @State private var modelName = ""
    @State private var seconds = 15
    @State private var ratio = "9:16"
    @State private var busy = false
    @State private var statusText = ""
    @State private var progress = 0
    @State private var resultUrl = ""
    @State private var taskId = ""
    @State private var pollTask: Task<Void, Never>?
    @State private var toastText = ""

    private let ratios = ["9:16", "3:4", "1:1", "4:3", "16:9"]
    private let scenes = ["通用", "人物表演", "产品展示", "风景氛围", "剧情短剧", "宠物萌娃", "舞蹈卡点"]

    private var api: AijuVoiceApi { store.voiceApi }
    private var selectedModel: RealVideoModel? {
        models.first(where: { $0.name == modelName }) ?? models.first
    }
    private var hasImage: Bool { !images.isEmpty }

    private func toast(_ s: String) {
        showToast(s)
    }

    private func showToast(_ s: String) {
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
            let allow = Set(["aimasker-happywan-s-ww", "aimasker-happywan-hh"])
            let prefer = parsed.filter { allow.contains($0.name) }
            if !prefer.isEmpty { parsed = prefer }
            if parsed.isEmpty {
                parsed = [RealVideoModel(name: "aimasker-happywan-hh", label: "HappyWan 满血（480P）", minSec: 4, maxSec: 45)]
            }
            models = parsed
            if modelName.isEmpty || !parsed.contains(where: { $0.name == modelName }) {
                modelName = parsed.first?.name ?? ""
                if let m = parsed.first {
                    seconds = max(m.minSec, min(m.maxSec, min(seconds, 15)))
                }
            }
        } catch {
            models = [RealVideoModel(name: "aimasker-happywan-hh", label: "HappyWan 满血（480P）", minSec: 4, maxSec: 45)]
            if modelName.isEmpty { modelName = models[0].name }
            statusText = "模型列表读取失败，使用默认模型：\((error as? VoiceApiError)?.message ?? error.localizedDescription)"
        }
    }

    private func loadPicked() async {
        guard !pickerItems.isEmpty else { return }
        uploading = true
        let items = pickerItems
        pickerItems = []
        let errs = await rfUploadPickedImages(api, items: items, prefix: "i2v") { item in
            if images.count < 9 && !images.contains(where: { $0.url == item.url }) {
                images.append(item)
            }
        }
        uploading = false
        if !errs.isEmpty { toast(errs.first ?? "图片上传失败") }
    }

    private func startGenerate() {
        guard store.isLoggedIn else {
            showToast("请先登录爱剧账号后使用图生视频")
            onShowLogin()
            return
        }
        guard !busy else { return }
        guard !images.isEmpty else {
            showToast("请先上传图片")
            return
        }
        guard let model = selectedModel else {
            showToast("请先选择视频模型")
            return
        }
        let sec = max(model.minSec, min(model.maxSec, seconds))
        let finalPrompt = (prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "让画面中的主体自然动起来，动作流畅，镜头轻微推进，保持主体外观、服装和场景一致。"
            : prompt.trimmingCharacters(in: .whitespacesAndNewlines)) +
            "\n保持原图主体外观、服装、颜色和场景一致，运动自然流畅，画面稳定清晰，不要出现字幕、文字、logo 或水印。"
        let jobId = rfNewId("i2v")
        let clientTaskId = "local_\(rfMs())_\(String(UUID().uuidString.prefix(6)).lowercased())"
        let urls = images.map { $0.url }
        let jobName = "图生视频 · \(rfStamp())"
        busy = true
        progress = 0
        resultUrl = ""
        taskId = ""
        statusText = "正在提交图生视频任务…"
        pollTask?.cancel()
        pollTask = Task { @MainActor in
            do {
                let payload: [String: Any] = [
                    "prompts": [finalPrompt],
                    "images": urls,
                    "image": urls.first ?? "",
                    "seconds": sec,
                    "billing_seconds": sec,
                    "model": model.name,
                    "ratio": ratio,
                    "i2v_scene": scene,
                    "client_task_id": clientTaskId,
                    "project_id": jobId,
                    "segment_index": 0
                ]
                let tid = try await api.submitVideo(payload: payload)
                if Task.isCancelled { await api.cancelVideo(taskId: tid); return }
                taskId = tid
                statusText = "任务已提交，排队生成中…"
                var fails = 0
                for _ in 0..<120 {
                    if Task.isCancelled { return }
                    try? await Task.sleep(nanoseconds: 2_500_000_000)
                    if Task.isCancelled { return }
                    let q: [String: Any]
                    do {
                        q = try await api.queryVideo(taskId: tid)
                        fails = 0
                    } catch {
                        fails += 1
                        if fails >= 5 { throw error }
                        try? await Task.sleep(nanoseconds: 1_500_000_000)
                        continue
                    }
                    let r = rfQueryResult(q)
                    if r.progress > 0 { progress = r.progress }
                    if rfIsDoneStatus(r.status) {
                        guard !r.url.isEmpty else { throw VoiceApiError("生成完成但没有返回视频地址") }
                        let full = rfResolve(r.url)
                        resultUrl = full
                        progress = 100
                        busy = false
                        statusText = "生成完成，已保存到云端"
                        let job: [String: Any] = [
                            "id": jobId,
                            "kind": "i2v",
                            "name": jobName,
                            "display_name": jobName,
                            "created": rfMs(),
                            "updated": rfMs(),
                            "status": "done",
                            "prompt": finalPrompt,
                            "user_prompt": prompt,
                            "seconds": sec,
                            "ratio": ratio,
                            "model": model.name,
                            "model_label": model.label,
                            "image_url": urls.first ?? "",
                            "image_urls": urls,
                            "task_id": tid,
                            "video_url": full,
                            "url": full,
                            "cover": "",
                            "prod": ["video": ["url": full, "remote": full]],
                            "client_task_id": clientTaskId
                        ]
                        let saved = await rfSaveQuickJob(api, kind: "i2v", job: job)
                        statusText = saved ? "生成完成，已保存到云端" : "生成完成，云端保存失败"
                        toast(statusText)
                        return
                    }
                    if rfIsFailStatus(r.status) {
                        throw VoiceApiError(r.error.isEmpty ? "生成失败" : r.error)
                    }
                    statusText = "AI 正在生成视频… \(max(1, progress))%"
                }
                throw VoiceApiError("生成超时，请稍后重试")
            } catch {
                busy = false
                statusText = "生成失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)"
                toast(statusText)
            }
        }
    }

    private func cancelGenerate() {
        pollTask?.cancel()
        pollTask = nil
        busy = false
        if !taskId.isEmpty {
            let tid = taskId
            Task { await api.cancelVideo(taskId: tid) }
        }
        statusText = "已停止生成"
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    RealPageHeader(title: "图生视频", subtitle: "上传参考图片，选择模型与时长，真实生成视频", onBack: onBack)
                    StudioFlowHeaderView(
                        steps: ["图片节点", "文本节点", "视频节点", "成片"],
                        activeStep: resultUrl.isEmpty ? (busy ? 2 : (hasImage ? 1 : 0)) : 3,
                        statusText: busy ? "生成中 \(progress)%" : (resultUrl.isEmpty ? "待生成" : "已成片"),
                        onNewProject: onNewProject,
                        onStatusClick: { startGenerate() },
                        onStepClick: { _ in }
                    )
                    if !store.isLoggedIn {
                        FeatureGuestBannerView(onShowLogin: onShowLogin)
                    }

                    RealCard("图片节点", subtitle: "支持最多 9 张参考图，主体清晰、画面完整；会作为视频首帧 / 参考图。") {
                        Button {
                            if busy { return }
                            showPicker = true
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: "photo.on.rectangle.angled")
                                    .font(.system(size: 28))
                                    .foregroundColor(AijuTheme.textSecondary)
                                Text(uploading ? "正在上传图片…" : (hasImage ? "继续添加图片" : "从相册选择图片"))
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(AijuTheme.text)
                                Text("已添加 \(images.count)/9 张")
                                    .font(.system(size: 11))
                                    .foregroundColor(AijuTheme.textSecondary)
                            }
                            .padding(.vertical, 18)
                            .frame(maxWidth: .infinity)
                            .background(AijuTheme.bg.opacity(0.55))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(AijuTheme.line.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(busy || uploading)
                        RealUploadStrip(items: images) { item in
                            if !busy { images.removeAll(where: { $0.id == item.id }) }
                        }
                    }

                    RealCard("视频节点", subtitle: "描述主体动作、表情和镜头运动") {
                        AijuTextEditor(text: $prompt, placeholder: "例如：镜头缓慢推进，人物回头微笑，发丝随风飘动…", minHeight: 84)
                            .disabled(busy)
                        Text("选择风格")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                        PickerBoxView(selectedValue: scene, options: scenes.map { PickerOption(value: $0, label: $0) }, onSelect: { scene = $0 })
                            .disabled(busy)
                        Text("视频模型")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                        PickerBoxView(
                            selectedValue: modelName,
                            options: models.map { PickerOption(value: $0.name, label: $0.label) },
                            onSelect: { name in
                                modelName = name
                                if let m = models.first(where: { $0.name == name }) {
                                    seconds = max(m.minSec, min(m.maxSec, seconds))
                                }
                            }
                        )
                        .disabled(busy)
                        if let m = selectedModel {
                            Text("时长 \(m.minSec)–\(m.maxSec) 秒")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(AijuTheme.textSecondary)
                            PickerBoxView(
                                selectedValue: String(seconds),
                                options: Array(Set([m.minSec, min(m.maxSec, 5), min(m.maxSec, 10), min(m.maxSec, 15), min(m.maxSec, 30), m.maxSec])).sorted().filter { $0 >= m.minSec && $0 <= m.maxSec }.map { PickerOption(value: String($0), label: "\($0) 秒") },
                                onSelect: { seconds = Int($0) ?? seconds }
                            )
                            .disabled(busy)
                        }
                        Text("画面比例")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                        PickerBoxView(selectedValue: ratio, options: ratios.map { PickerOption(value: $0, label: $0) }, onSelect: { ratio = $0 })
                            .disabled(busy)

                        if busy {
                            ProgressView(value: Double(max(0, min(100, progress))), total: 100).tint(AijuTheme.primary)
                        }
                        if !statusText.isEmpty {
                            Text(statusText)
                                .font(.system(size: 12))
                                .foregroundColor(statusText.contains("失败") ? Color(hex: "B42318") : AijuTheme.textSecondary)
                        }
                        Button(busy ? "正在生成视频…" : "生成视频") {
                            startGenerate()
                        }
                        .buttonStyle(AijuPrimaryButtonStyle())
                        .disabled(!store.isLoggedIn || busy || uploading || !hasImage)
                        .opacity(store.isLoggedIn && !busy && !uploading && hasImage ? 1 : 0.45)
                        if busy {
                            Button("停止生成") { cancelGenerate() }
                                .buttonStyle(AijuOutlineButtonStyle())
                        }
                    }

                    if !resultUrl.isEmpty {
                        RealCard("成片", subtitle: "已保存到项目管理 · 图生视频") {
                            DemoVideoPlayerView(urlString: resultUrl)
                                .frame(maxWidth: .infinity)
                            HStack(spacing: 8) {
                                Button("打开 / 下载成片") {
                                    if let u = URL(string: resultUrl) { UIApplication.shared.open(u) }
                                }
                                .buttonStyle(AijuPrimaryButtonStyle())
                                Button("复制地址") {
                                    UIPasteboard.general.string = resultUrl
                                    toast("视频地址已复制")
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
        .onChange(of: pickerItems) { _ in
            Task { await loadPicked() }
        }
        .task { await loadModels() }
        .onDisappear {
            pollTask?.cancel()
            pollTask = nil
        }
    }
}
