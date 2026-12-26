import SwiftUI
import Combine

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
    @Published var jobId: String = ""
    @Published var linkedProjectId: String = ""
    @Published var clipUrls: [String] = []
    @Published var refs: [[String: Any]] = []
    @Published var reviseNote: String = ""
    @Published var lastCloudUpdated: String = ""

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
        if !api.hasToken {
            toast("请先登录后使用剧情视频")
            return
        }
        let cleanIdea = idea.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanIdea.isEmpty else {
            toast("先写一句想法")
            return
        }
        busy = true
        status = "AI 正在写梗概…"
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
                self.clipUrls = []
                self.finalUrl = ""
                self.busy = false
                self.status = "梗概已生成"
                self.step = 2
                self.jobId = "long_\(rfMs())"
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
        if !api.hasToken {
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
                    "notes": self.reviseNote,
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
                self.clipUrls = []
                self.finalUrl = ""
                self.totalSeconds = list.reduce(0) { $0 + $1.seconds }
                self.busy = false
                self.status = "已生成 \(list.count) 段分镜脚本"
                self.step = 2
                self.reviseNote = ""
                await self.loadModels()
                await self.saveJobToCloud()
            } catch {
                self.busy = false
                let msg = (error as? VoiceApiError)?.message ?? error.localizedDescription
                let parts = self.splitLocal(story, n: self.expectedSegments())
                if !parts.isEmpty {
                    self.segments = parts.enumerated().map { i, part in
                        LongVideoSegmentDraft(summary: "第 \(i + 1) 段", prompt: part, seconds: 45)
                    }
                    self.clipUrls = []
                    self.finalUrl = ""
                    self.totalSeconds = self.segments.reduce(0) { $0 + $1.seconds }
                    self.step = 2
                    self.status = "AI 生成失败，已按原文拆分：\(msg)"
                    self.toast(self.status)
                    await self.saveJobToCloud()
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

    func splitVerbatim() {
        if busy { return }
        let story = pitch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? idea.trimmingCharacters(in: .whitespacesAndNewlines) : pitch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !story.isEmpty else { toast("先写梗概或想法"); return }
        let parts = splitLocal(story, n: expectedSegments())
        guard !parts.isEmpty else { toast("内容太少，无法拆分"); return }
        segments = parts.enumerated().map { i, part in
            let first = part.components(separatedBy: .newlines).first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return LongVideoSegmentDraft(summary: first.isEmpty ? "第 \(i + 1) 段" : String(first.prefix(40)), prompt: part, seconds: 45)
        }
        totalSeconds = segments.reduce(0) { $0 + $1.seconds }
        clipUrls = []
        finalUrl = ""
        status = "已按原文拆分 \(segments.count) 段（不改写）"
        step = 2
        Task { await saveJobToCloud() }
    }

    func generateAll() {
        if busy { return }
        if !api.hasToken {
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
        clipUrls = []
        status = "正在提交视频生成任务…"
        if jobId.isEmpty { jobId = "long_\(rfMs())" }
        let projectId = jobId
        let drafts = segments
        let refUrls: [String] = refs.compactMap { r in
            let u = rfStr(r, "url", "path", "image_url").trimmingCharacters(in: .whitespacesAndNewlines)
            return u.isEmpty ? nil : rfResolve(u)
        }
        workTask?.cancel()
        workTask = Task { [weak self] in
            guard let self = self else { return }
            await self.runGenerateAll(projectId: projectId, drafts: drafts, refUrls: refUrls, model: model)
        }
    }

    private func runGenerateAll(projectId: String, drafts: [LongVideoSegmentDraft], refUrls: [String], model: RealVideoModel) async {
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
                        "images": refUrls,
                        "refs": self.refs,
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
                    self.clipUrls.append(finishedUrl)
                    finalSegments[index].seconds = sec
                    self.progress = max(self.progress, min(99, (index + 1) * 95 / max(1, drafts.count)))
                    await self.saveJobToCloud()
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
                self.segments = finalSegments
                self.modelName = model.name
                self.finalUrl = full
                self.progress = 100
                self.busy = false
                self.status = "成片已生成"
                self.step = 4
                await self.saveJobToCloud()
                self.toast("成片已生成，已保存到项目管理")
            } catch {
                self.busy = false
                let msg = (error as? VoiceApiError)?.message ?? error.localizedDescription
                self.status = "生成失败：\(msg)"
                self.toast(self.status)
            }
    }

    private func fetchCloudLongJobs() async throws -> [[String: Any]] {
        let r = try await api.userDataGetKeys(["aiju_quick_jobs"])
        let data = (r["data"] as? [String: Any]) ?? r
        var quick: [String: Any] = [:]
        if let s = data["aiju_quick_jobs"] as? String, let d = s.data(using: .utf8),
           let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            quick = o
        } else if let o = data["aiju_quick_jobs"] as? [String: Any] {
            quick = o
        }
        return (quick["long"] as? [[String: Any]]) ?? []
    }

    private func localJobs() -> [[String: Any]] {
        guard let d = UserDefaults.standard.data(forKey: "aiju_long_local_jobs"),
              let arr = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] else { return [] }
        return arr
    }

    private func saveLocalJob(_ job: [String: Any]) {
        var arr = localJobs()
        let id = rfStr(job, "id")
        if !id.isEmpty { arr.removeAll { rfStr($0, "id") == id } }
        arr.insert(job, at: 0)
        if let d = try? JSONSerialization.data(withJSONObject: Array(arr.prefix(30))) {
            UserDefaults.standard.set(d, forKey: "aiju_long_local_jobs")
        }
    }

    private func currentJobDict(status: String? = nil) -> [String: Any] {
        let now = rfMs()
        let title = self.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "剧情视频" : self.title
        let segArr: [[String: Any]] = segments.enumerated().map { i, s in
            [
                "no": i + 1, "summary": s.summary, "prompt": s.prompt, "text": s.prompt,
                "seconds": s.seconds
            ]
        }
        let total = segments.reduce(0) { $0 + $1.seconds }
        let st: String = status ?? (finalUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? (busy ? "running" : "plan") : "done")
        var job: [String: Any] = [
            "id": jobId,
            "kind": "long",
            "name": title,
            "display_name": title,
            "title": title,
            "created": now,
            "updated": now,
            "status": st,
            "step": step,
            "locked": true,
            "linked_project_id": linkedProjectId,
            "project_id": linkedProjectId,
            "pitch": pitch,
            "idea": idea,
            "style": style,
            "total": total,
            "total_seconds": total,
            "seg": 45,
            "seconds": 45,
            "ratio": "9:16",
            "model": modelName,
            "story": ["title": title, "story": pitch],
            "plan": ["title": title, "segments": segArr, "total_seconds": total, "seg": 45],
            "segments": segArr,
            "video_url": finalUrl,
            "url": finalUrl,
            "clips": clipUrls,
            "refs": refs,
            "client_task_id": jobId
        ]
        if !finalUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            job["prod"] = ["video": ["url": finalUrl, "remote": finalUrl]]
        } else {
            job["prod"] = [:]
        }
        return job
    }

    func saveJobToCloud() async {
        if jobId.isEmpty { jobId = "long_\(rfMs())" }
        let job = currentJobDict()
        saveLocalJob(job)
        if api.hasToken {
            _ = await rfSaveQuickJob(api, kind: "long", job: job)
        }
    }

    private func parseClipUrls(_ job: [String: Any]) -> [String] {
        var out: [String] = []
        if let arr = job["clips"] as? [Any] {
            for x in arr {
                if let s = x as? String, !s.isEmpty { out.append(s) }
                else if let o = x as? [String: Any] {
                    let u = rfStr(o, "url", "path", "video_url")
                    if !u.isEmpty { out.append(u) }
                }
            }
        }
        if let prod = job["prod"] as? [String: Any], let seg = prod["clips"] as? [Any] {
            for x in seg {
                if let s = x as? String, !s.isEmpty { out.append(s) }
                else if let o = x as? [String: Any] {
                    let u = rfStr(o, "url", "path", "video_url")
                    if !u.isEmpty { out.append(u) }
                }
            }
        }
        return out
    }

    private func bindJob(_ job: [String: Any], fallbackLinkedId: String = "") {
        let jid = rfStr(job, "id").trimmingCharacters(in: .whitespacesAndNewlines)
        if !jid.isEmpty { jobId = jid }
        lastCloudUpdated = rfStr(job, "updated")
        let name = rfStr(job, "name").isEmpty ? rfStr(job, "display_name") : rfStr(job, "name")
        let ttl = name.isEmpty ? rfStr(job, "title") : name
        if !ttl.isEmpty { title = ttl }
        let lp = rfStr(job, "linked_project_id").isEmpty ? rfStr(job, "project_id") : rfStr(job, "linked_project_id")
        linkedProjectId = lp.isEmpty ? fallbackLinkedId : lp
        let storyObj = job["story"] as? [String: Any] ?? [:]
        var p = rfStr(job, "pitch")
        if p.isEmpty { p = rfStr(storyObj, "story") }
        let planObj = job["plan"] as? [String: Any] ?? [:]
        let rawSegs = (planObj["segments"] as? [[String: Any]]) ?? (job["segments"] as? [[String: Any]]) ?? []
        var parsed: [(Int, LongVideoSegmentDraft)] = []
        for (i, o) in rawSegs.enumerated() {
            let prompt = rfStr(o, "prompt").isEmpty ? (rfStr(o, "text").isEmpty ? rfStr(o, "content") : rfStr(o, "text")) : rfStr(o, "prompt")
            let clean = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.isEmpty { continue }
            let summary = rfStr(o, "summary").trimmingCharacters(in: .whitespacesAndNewlines)
            let secRaw = rfInt(o, "seconds")
            let sec = max(2, min(45, secRaw > 0 ? secRaw : 45))
            let noRaw = rfInt(o, "no")
            let no = noRaw > 0 ? noRaw : (i + 1)
            parsed.append((no, LongVideoSegmentDraft(summary: summary.isEmpty ? "第 \(no) 段" : summary, prompt: clean, seconds: sec)))
        }
        parsed.sort { $0.0 < $1.0 }
        segments = parsed.map { $0.1 }
        if p.isEmpty { p = segments.map { $0.prompt }.joined(separator: "\n\n") }
        pitch = p
        idea = rfStr(job, "idea")
        if !rfStr(job, "style").isEmpty { style = rfStr(job, "style") }
        refs = (job["refs"] as? [[String: Any]]) ?? []
        clipUrls = parseClipUrls(job)
        var full = rfStr(job, "video_url")
        if full.isEmpty { full = rfStr(job, "url") }
        if full.isEmpty, let prod = job["prod"] as? [String: Any], let v = prod["video"] as? [String: Any] {
            full = rfStr(v, "url").isEmpty ? rfStr(v, "remote") : rfStr(v, "url")
        }
        if !full.isEmpty { full = rfResolve(full) }
        finalUrl = full
        let total = segments.reduce(0) { $0 + $1.seconds }
        let tsRaw = rfInt(job, "total_seconds")
        totalSeconds = total > 0 ? total : max(30, tsRaw > 0 ? tsRaw : 60)
        if !rfStr(job, "model").isEmpty { modelName = rfStr(job, "model") }
        if !finalUrl.isEmpty { step = 4 }
        else if !segments.isEmpty { step = 3 }
        else if !pitch.isEmpty { step = 2 }
        else { step = 1 }
        progress = finalUrl.isEmpty ? 0 : 100
        busy = false
    }

    func importFromStudio(_ project: StudioProject) -> Bool {
        stop()
        let titleText = project.name.trimmingCharacters(in: .whitespacesAndNewlines)
        title = titleText.isEmpty ? "AI短剧" : titleText
        linkedProjectId = project.id
        var list: [LongVideoSegmentDraft] = []
        for shot in project.shots {
            let visual = shot.visualDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            let scene = shot.sceneDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            let content = visual.isEmpty ? scene : visual
            if content.isEmpty { continue }
            let summary = scene.isEmpty ? "第 \(list.count + 1) 段" : String(scene.prefix(60))
            list.append(LongVideoSegmentDraft(summary: summary, prompt: content, seconds: 45))
        }
        if list.isEmpty {
            for seg in project.segments.sorted(by: { $0.startSec < $1.startSec }) {
                let content = seg.content.trimmingCharacters(in: .whitespacesAndNewlines)
                if content.isEmpty { continue }
                let first = content.components(separatedBy: .newlines).first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let summary = first.isEmpty ? "第 \(list.count + 1) 段" : String(first.prefix(40))
                list.append(LongVideoSegmentDraft(summary: summary, prompt: content, seconds: 45))
            }
        }
        if list.isEmpty { return false }
        segments = list
        pitch = list.map { $0.prompt }.joined(separator: "\n\n")
        idea = ""
        style = project.style
                totalSeconds = list.reduce(0) { $0 + $1.seconds }
        finalUrl = ""
        clipUrls = []
        progress = 0
        step = 3
        jobId = "long_\(rfMs())"
        refs = project.characters.compactMap { c in
            let u = c.imageUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? c.imagePath.trimmingCharacters(in: .whitespacesAndNewlines) : c.imageUrl.trimmingCharacters(in: .whitespacesAndNewlines)
            if u.isEmpty { return nil }
            let lookParts = [c.persona, c.appearance, c.imageLook]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && $0 != "剧本角色" && $0 != "角色" }
            var seen = Set<String>()
            let look = lookParts.filter { seen.insert($0).inserted }.joined(separator: "；")
            return [
                "name": c.imageName.isEmpty ? ((c.name.isEmpty ? "角色" : c.name) + ".png") : c.imageName,
                "url": u,
                "path": u,
                "caption": c.name.trimmingCharacters(in: .whitespacesAndNewlines),
                "look": String(look.prefix(300))
            ]
        }
        UserDefaults.standard.set(jobId, forKey: "aiju_long_link_\(project.id)")
        return true
    }

    func reuseOrBindExisting(project: StudioProject) async {
        if !api.hasToken { return }
        let savedId = UserDefaults.standard.string(forKey: "aiju_long_link_\(project.id)") ?? ""
        do {
            let arr = try await fetchCloudLongJobs()
            var found: [String: Any]? = nil
            if !savedId.isEmpty { found = arr.first { rfStr($0, "id") == savedId } }
            if found == nil {
                found = arr.first {
                    let lp = rfStr($0, "linked_project_id").isEmpty ? rfStr($0, "project_id") : rfStr($0, "linked_project_id")
                    return lp == project.id
                }
            }
            if found == nil { found = arr.first { rfStr($0, "name") == title || rfStr($0, "display_name") == title } }
            guard let job = found else { return }
            let oldId = rfStr(job, "id")
            let hasOldVideo = !rfStr(job, "video_url").isEmpty || !rfStr(job, "url").isEmpty || !parseClipUrls(job).isEmpty
            if !oldId.isEmpty && !hasOldVideo && !busy {
                bindJob(job, fallbackLinkedId: project.id)
                UserDefaults.standard.set(jobId, forKey: "aiju_long_link_\(project.id)")
            }
        } catch {}
    }

    func loadLatestCloudJob() async {
        if !jobId.isEmpty || busy || !segments.isEmpty { return }
        var jobs: [[String: Any]] = []
        if api.hasToken {
            if let arr = try? await fetchCloudLongJobs(), !arr.isEmpty { jobs = arr }
        }
        if jobs.isEmpty { jobs = localJobs() }
        guard let job = jobs.first else { return }
        bindJob(job)
    }

    func mergeExisting() {
        if busy { return }
        if !api.hasToken { toast("请先登录后合成成片"); return }
        guard !clipUrls.isEmpty else { toast("还没有分段视频，请先重新生成"); return }
        busy = true
        status = "正在合成成片…"
        if jobId.isEmpty { jobId = "long_\(rfMs())" }
        let pid = jobId
        let clips = clipUrls
        workTask?.cancel()
        workTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let merged = try await self.api.mergeVideos(files: clips.map { rfBasename($0) }, projectId: pid)
                guard !merged.isEmpty else { throw VoiceApiError("合并没有返回成片地址") }
                let full = rfResolve(merged)
                self.finalUrl = full
                self.progress = 100
                self.busy = false
                self.status = "成片已生成"
                self.step = 4
                await self.saveJobToCloud()
                self.toast("成片已生成，已保存到项目管理")
            } catch {
                self.busy = false
                let msg = (error as? VoiceApiError)?.message ?? error.localizedDescription
                self.status = "合并失败：\(msg)"
                self.toast(self.status)
            }
        }
    }

    func refreshFromCloudIfIdle() {
        if busy { return }
        Task { @MainActor in
            var jobs: [[String: Any]] = []
            if api.hasToken {
                if let arr = try? await self.fetchCloudLongJobs(), !arr.isEmpty { jobs = arr }
            }
            if jobs.isEmpty { jobs = self.localJobs() }
            guard let job = jobs.first else { return }
            let jid = rfStr(job, "id").trimmingCharacters(in: .whitespacesAndNewlines)
            let upd = rfStr(job, "updated")
            if jid == self.jobId && upd == self.lastCloudUpdated { return }
            let lp = rfStr(job, "linked_project_id").isEmpty ? rfStr(job, "project_id") : rfStr(job, "linked_project_id")
            if !self.linkedProjectId.isEmpty && !lp.isEmpty && lp != self.linkedProjectId { return }
            self.bindJob(job)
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
        jobId = ""
        linkedProjectId = ""
        clipUrls = []
        refs = []
        reviseNote = ""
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
        if !vm.pitch.isEmpty { return "梗概待确认" }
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
                            if idx == 0 {
                                if openStudioOverview() { return }
                                vm.step = 1
                            }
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
        .task {
            if let project = store.consumePendingLongProject() {
                if vm.importFromStudio(project) {
                    vm.toastText = "已导入视频，正在打开发视频生成…"
                    await vm.reuseOrBindExisting(project: project)
                    await vm.saveJobToCloud()
                } else {
                    store.showToast("先生成短剧方案")
                }
            } else {
                await vm.loadLatestCloudJob()
            }
            await vm.loadModels()
        }
        .onReceive(NotificationCenter.default.publisher(for: .aijuRealtimeUserData)) { note in
            let keys = (note.object as? [String]) ?? []
            if keys.contains("aiju_quick_jobs") { vm.refreshFromCloudIfIdle() }
        }
        .onDisappear { vm.stop() }
    }

    private func openStudioOverview() -> Bool {
        let linked = vm.linkedProjectId
        var target: StudioProject? = nil
        if !linked.isEmpty { target = store.projects.first(where: { $0.id == linked }) }
        if target == nil {
            let t = vm.title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty {
                target = store.projects.first(where: {
                    let n = $0.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    return n == t || n.components(separatedBy: " ").first == t
                })
            }
        }
        if let p = target {
            store.selectProject(p.id)
            store.showToast("已回到首页的剧本概览")
            if let h = onOpenHome { h() } else { onBack() }
            return true
        }
        return false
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
        let totalSec = vm.segments.reduce(0) { $0 + $1.seconds }
        let remain = max(0, vm.segments.count - min(vm.clipUrls.count, vm.segments.count))
        let genLabel: String = {
            if vm.busy { return "正在生成视频…" }
            if !vm.segments.isEmpty && remain == 0 { return "查看生成结果 →" }
            return vm.segments.isEmpty ? "一键生成全部" : "一键生成全部（\(vm.segments.count) 段）"
        }()
        return VStack(alignment: .leading, spacing: 10) {
            RealCard("2. 分镜脚本", subtitle: "按原文或剧本拆成 45 秒分段；可修改每段提示词，也可填写修改意见让 AI 重写。") {
                if vm.busy && vm.segments.isEmpty {
                    ProgressView().frame(maxWidth: .infinity)
                }
                if !vm.pitch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(String(vm.pitch.prefix(120)) + (vm.pitch.count > 120 ? "…" : ""))
                        .font(.system(size: 12))
                        .foregroundColor(AijuTheme.textSecondary)
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AijuTheme.bg.opacity(0.6))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                HStack(spacing: 8) {
                    Text("视频模型").font(.system(size: 12, weight: .semibold)).foregroundColor(AijuTheme.textSecondary)
                    if vm.models.isEmpty {
                        Text("加载中…").font(.system(size: 12)).foregroundColor(AijuTheme.textSecondary)
                    } else {
                        Picker("视频模型", selection: $vm.modelName) {
                            ForEach(vm.models) { m in
                                Text(m.label).tag(m.name)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    Spacer()
                    Button("刷新") { vm.fetchModelsAgain() }
                        .font(.system(size: 11, weight: .semibold))
                        .buttonStyle(.plain)
                }
                if vm.segments.isEmpty {
                    HStack(spacing: 8) {
                        Button(vm.busy ? "AI 正在生成分镜…" : "AI 生成分镜脚本") { vm.generatePlan() }
                            .buttonStyle(AijuPrimaryButtonStyle())
                            .disabled(vm.busy || !store.isLoggedIn)
                        Button("按原文拆 45 秒（不改写）") { vm.splitVerbatim() }
                            .buttonStyle(AijuOutlineButtonStyle())
                            .disabled(vm.busy || !store.isLoggedIn)
                    }
                } else {
                    Text("共 \(vm.segments.count) 段 · \(totalSec) 秒 · 每段上限 45 秒")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    ForEach(Array(vm.segments.enumerated()), id: \.element.id) { index, seg in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("第 \(index + 1) 段")
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundColor(AijuTheme.text)
                                Spacer()
                                Text("\(seg.seconds) 秒")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(AijuTheme.textSecondary)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(AijuTheme.bg)
                                    .clipShape(Capsule())
                            }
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
                            .frame(minHeight: 98)
                            .padding(4)
                            .background(AijuTheme.surface)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(AijuTheme.line.opacity(0.6), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .padding(10)
                        .background(AijuTheme.bg.opacity(0.5))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    TextField("修改意见（可选，例如：节奏更紧凑、加强反转）", text: $vm.reviseNote)
                        .font(.system(size: 12))
                        .padding(9)
                        .background(AijuTheme.surface)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(AijuTheme.line.opacity(0.7), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    HStack(spacing: 8) {
                        Button(vm.busy ? "正在重写…" : "按意见重写分镜") { vm.generatePlan() }
                            .buttonStyle(AijuOutlineButtonStyle())
                            .disabled(vm.busy || !store.isLoggedIn)
                        Button("重新生成分镜") { vm.generatePlan() }
                            .buttonStyle(AijuOutlineButtonStyle())
                            .disabled(vm.busy || !store.isLoggedIn)
                    }
                    Button(genLabel) {
                        if remain == 0 && !vm.finalUrl.isEmpty {
                            vm.step = 4
                        } else if remain == 0 && !vm.segments.isEmpty && vm.clipUrls.count >= vm.segments.count {
                            vm.step = 3
                        } else {
                            vm.step = 3
                            vm.generateAll()
                        }
                    }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(vm.busy || vm.segments.isEmpty || !store.isLoggedIn)
                    if vm.busy {
                        Button("停止生成") { vm.stop() }
                            .buttonStyle(AijuOutlineButtonStyle())
                    }
                    Text("按段扣积分，生成完成后自动合并成片；可直接查看生成结果或重新生成。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                }
                if !vm.status.isEmpty {
                    Text(vm.status).font(.system(size: 12)).foregroundColor(vm.status.contains("失败") ? Color(hex: "B42318") : AijuTheme.textSecondary)
                }
            }
        }
    }

    private var stepThree: some View {
        VStack(alignment: .leading, spacing: 10) {
            RealCard("3. 生成视频", subtitle: "逐段生成视频并引用人物图，完成后自动按顺序合成成片。") {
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
                Button(vm.busy ? "正在生成视频…" : "一键生成全部（\(vm.segments.count) 段）") { vm.generateAll() }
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
            if vm.finalUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                RealCard("还没有成片", subtitle: "回到生成视频，生成完成后合并成片") {
                    Button("回到生成视频") { vm.step = 3 }
                        .buttonStyle(AijuPrimaryButtonStyle())
                }
            } else {
                HStack(spacing: 8) {
                    Text("成片")
                        .font(.system(size: 19, weight: .heavy))
                        .foregroundColor(AijuTheme.text)
                    Spacer()
                    Text("已完成")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(AijuTheme.green)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(AijuTheme.green.opacity(0.12))
                        .clipShape(Capsule())
                }
                Text(vm.title.isEmpty ? "剧情视频" : vm.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(AijuTheme.textSecondary)
                DemoVideoPlayerView(urlString: vm.finalUrl)
                HStack(spacing: 8) {
                    if let u = URL(string: vm.finalUrl) {
                        ShareLink(item: u) {
                            Text("下载成片")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 42)
                                .background(AijuTheme.primary)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    Button("一键合成") { vm.mergeExisting() }
                        .buttonStyle(AijuOutlineButtonStyle())
                        .disabled(vm.busy)
                    Button("打开视频直链") {
                        if let u = URL(string: vm.finalUrl) {
                            Task { @MainActor in UIApplication.shared.open(u, options: [:], completionHandler: nil) }
                        }
                    }
                    .buttonStyle(AijuOutlineButtonStyle())
                }
                Button(vm.busy ? "正在合成…" : "重新生成") {
                    vm.step = 3
                }
                .buttonStyle(AijuOutlineButtonStyle())
                .frame(maxWidth: .infinity)
                .disabled(vm.busy)
            }
        }
    }
}
