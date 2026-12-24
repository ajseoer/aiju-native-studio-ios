import SwiftUI

struct LongVideoSegmentDraft: Identifiable, Equatable {
    let id = UUID()
    var summary: String
    var prompt: String
    var seconds: Int = 45
}

@MainActor
final class LongVideoDraftStore: ObservableObject {
    @Published var title: String = "剧情视频"
    @Published var idea: String = ""
    @Published var pitch: String = ""
    @Published var style: String = PromptLibrary.defaultStyle
    @Published var totalSeconds: Int = 60
    @Published var segments: [LongVideoSegmentDraft] = []
    @Published var models: [RealVideoModel] = []
    @Published var modelName: String = ""
    @Published var step: Int = 1
    @Published var busy: Bool = false
    @Published var status: String = ""
    @Published var progress: Int = 0
    @Published var finalUrl: String = ""
    @Published var toastText: String = ""

    private let api = AijuVoiceApi.shared
    private var workTask: Task<Void, Never>?
    private var activeTaskId: String = ""

    private func toast(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return }
        toastText = clean
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if let self = self, self.toastText == clean { self.toastText = "" }
        }
    }

    func loadModels() async {
        if !models.isEmpty { return }
        do {
            let rawModels = try await api.videoModels()
            var list = rfParseModels(rawModels)
            let prefer = list.filter {
                let t = ($0.name + " " + $0.label).lowercased()
                return t.contains("learn") || t.contains("aimasker") || t.contains("happywan")
            }
            if !prefer.isEmpty { list = prefer }
            if list.isEmpty {
                list = [RealVideoModel(name: "aimasker-happywan-hh", label: "HappyWan 满血（480P）", minSec: 4, maxSec: 45)]
            }
            models = list
            if modelName.isEmpty || !models.contains(where: { $0.name == modelName }) {
                modelName = models.first?.name ?? ""
            }
        } catch {
            models = [RealVideoModel(name: "aimasker-happywan-hh", label: "HappyWan 满血（480P）", minSec: 4, maxSec: 45)]
            if modelName.isEmpty { modelName = models[0].name }
        }
    }

    private func expectedSegments() -> Int {
        let n = Int(ceil(Double(max(30, totalSeconds)) / 45.0))
        return max(2, min(8, n))
    }

    func writePitch() {
        if busy { return }
        if !api.hasToken() {
            toast("请先登录后使用剧情视频")
            return
        }
        let cleanIdea = idea.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanIdea.isEmpty else {
            toast("先写一句想法")
            return
        }
        busy = true
        status = "AI 正在写剧本…"
        workTask?.cancel()
        workTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let payload: [String: Any] = [
                    "task": "story",
                    "kind": "long",
                    "prompt": cleanIdea,
                    "notes": "",
                    "style": self.style,
                    "total_seconds": self.totalSeconds,
                    "seconds": 45,
                    "pic_images": [String](),
                    "script_mode": true
                ]
                let res = try await self.api.promoWait(payload: payload)
                let data = (res["data"] as? [String: Any]) ?? res
                if let err = data["error"] as? String, !err.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    throw VoiceApiError(err)
                }
                let candidates = [
                    data["story"] as? String,
                    data["text"] as? String,
                    data["reply"] as? String,
                    data["content"] as? String,
                    res["story"] as? String,
                    res["text"] as? String
                ]
                let pitch = candidates.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .first(where: { !$0.isEmpty && $0 != "null" }) ?? ""
                guard !pitch.isEmpty else { throw VoiceApiError("AI 没有返回可用剧本") }
                self.pitch = pitch
                if let t = (data["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty, t != "null" {
                    self.title = t
                }
                self.segments = []
                self.finalUrl = ""
                self.busy = false
                self.status = "剧本已生成"
                self.step = 2
            } catch {
                self.busy = false
                let msg = (error as? VoiceApiError)?.message ?? error.localizedDescription
                self.status = "写剧本失败：\(msg)"
                self.toast(self.status)
            }
        }
    }

    func generatePlan() {
        if busy { return }
        if !api.hasToken() {
            toast("请先登录后生成分镜脚本")
            return
        }
        let story = pitch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? idea.trimmingCharacters(in: .whitespacesAndNewlines) : pitch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !story.isEmpty else {
            toast("先写剧本或想法")
            return
        }
        busy = true
        status = "AI 正在生成分镜脚本…"
        workTask?.cancel()
        workTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let n = self.expectedSegments()
                let payload: [String: Any] = [
                    "task": "quick_plan",
                    "kind": "long",
                    "story": ["title": self.title, "story": story],
                    "n": n,
                    "s": 45,
                    "total_seconds": max(45, n * 45),
                    "notes": "",
                    "pic_images": [String](),
                    "style": self.style,
                    "prompt_style": self.style,
                    "one_take": false
                ]
                let res = try await self.api.promoWait(payload: payload)
                let data = (res["data"] as? [String: Any]) ?? res
                var list: [LongVideoSegmentDraft] = []
                if let arr = data["segments"] as? [[String: Any]] {
                    for (i, o) in arr.enumerated() {
                        let prompt = (o["prompt"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                            .isEmpty ? (o["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : (o["prompt"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        if prompt.isEmpty { continue }
                        let summary = (o["summary"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        let sec = max(5, min(45, (o["seconds"] as? Int) ?? 45))
                        list.append(LongVideoSegmentDraft(summary: summary.isEmpty ? "第 \(i + 1) 段" : summary, prompt: prompt, seconds: sec))
                    }
                }
                if list.isEmpty {
                    let parts = self.splitLocal(story, n: n)
                    if parts.isEmpty { throw VoiceApiError("脚本内容太少，无法拆分") }
                    list = parts.enumerated().map { i, part in
                        let first = part.components(separatedBy: .newlines).first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                        return LongVideoSegmentDraft(summary: first.isEmpty ? "第 \(i + 1) 段" : String(first.prefix(28)), prompt: part, seconds: 45)
                    }
                }
                self.pitch = story
                self.segments = list
                self.totalSeconds = list.reduce(0) { $0 + $1.seconds }
                self.busy = false
                self.status = "已生成 \(list.count) 段分镜脚本"
                self.step = 3
                await self.loadModels()
            } catch {
                self.busy = false
                let msg = (error as? VoiceApiError)?.message ?? error.localizedDescription
                let parts = self.splitLocal(story, n: self.expectedSegments())
                if !parts.isEmpty {
                    self.segments = parts.enumerated().map { i, part in
                        LongVideoSegmentDraft(summary: "第 \(i + 1) 段", prompt: part, seconds: 45)
                    }
                    self.totalSeconds = self.segments.reduce(0) { $0 + $1.seconds }
                    self.step = 3
                    self.status = "AI 生成失败，已按原文拆分：\(msg)"
                    self.toast(self.status)
                } else {
                    self.status = "生成分镜失败：\(msg)"
                    self.toast(self.status)
                }
            }
        }
    }

    private func splitLocal(_ text: String, n: Int) -> [String] {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return [] }
        let paragraphs = clean.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var pieces: [String] = []
        if paragraphs.count >= n {
            let per = Int(ceil(Double(paragraphs.count) / Double(n)))
            var idx = 0
            while idx < paragraphs.count && pieces.count < n {
                let end = min(paragraphs.count, idx + per)
                pieces.append(paragraphs[idx..<end].joined(separator: "\n\n"))
                idx = end
            }
        } else {
            let chars = Array(clean)
            let chunk = max(20, Int(ceil(Double(chars.count) / Double(n))))
            var idx = 0
            while idx < chars.count && pieces.count < n {
                let end = min(chars.count, idx + chunk)
                pieces.append(String(chars[idx..<end]).trimmingCharacters(in: .whitespacesAndNewlines))
                idx = end
            }
        }
        return pieces.filter { !$0.isEmpty }
    }

    func generateAll() {
        if busy { return }
        if !api.hasToken() {
            toast("请先登录后生成视频")
            return
        }
        guard !segments.isEmpty else {
            toast("先生成分镜脚本")
            return
        }
        let model = models.first(where: { $0.name == modelName }) ?? models.first
        guard let model = model else {
            toast("未获取到可用视频模型")
            return
        }
        busy = true
        progress = 0
        finalUrl = ""
        status = "正在提交视频生成任务…"
        let projectId = "long_\(rfMs())"
        let drafts = segments
        workTask?.cancel()
        workTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                var urls: [String] = []
                var finalSegments: [LongVideoSegmentDraft] = drafts
                for (index, seg) in drafts.enumerated() {
                    if Task.isCancelled { return }
                    let sec = max(model.minSec, min(model.maxSec, seg.seconds))
                    let raw = seg.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
                    let prompt = raw.isEmpty ? (seg.summary.isEmpty ? "剧情视频第 \(index + 1) 段" : seg.summary) : raw
                    let payload: [String: Any] = [
                        "prompts": [prompt],
                        "images": [String](),
                        "seconds": sec,
                        "billing_seconds": sec,
                        "model": model.name,
                        "ratio": "9:16",
                        "project_id": projectId,
                        "segment_index": index,
                        "client_task_id": "long_\(rfMs())_\(index)"
                    ]
                    self.status = "正在生成第 \(index + 1)/\(drafts.count) 段…"
                    let tid = try await self.api.submitVideo(payload: payload)
                    self.activeTaskId = tid
                    var finishedUrl = ""
                    var fails = 0
                    for _ in 0..<120 {
                        if Task.isCancelled { await self.api.cancelVideo(taskId: tid); return }
                        try? await Task.sleep(nanoseconds: 2_500_000_000)
                        let q: [String: Any]
                        do {
                            q = try await self.api.queryVideo(taskId: tid)
                            fails = 0
                        } catch {
                            fails += 1
                            if fails >= 5 { throw error }
                            continue
                        }
                        let r = rfQueryResult(q)
                        if r.progress > 0 {
                            let doneCount = index
                            self.progress = min(99, Int((Double(doneCount) + Double(r.progress) / 100.0) / Double(max(1, drafts.count)) * 100.0))
                        }
                        if rfIsDoneStatus(r.status) {
                            guard !r.url.isEmpty else { throw VoiceApiError("第 \(index + 1) 段生成完成但没有返回视频地址") }
                            finishedUrl = rfResolve(r.url)
                            break
                        }
                        if rfIsFailStatus(r.status) {
                            throw VoiceApiError(r.error.isEmpty ? "第 \(index + 1) 段生成失败" : r.error)
                        }
                        self.status = "正在生成第 \(index + 1)/\(drafts.count) 段… \(max(1, r.progress))%"
                    }
                    if finishedUrl.isEmpty { throw VoiceApiError("第 \(index + 1) 段生成超时") }
                    urls.append(finishedUrl)
                    finalSegments[index].seconds = sec
                    self.progress = max(self.progress, min(99, (index + 1) * 95 / max(1, drafts.count)))
                }
                let merged: String
                if urls.count <= 1 {
                    merged = urls.first ?? ""
                } else {
                    self.status = "正在合成成片…"
                    merged = try await self.api.mergeVideos(files: urls.map { rfBasename($0) }, projectId: projectId)
                }
                guard !merged.isEmpty else { throw VoiceApiError("合并没有返回成片地址") }
                let full = rfResolve(merged)
                self.finalUrl = full
                self.progress = 100
                self.busy = false
                self.status = "成片已生成"
                self.step = 4
                let now = rfMs()
                let segArr: [[String: Any]] = finalSegments.map { s in
                    ["summary": s.summary, "prompt": s.prompt, "seconds": s.seconds]
                }
                let job: [String: Any] = [
                    "id": projectId,
                    "kind": "long",
                    "name": self.title.isEmpty ? "剧情视频" : self.title,
                    "display_name": self.title.isEmpty ? "剧情视频" : self.title,
                    "created": now,
                    "updated": now,
                    "status": "done",
                    "story": ["title": self.title, "story": self.pitch],
                    "plan": ["title": self.title, "segments": segArr],
                    "segments": segArr,
                    "seconds": finalSegments.reduce(0) { $0 + $1.seconds },
                    "ratio": "9:16",
                    "model": model.name,
                    "video_url": full,
                    "url": full,
                    "prod": ["video": ["url": full, "remote": full]],
                    "client_task_id": projectId
                ]
                _ = await rfSaveQuickJob(self.api, kind: "long", job: job)
                self.toast("成片已生成，已保存到项目管理")
            } catch {
                self.busy = false
                let msg = (error as? VoiceApiError)?.message ?? error.localizedDescription
                self.status = "生成失败：\(msg)"
                self.toast(self.status)
            }
        }
    }

    func stop() {
        workTask?.cancel()
        workTask = nil
        let tid = activeTaskId
        activeTaskId = ""
        if !tid.isEmpty { Task { await api.cancelVideo(taskId: tid) } }
        busy = false
        if !finalUrl.isEmpty { return }
        status = "已停止生成"
    }

    func newProject() {
        stop()
        title = "剧情视频"
        idea = ""
        pitch = ""
        segments = []
        finalUrl = ""
        progress = 0
        totalSeconds = 60
        step = 1
        status = ""
    }

    func fetchModelsAgain() {
        models = []
        Task { await loadModels() }
    }
}

struct LongVideoFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void
    let onOpenHome: (() -> Void)?

    @StateObject private var vm = LongVideoDraftStore()

    private var stepLabels: [String] { ["写梗概", "分镜脚本", "生成视频", "成片"] }
    private var activeStep: Int { max(0, min(3, vm.step - 1)) }
    private var statusText: String {
        if !vm.finalUrl.isEmpty { return "已完成" }
        if vm.busy { return "生成中 \(vm.progress)%" }
        if !vm.segments.isEmpty { return "待生成" }
        if !vm.pitch.isEmpty { return "剧本待确认" }
        return "准备素材"
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Button("‹ 返回") { onBack() }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(AijuTheme.primary)
                            .buttonStyle(.plain)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(vm.title.isEmpty ? "剧情视频" : vm.title)
                                .font(.system(size: 19, weight: .heavy))
                                .foregroundColor(AijuTheme.text)
                            Text("剧本 → 分镜脚本 → 生成视频 → 成片")
                                .font(.system(size: 11))
                                .foregroundColor(AijuTheme.textSecondary)
                        }
                        Spacer()
                    }
                    StudioFlowHeaderView(
                        steps: stepLabels,
                        activeStep: activeStep,
                        statusText: statusText,
                        onNewProject: {
                            vm.newProject()
                            onNewProject()
                        },
                        onStatusClick: {
                            if vm.step == 1 { vm.writePitch() }
                            else if vm.step == 2 { vm.generatePlan() }
                            else if vm.step == 3 { vm.generateAll() }
                        },
                        onStepClick: { idx in
                            if idx == 0 { vm.step = 1 }
                            else if idx == 1 && !vm.pitch.isEmpty { vm.step = 2 }
                            else if idx == 2 && !vm.segments.isEmpty { vm.step = 3 }
                            else if idx == 3 && !vm.finalUrl.isEmpty { vm.step = 4 }
                        }
                    )
                    if !store.isLoggedIn {
                        FeatureGuestBannerView(onShowLogin: onShowLogin)
                    }
                    if vm.step == 1 { stepOne }
                    else if vm.step == 2 { stepTwo }
                    else if vm.step == 3 { stepThree }
                    else { stepFour }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 30)
            }
            .background(AijuTheme.bg)
            RealToastOverlay(text: vm.toastText)
        }
        .task { await vm.loadModels() }
        .onDisappear { vm.stop() }
    }

    private var stepOne: some View {
        VStack(alignment: .leading, spacing: 10) {
            RealCard("1. 写梗概", subtitle: "输入一句想法或完整剧情，AI 生成带起承转合的 45 秒分段剧本。") {
                TextEditor(text: $vm.idea)
                    .font(.system(size: 13))
                    .frame(minHeight: 120)
                    .padding(6)
                    .background(AijuTheme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(AijuTheme.line.opacity(0.7), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                HStack(spacing: 8) {
                    Text("目标时长").font(.system(size: 12, weight: .semibold)).foregroundColor(AijuTheme.textSecondary)
                    Picker("目标时长", selection: $vm.totalSeconds) {
                        Text("30 秒").tag(30)
                        Text("60 秒").tag(60)
                        Text("90 秒").tag(90)
                        Text("120 秒").tag(120)
                        Text("180 秒").tag(180)
                        Text("5 分钟").tag(300)
                    }
                    .pickerStyle(.menu)
                    Spacer()
                }
                Button(vm.busy ? "AI 正在写剧本…" : "AI 写剧本") { vm.writePitch() }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(vm.busy || !store.isLoggedIn)
                if !vm.pitch.isEmpty {
                    Text("剧本已生成").font(.system(size: 12, weight: .semibold)).foregroundColor(AijuTheme.green)
                    TextEditor(text: $vm.pitch)
                        .font(.system(size: 12.5))
                        .frame(minHeight: 180)
                        .padding(6)
                        .background(AijuTheme.surface)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(AijuTheme.line.opacity(0.7), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    Button("下一步：生成分镜脚本") { vm.step = 2 }
                        .buttonStyle(AijuPrimaryButtonStyle())
                }
                if !vm.status.isEmpty {
                    Text(vm.status).font(.system(size: 12)).foregroundColor(vm.status.contains("失败") ? Color(hex: "B42318") : AijuTheme.textSecondary)
                }
            }
        }
    }

    private var stepTwo: some View {
        VStack(alignment: .leading, spacing: 10) {
            RealCard("2. 分镜脚本", subtitle: "按剧情拆成多段，每段 45 秒；可直接修改每段提示词。") {
                if vm.busy {
                    ProgressView().frame(maxWidth: .infinity)
                }
                if vm.segments.isEmpty {
                    Button(vm.busy ? "AI 正在生成分镜…" : "AI 生成分镜脚本") { vm.generatePlan() }
                        .buttonStyle(AijuPrimaryButtonStyle())
                        .disabled(vm.busy || !store.isLoggedIn)
                } else {
                    Text("共 \(vm.segments.count) 段 · \(vm.segments.reduce(0) { $0 + $1.seconds }) 秒")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    ForEach(Array(vm.segments.enumerated()), id: \.element.id) { index, seg in
                        VStack(alignment: .leading, spacing: 5) {
                            Text("第 \(index + 1) 段 · \(seg.seconds) 秒")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(AijuTheme.text)
                            TextField("摘要", text: Binding(
                                get: { vm.segments.indices.contains(index) ? vm.segments[index].summary : seg.summary },
                                set: { if vm.segments.indices.contains(index) { vm.segments[index].summary = $0 } }
                            ))
                            .font(.system(size: 12))
                            .padding(8)
                            .background(AijuTheme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            TextEditor(text: Binding(
                                get: { vm.segments.indices.contains(index) ? vm.segments[index].prompt : seg.prompt },
                                set: { if vm.segments.indices.contains(index) { vm.segments[index].prompt = $0 } }
                            ))
                            .font(.system(size: 12))
                            .frame(minHeight: 90)
                            .padding(4)
                            .background(AijuTheme.surface)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(AijuTheme.line.opacity(0.6), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .padding(10)
                        .background(AijuTheme.bg.opacity(0.5))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    HStack(spacing: 8) {
                        Button("重新生成分镜") { vm.generatePlan() }
                            .buttonStyle(AijuOutlineButtonStyle())
                            .disabled(vm.busy)
                        Button("下一步：生成视频") {
                            vm.step = 3
                            Task { await vm.loadModels() }
                        }
                        .buttonStyle(AijuPrimaryButtonStyle())
                    }
                }
                if !vm.status.isEmpty {
                    Text(vm.status).font(.system(size: 12)).foregroundColor(vm.status.contains("失败") ? Color(hex: "B42318") : AijuTheme.textSecondary)
                }
            }
        }
    }

    private var stepThree: some View {
        VStack(alignment: .leading, spacing: 10) {
            RealCard("3. 生成视频", subtitle: "逐段生成视频，完成后自动按顺序合成成片。") {
                if vm.models.isEmpty {
                    ProgressView().frame(maxWidth: .infinity)
                } else {
                    HStack(spacing: 8) {
                        Text("视频模型").font(.system(size: 12, weight: .semibold)).foregroundColor(AijuTheme.textSecondary)
                        Picker("视频模型", selection: $vm.modelName) {
                            ForEach(vm.models) { m in
                                Text(m.label).tag(m.name)
                            }
                        }
                        .pickerStyle(.menu)
                        Spacer()
                        Button("刷新") { vm.fetchModelsAgain() }
                            .font(.system(size: 11, weight: .semibold))
                            .buttonStyle(.plain)
                    }
                }
                if vm.busy || vm.progress > 0 {
                    ProgressView(value: Double(max(0, min(100, vm.progress))), total: 100)
                        .tint(AijuTheme.primary)
                    Text("进度 \(vm.progress)%").font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                }
                if !vm.status.isEmpty {
                    Text(vm.status).font(.system(size: 12)).foregroundColor(vm.status.contains("失败") ? Color(hex: "B42318") : AijuTheme.textSecondary)
                }
                Button(vm.busy ? "正在生成视频…" : "生成全部视频") { vm.generateAll() }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(vm.busy || vm.segments.isEmpty || !store.isLoggedIn)
                if vm.busy {
                    Button("停止生成") { vm.stop() }
                        .buttonStyle(AijuOutlineButtonStyle())
                }
            }
        }
    }

    private var stepFour: some View {
        VStack(alignment: .leading, spacing: 10) {
            RealCard("4. 成片", subtitle: "已保存到项目管理 · 剧情视频") {
                DemoVideoPlayerView(urlString: vm.finalUrl)
                HStack(spacing: 8) {
                    Button("打开 / 下载成片") {
                        if let u = URL(string: vm.finalUrl) {
                            Task { @MainActor in UIApplication.shared.open(u, options: [:], completionHandler: nil) }
                        }
                    }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    Button("复制地址") {
                        UIPasteboard.general.string = vm.finalUrl
                        vm.toastText = "成片地址已复制"
                    }
                    .buttonStyle(AijuOutlineButtonStyle())
                }
            }
            if let onOpenHome = onOpenHome {
                Button("返回创作台") { onOpenHome() }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(AijuTheme.primary)
            }
        }
    }
}
