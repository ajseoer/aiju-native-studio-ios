import Foundation
import SwiftUI

@MainActor
final class StudioStore: ObservableObject {
    @Published var projects: [StudioProject] = []
    @Published var selectedProjectID: String?
    @Published var isLoggedIn: Bool = false
    @Published var isAdmin: Bool = false
    @Published var isMember: Bool = false
    @Published var memberWallet: [String: Any] = [:]
    @Published var memberPlans: [[String: Any]] = []
    @Published var memberLedger: [[String: Any]] = []
    @Published var memberLoading: Bool = false
    @Published var updateLabel: String = ""
    @Published var agentRules: [[String: Any]] = []
    @Published var storyboardRules: [[String: Any]] = []
    @Published var styleRuleLibrary: StyleRuleLibrary = .empty
    private var rulesRefreshed = false
    private var autoGitRunning = Set<String>()
    private var autoGitPending = Set<String>()
    @Published var agentMessages: [AgentMessage] = []
    @Published var isStreaming: Bool = false
    @Published var directorChoice: DirectorChoiceState?
    @Published var directorProgress: String = ""
    @Published var autoScriptCheck: [String]? = nil
    @Published var directorTask = DirectorTaskState()
    @Published var directorTimeline: [DirectorTimelineStep] = []
    @Published var directorEpisodes: [DirectorEpisode] = []
    @Published var directorActiveTimeline: Int = -1
    @Published var directorIdeaPrompts = DirectorIdeaPromptsState()
    private var directorTaskTickerTask: Task<Void, Never>?
    private var directorTaskHideTask: Task<Void, Never>?
    private var directorTaskStartedAt: Date?
    private var activeDirectorTaskToken = 0
    private var pendingTaskSuccessTitle = ""
    private var directorRetryAction: (() -> Void)?
    private var suggestTask: Task<Void, Never>?
    private var suggestSeq = 0
    private var directorIdeaHistory: [String: [String]] = [:]
    private var directorIdea: String = ""
    private var directorStyle: String = PromptLibrary.defaultStyle
    private var directorTotal: Int = PromptLibrary.defaultTotalSeconds
    private var directorAnswers: [String: String] = [:]
    private var directorBible: [String: Any]?
    private var directorOutline: String = ""
    private var directorEpisode: Int = 1
    private var directorScript: String = ""
    private var directorStage: String = "idle"
    private var directorEpisodesMap: [Int: String] = [:]
    private var directorLastGenreOptions: [String] = []
    private let fallbackMarketOptions: [String] = [
        "国内市场：中文语境，面向红果/抖音等竖屏短剧平台，强情绪快节奏，尺度偏安全",
        "海外欧美市场：英文人名与欧美场景，强设定、直球冲突和反转，尺度更开放",
        "东南亚/日韩市场：本地化人物关系，强情绪与家庭/阶层反转，中等尺度"
    ]
    private let fallbackAudienceOptions: [String] = [
        "女频向：重情感关系、代入感和主角成长，情绪细节要足",
        "男频向：重目标推进、对抗升级和爽点释放，节奏要硬",
        "泛受众：弱化性别标签，用强冲突和普世情绪破圈"
    ]
    private let fallbackLeadOptions: [String] = [
        "女性成长/女强视角：主角从低处起步，靠能力或底牌完成反击",
        "男性逆袭/小人物视角：底层主角被轻视后凭证据、身份或本事翻盘",
        "双强/群像/反派视角：主角与对手势均力敌，或用反派/旁观者视角切入"
    ]
    @Published var toast: String?
    @Published var authError: String?
    @Published var videoStatus: String = ""
    @Published var videoURL: String?
    @Published var isVideoGenerating: Bool = false
    @Published var homeBanner: [String: Any] = [:]

    let voiceApi = AijuVoiceApi.shared
    private var streamTask: Task<Void, Never>?
    private var cloudSyncTask: Task<Void, Never>?
    private var cloudRestoring = false
    private var latestWebVersion = ""
    private let defaults = UserDefaults.standard
    private let selectedKey = "aiju_ios_selected_project"
    private let cloudVideoPrefix = "aiju_ios_cloud_video_"
    private let agentRulesCacheKey = "aiju_ios_git_agent_rules_v1"
    private let storyboardRulesCacheKey = "aiju_ios_git_storyboard_rules_v1"
    private let styleLibraryCacheKey = "aiju_ios_style_library_v1"
    private var lastLocalCloudWriteAt: Double = 0

    static let sampleVideoURL = "https://storage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4"

    init() {
        isLoggedIn = voiceApi.hasToken
        isAdmin = voiceApi.isAdmin
        isMember = defaults.bool(forKey: "aiju_ios_member")
        loadRuleCaches()
        cloudRestoring = true
        loadProjects()
        cloudRestoring = false
        Task { await loadHomeBanner() }
        Task { await startRealtimeSyncLoop() }
        if isLoggedIn {
            Task {
                await refreshRuleLibraries()
                await restoreProjectsFromCloud()
            }
        }
    }

    func loadHomeBanner() async {
        do {
            let r = try await voiceApi.publicAppAdsBanner()
            if let b = r["banner"] as? [String: Any], !b.isEmpty {
                homeBanner = b
            }
        } catch {}
    }

    var currentProject: StudioProject? {
        guard let id = selectedProjectID else { return nil }
        return projects.first(where: { $0.id == id })
    }

    var currentProjectBindingID: String {
        currentProject?.id ?? ""
    }

    private var projectsFileURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return dir.appendingPathComponent("aiju_studio_ios_projects.json")
    }

    private func loadProjects() {
        var loaded: [StudioProject] = []
        if let data = try? Data(contentsOf: projectsFileURL),
           let decoded = try? JSONDecoder().decode([StudioProject].self, from: data) {
            loaded = decoded
        }
        loaded.removeAll(where: { $0.isDemo })
        projects = loaded
        let saved = (defaults.string(forKey: selectedKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !saved.isEmpty, loaded.contains(where: { $0.id == saved }) {
            selectedProjectID = saved
        } else {
            selectedProjectID = loaded.max(by: { $0.updatedAt < $1.updatedAt })?.id ?? loaded.first?.id
        }
        saveProjects()
    }

    private func autoSelectProjectIfNeeded() {
        if let sel = selectedProjectID, projects.contains(where: { $0.id == sel }) { return }
        let saved = (defaults.string(forKey: selectedKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !saved.isEmpty, let match = projects.first(where: { $0.id == saved }) {
            selectedProjectID = match.id
        } else {
            selectedProjectID = projects.max(by: { $0.updatedAt < $1.updatedAt })?.id ?? projects.first?.id
        }
    }

    func saveProjects() {
        if let data = try? JSONEncoder().encode(projects) {
            try? data.write(to: projectsFileURL, options: .atomic)
        }
        if let id = selectedProjectID {
            defaults.set(id, forKey: selectedKey)
        }
        scheduleCloudSync()
    }

    private func scheduleCloudSync() {
        guard isLoggedIn, !cloudRestoring, voiceApi.hasToken else { return }
        cloudSyncTask?.cancel()
        cloudSyncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if Task.isCancelled { return }
            await self?.syncProjectsToCloud()
        }
    }

    private func projectToCloudJson(_ p: StudioProject) -> [String: Any] {
        let ordered = p.segments.sorted { $0.startSec < $1.startSec }
        let script = ordered.map { $0.content }.joined(separator: "\n\n")
        let segArr: [[String: Any]] = ordered.map {
            ["startSec": $0.startSec, "endSec": $0.endSec, "content": $0.content]
        }
        let charArr: [[String: Any]] = p.characters.map {
            ["name": $0.name, "persona": $0.persona, "appearance": $0.appearance]
        }
        let shotArr: [[String: Any]] = p.shots.map {
            ["durationSec": $0.durationSec, "sceneDescription": $0.sceneDescription, "visualDescription": $0.visualDescription]
        }
        let planSegs: [[String: Any]] = p.shots.map {
            ["seconds": max(1, $0.durationSec), "scene": $0.sceneDescription, "prompt": $0.visualDescription, "text": $0.visualDescription]
        }
        let totalSeg = ordered.reduce(0) { $0 + max(1, $1.endSec - $1.startSec) }
        let totalShot = p.shots.reduce(0) { $0 + max(1, $1.durationSec) }
        let total = totalSeg > 0 ? totalSeg : (totalShot > 0 ? totalShot : 135)
        let updated = Int64(p.updatedAt.timeIntervalSince1970 * 1000)
        let video = defaults.string(forKey: cloudVideoPrefix + p.id) ?? ""
        return [
            "id": p.id, "name": p.name, "display_name": p.name,
            "created": updated, "updated": updated, "nameLocked": true,
            "document": script, "mode": "script", "total": total, "seg": 45, "style": "都市情感",
            "plan": ["segments": planSegs, "builtAt": updated] as [String: Any],
            "app_segments": segArr, "app_characters": charArr, "app_shots": shotArr, "app_video": video
        ]
    }

    func syncProjectsToCloud() async {
        guard isLoggedIn, voiceApi.hasToken else { return }
        do {
            let r = try await voiceApi.userDataGetKeys(["aiju_drama_projects"])
            let data = (r["data"] as? [String: Any]) ?? [:]
            var existing: [[String: Any]] = []
            if let s = data["aiju_drama_projects"] as? String, let d = s.data(using: .utf8),
               let arr = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] {
                existing = arr
            }
            var next: [[String: Any]] = []
            for p in projects where !p.isDemo {
                var item = projectToCloudJson(p)
                if let old = existing.first(where: { rfStr($0, "id") == p.id }) {
                    for (k, v) in old where item[k] == nil { item[k] = v }
                }
                next.append(item)
            }
            for old in existing {
                let id = rfStr(old, "id")
                if id.isEmpty || next.contains(where: { rfStr($0, "id") == id }) { continue }
                if next.count >= 30 { break }
                if old.keys.contains("app_segments") || old.keys.contains("app_shots") || old.keys.contains("app_characters") {
                    next.append(old)
                }
            }
            if let d = try? JSONSerialization.data(withJSONObject: next), let s = String(data: d, encoding: .utf8) {
                _ = try? await voiceApi.userDataSave(data: ["aiju_drama_projects": s])
                lastLocalCloudWriteAt = Date().timeIntervalSince1970 * 1000
            }
        } catch {}
    }

    func restoreProjectsFromCloud() async {
        guard isLoggedIn, voiceApi.hasToken else { return }
        do {
            let r = try await voiceApi.userDataGetKeys(["aiju_drama_projects", "aiju_deleted_projects"])
            let data = (r["data"] as? [String: Any]) ?? [:]
            var del: [String: Any] = [:]
            if let s = data["aiju_deleted_projects"] as? String, let d = s.data(using: .utf8),
               let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { del = o }
            var arr: [[String: Any]] = []
            if let s = data["aiju_drama_projects"] as? String, let d = s.data(using: .utf8),
               let a = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] { arr = a }
            cloudRestoring = true
            for o in arr {
                let id = rfStr(o, "id")
                if id.isEmpty || id == DemoData.projectID { continue }
                let dr = o["_director"] as? [String: Any]
                var webScript = rfStr(o, "document")
                if webScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let dr = dr {
                    if let eps = dr["episodes"] as? [[String: Any]] {
                        var bestNo = 0
                        for e in eps {
                            let no = (e["no"] as? NSNumber)?.intValue ?? Int(String(describing: e["no"] ?? 0)) ?? 0
                            let tx = rfStr(e, "text")
                            if !tx.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && no >= bestNo {
                                bestNo = no
                                webScript = tx
                            }
                        }
                    }
                    if webScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { webScript = rfStr(dr, "script") }
                }
                let hasWebContent = !webScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (dr != nil && (
                    !rfStr(dr, "idea").isEmpty || !rfStr(dr, "outline").isEmpty || !rfStr(dr, "script").isEmpty ||
                    (dr?["bible"] as? [String: Any]) != nil || ((dr?["episodes"] as? [[String: Any]])?.isEmpty == false)
                )) || ((o["scriptEpisodes"] as? [[String: Any]])?.isEmpty == false)
                let hasApp = o.keys.contains("app_segments") || o.keys.contains("app_shots") || o.keys.contains("app_characters") || !rfStr(o, "app_video").isEmpty
                if !hasApp && !hasWebContent { continue }
                let delAt = (del["drama:\(id)"] as? NSNumber)?.int64Value ?? 0
                let updatedMs = (o["updated"] as? NSNumber)?.int64Value ?? 0
                if delAt > 0 && delAt >= updatedMs { continue }
                let name = rfStr(o, "name", "display_name")
                let updatedDate = Date(timeIntervalSince1970: TimeInterval(updatedMs > 0 ? Double(updatedMs) / 1000.0 : Date().timeIntervalSince1970))
                var segs: [ScriptSegment] = (o["app_segments"] as? [[String: Any]] ?? []).map { s in
                    ScriptSegment(startSec: rfInt(s, "startSec", "start_sec"), endSec: rfInt(s, "endSec", "end_sec"), content: rfStr(s, "content"))
                }
                var chars: [CharacterProfile] = (o["app_characters"] as? [[String: Any]] ?? []).map { c in
                    CharacterProfile(name: rfStr(c, "name"), persona: rfStr(c, "persona"), appearance: rfStr(c, "appearance"))
                }
                var shots: [StoryboardShot] = (o["app_shots"] as? [[String: Any]] ?? []).map { sh in
                    StoryboardShot(durationSec: rfInt(sh, "durationSec", "duration_sec"), sceneDescription: rfStr(sh, "sceneDescription"), visualDescription: rfStr(sh, "visualDescription"))
                }
                // 以网页端 Agent 产出的剧本为准：网页 _director 里有剧本/分集时，优先用网页剧本重建 APP 文稿、角色和分镜；
                // 网页项目没有 app_* 字段时，也能用 document / _director 剧本生成原生可编辑内容。
                let hasDirectorScript = dr != nil && (
                    ((dr?["episodes"] as? [[String: Any]])?.isEmpty == false) || !rfStr(dr, "script").isEmpty || !rfStr(dr, "outline").isEmpty
                )
                let preferWebScript = !webScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (hasDirectorScript || ((o["scriptEpisodes"] as? [[String: Any]])?.isEmpty == false))
                if preferWebScript {
                    let parsed = ScriptAnalyzer.parseSegments(webScript)
                    if !parsed.isEmpty {
                        segs = parsed
                    } else {
                        let rawTotal = rfInt(o, "total", "total_seconds")
                        let webTotal = rawTotal > 0 ? max(45, min(270, rawTotal)) : 135
                        segs = [ScriptSegment(startSec: 0, endSec: webTotal, content: webScript)]
                    }
                    chars = ScriptAnalyzer.extractCharacters(webScript)
                    shots = ScriptAnalyzer.buildStoryboard(webScript)
                } else {
                    if segs.isEmpty && !webScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        let parsed = ScriptAnalyzer.parseSegments(webScript)
                        if !parsed.isEmpty {
                            segs = parsed
                        } else {
                            let rawTotal = rfInt(o, "total", "total_seconds")
                            let webTotal = rawTotal > 0 ? max(45, min(270, rawTotal)) : 135
                            segs = [ScriptSegment(startSec: 0, endSec: webTotal, content: webScript)]
                        }
                    }
                    if chars.isEmpty && !webScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        chars = ScriptAnalyzer.extractCharacters(webScript)
                    }
                    if shots.isEmpty && !webScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        shots = ScriptAnalyzer.buildStoryboard(webScript)
                    }
                }
                let video = rfStr(o, "app_video")
                if !video.isEmpty { defaults.set(video, forKey: cloudVideoPrefix + id) }
                if let idx = projects.firstIndex(where: { $0.id == id }) {
                    let localMs = Int64(projects[idx].updatedAt.timeIntervalSince1970 * 1000)
                    if updatedMs >= localMs && (!segs.isEmpty || !chars.isEmpty || !shots.isEmpty) {
                        if !name.isEmpty { projects[idx].name = name }
                        projects[idx].updatedAt = updatedDate
                        if !segs.isEmpty { projects[idx].segments = segs }
                        if !chars.isEmpty { projects[idx].characters = chars }
                        if !shots.isEmpty { projects[idx].shots = shots }
                    }
                } else if !segs.isEmpty || !chars.isEmpty || !shots.isEmpty {
                    projects.insert(StudioProject(
                        id: id,
                        name: name.isEmpty ? "AI短剧" : name,
                        isDemo: false,
                        updatedAt: updatedDate,
                        segments: segs,
                        characters: chars,
                        shots: shots
                    ), at: 0)
                }
            }
            cloudRestoring = false
            autoSelectProjectIfNeeded()
            saveProjects()
            if let sel = selectedProjectID, projects.contains(where: { $0.id == sel }) {
                videoURL = defaults.string(forKey: cloudVideoPrefix + sel)
            }
        } catch {
            cloudRestoring = false
        }
    }

    private func removeProjectFromCloud(_ id: String) async {
        guard isLoggedIn, voiceApi.hasToken else { return }
        do {
            let r = try await voiceApi.userDataGetKeys(["aiju_drama_projects", "aiju_deleted_projects"])
            let data = (r["data"] as? [String: Any]) ?? [:]
            var arr: [[String: Any]] = []
            if let s = data["aiju_drama_projects"] as? String, let d = s.data(using: .utf8),
               let a = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] { arr = a }
            arr.removeAll { rfStr($0, "id") == id }
            var del: [String: Any] = [:]
            if let s = data["aiju_deleted_projects"] as? String, let d = s.data(using: .utf8),
               let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { del = o }
            del["drama:\(id)"] = rfMs()
            var payload: [String: Any] = [:]
            if let d = try? JSONSerialization.data(withJSONObject: arr), let s = String(data: d, encoding: .utf8) {
                payload["aiju_drama_projects"] = s
            }
            if let d = try? JSONSerialization.data(withJSONObject: del), let s = String(data: d, encoding: .utf8) {
                payload["aiju_deleted_projects"] = s
            }
            _ = try? await voiceApi.userDataSave(data: payload)
        } catch {}
    }

    func showToast(_ text: String) {
        AijuFeedback.shared.auto(text)
        toast = text
        let current = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            if self?.toast == current {
                self?.toast = nil
            }
        }
    }

    func login(username: String, password: String) async -> Bool {
        authError = nil
        if username.trimmingCharacters(in: .whitespaces).isEmpty || password.trimmingCharacters(in: .whitespaces).isEmpty {
            authError = "请输入账号和密码"
            return false
        }
        do {
            try await voiceApi.login(username: username, password: password)
            isLoggedIn = true
            isAdmin = voiceApi.isAdmin
            defaults.set(true, forKey: "aiju_ios_logged_in")
            await refreshMemberCenter()
            await refreshRuleLibraries()
            await restoreProjectsFromCloud()
            showToast("已登录，已连接爱剧AI账号")
            return true
        } catch {
            let msg = (error as? VoiceApiError)?.message ?? error.localizedDescription
            authError = msg
            return false
        }
    }

    func logout() {
        cloudSyncTask?.cancel()
        cloudSyncTask = nil
        isLoggedIn = false
        isAdmin = false
        memberWallet = [:]
        memberPlans = []
        memberLedger = []
        defaults.set(false, forKey: "aiju_ios_logged_in")
        Task { await voiceApi.logout() }
        showToast("已退出登录，返回游客只读模式")
    }

    private func applyWallet(_ wallet: [String: Any]) {
        let expire = (wallet["member_expire"] as? Int) ?? Int((wallet["member_expire"] as? Double) ?? 0)
        let active = (wallet["is_admin"] as? Bool == true) || (wallet["is_free"] as? Bool == true) || Int(Date().timeIntervalSince1970) < expire
        isMember = active
        defaults.set(active, forKey: "aiju_ios_member")
    }

    func refreshMemberCenter() async {
        guard isLoggedIn else { return }
        memberLoading = true
        defer { memberLoading = false }
        do {
            let r = try await voiceApi.memberCenter()
            if let w = r["wallet"] as? [String: Any] {
                memberWallet = w
                applyWallet(w)
            }
            memberPlans = (r["plans"] as? [[String: Any]]) ?? []
            memberLedger = (r["ledger"] as? [[String: Any]]) ?? []
        } catch {
            showToast("会员信息加载失败：\(error.localizedDescription)")
        }
    }

    func syncWallet(_ wallet: [String: Any]) {
        memberWallet = wallet
        applyWallet(wallet)
    }

    private func fetchVersionText(_ urlString: String, key: String) async -> String {
        guard let url = URL(string: urlString) else { return "" }
        do {
            var req = URLRequest(url: url)
            req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            req.timeoutInterval = 8
            let (data, _) = try await URLSession.shared.data(for: req)
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let value = obj[key] as? String else { return "" }
            return value.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            return ""
        }
    }

    private func isNewerVersion(_ remote: String, _ current: String) -> Bool {
        func parts(_ v: String) -> [Int] {
            guard let regex = try? NSRegularExpression(pattern: "\\d+", options: []) else { return [] }
            let ns = v as NSString
            let matches = regex.matches(in: v, options: [], range: NSRange(location: 0, length: ns.length)).prefix(4)
            return matches.compactMap { Int(ns.substring(with: $0.range)) }
        }
        let a = parts(remote)
        let b = parts(current)
        if a.isEmpty || b.isEmpty { return false }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    private func startRealtimeSyncLoop() async {
        try? await Task.sleep(nanoseconds: 3_500_000_000)
        while !Task.isCancelled {
            await pollRealtimeSync()
            try? await Task.sleep(nanoseconds: 5_000_000_000)
        }
    }

    private func syncSig(_ obj: Any?) -> String {
        guard let o = obj as? [String: Any] else { return "" }
        let m = (o["mtime"] as? NSNumber)?.int64Value ?? 0
        let s = (o["size"] as? NSNumber)?.int64Value ?? 0
        return "\(m):\(s)"
    }

    private func realtimeChanged(key: String, value: String, triggerOnFirst: Bool) -> Bool {
        if value.isEmpty { return false }
        let old = defaults.string(forKey: key) ?? ""
        if old == value { return false }
        defaults.set(value, forKey: key)
        return !old.isEmpty || triggerOnFirst
    }

    private func syncWalletSnapshot(_ wallet: [String: Any]) {
        memberWallet = wallet
        let expire = (wallet["member_expire"] as? NSNumber)?.doubleValue ?? 0
        let admin = (wallet["is_admin"] as? Bool) ?? false
        let free = (wallet["is_free"] as? Bool) ?? false
        isMember = admin || free || expire > Date().timeIntervalSince1970
        defaults.set(isMember, forKey: "aiju_ios_member")
    }

    func pollRealtimeSync() async {
        guard isLoggedIn, voiceApi.hasToken else { return }
        guard let st = try? await voiceApi.syncStatus(), (st["success"] as? Bool) != false else { return }
        let rules = st["rules"] as? [String: Any] ?? [:]
        let needAgent = realtimeChanged(key: "aiju_ios_sync_agent", value: syncSig(rules["agent"]), triggerOnFirst: true)
        let needStory = realtimeChanged(key: "aiju_ios_sync_storyboard", value: syncSig(rules["storyboard"]), triggerOnFirst: true)
        let needStyle = realtimeChanged(key: "aiju_ios_sync_style", value: syncSig(rules["style"]), triggerOnFirst: true)
        let needAds = realtimeChanged(key: "aiju_ios_sync_ads", value: syncSig(st["ads"]), triggerOnFirst: true)
        if needAgent || needStory || needStyle {
            await refreshRuleLibraries()
        }
        if needAds {
            await loadHomeBanner()
        }
        if let ud = st["user_data"] as? [String: Any] {
            let at = (ud["updated_at"] as? NSNumber)?.int64Value ?? 0
            if at > 0 {
                let oldVal = (defaults.object(forKey: "aiju_ios_sync_user_data_at") as? NSNumber)?.int64Value ?? 0
                if oldVal != at {
                    defaults.set(NSNumber(value: at), forKey: "aiju_ios_sync_user_data_at")
                    let recentOwn = Date().timeIntervalSince1970 * 1000 - lastLocalCloudWriteAt < 4000
                    if oldVal > 0 && !recentOwn && !isStreaming {
                        await restoreProjectsFromCloud()
                    }
                }
            }
        }
        if let wallet = st["wallet"] as? [String: Any] {
            let data = try? JSONSerialization.data(withJSONObject: wallet, options: [.sortedKeys])
            let sig = String(data: data ?? Data(), encoding: .utf8) ?? ""
            if !sig.isEmpty {
                let old = defaults.string(forKey: "aiju_ios_sync_wallet") ?? ""
                if old != sig {
                    defaults.set(sig, forKey: "aiju_ios_sync_wallet")
                    if !old.isEmpty { syncWalletSnapshot(wallet) }
                }
            }
        }
    }

    func pollWebUpdate() async {
        let t = Int(Date().timeIntervalSince1970 * 1000)
        // 只检查 App 版本更新；不再显示网页端版本更新提示。
        let iosVer = await fetchVersionText("https://ainiseo.com/mj/files/ios-info.json?t=\(t)", key: "version")
        let current = ((Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var nextLabel = ""
        if !iosVer.isEmpty && isNewerVersion(iosVer, current) {
            nextLabel = "有更新 v\(iosVer)"
        }
        if updateLabel != nextLabel { updateLabel = nextLabel }
    }

    func acceptWebUpdate() {
        updateLabel = ""
    }

    func selectProject(_ id: String) {
        if isStreaming { return }
        selectedProjectID = id
        videoURL = defaults.string(forKey: cloudVideoPrefix + id)
        videoStatus = videoURL == nil ? "" : "成片已保存"
        saveProjects()
    }

    @discardableResult
    func createProject(name: String, select: Bool = true) -> String {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = clean.isEmpty ? "新短剧" : clean
        let id = "proj_\(Int(Date().timeIntervalSince1970 * 1000))_\(Int.random(in: 100...999))"
        let project = StudioProject(
            id: id,
            name: title,
            isDemo: false,
            updatedAt: Date(),
            segments: [],
            characters: [],
            shots: []
        )
        projects.insert(project, at: 0)
        if select { selectedProjectID = id }
        ensureAgentGreeting()
        saveProjects()
        return id
    }

    func deleteProject(_ id: String) {
        guard isLoggedIn else {
            showToast("游客模式：请先登录后删除项目")
            return
        }
        guard let project = projects.first(where: { $0.id == id }) else { return }
        if project.isDemo {
            showToast("内置示例项目不可删除")
            return
        }
        projects.removeAll(where: { $0.id == id })
        if selectedProjectID == id {
            selectedProjectID = nil
            defaults.removeObject(forKey: selectedKey)
            autoSelectProjectIfNeeded()
        }
        defaults.removeObject(forKey: cloudVideoPrefix + id)
        saveProjects()
        Task { await removeProjectFromCloud(id) }
        showToast("已删除项目：\(project.name)")
    }

    func renameProject(_ id: String, name: String) {
        guard isLoggedIn else {
            showToast("游客模式：请先登录后修改项目")
            return
        }
        guard let index = projects.firstIndex(where: { $0.id == id }) else { return }
        if projects[index].isDemo {
            showToast("内置示例项目不可修改")
            return
        }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        guard !clean.isEmpty else {
            showToast("剧名不能为空")
            return
        }
        projects[index].name = String(clean.prefix(40))
        projects[index].updatedAt = Date()
        saveProjects()
        showToast("剧名已修改")
    }

    func saveCurrentProject() {
        guard isLoggedIn else {
            showToast("游客模式：请先登录后保存")
            return
        }
        guard let id = currentProject?.id, let index = projects.firstIndex(where: { $0.id == id }) else { return }
        projects[index].updatedAt = Date()
        saveProjects()
        showToast("已保存到本地")
    }

    private func saveRuleCache(_ rules: [[String: Any]], forKey key: String) {
        if let data = try? JSONSerialization.data(withJSONObject: rules) {
            defaults.set(data, forKey: key)
        }
    }

    private func loadRuleCaches() {
        if let data = defaults.data(forKey: agentRulesCacheKey),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            agentRules = arr
        }
        if let data = defaults.data(forKey: storyboardRulesCacheKey),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            storyboardRules = arr
        }
        if let data = defaults.data(forKey: styleLibraryCacheKey),
           let lib = try? JSONDecoder().decode(StyleRuleLibrary.self, from: data) {
            styleRuleLibrary = lib
        } else if let raw = defaults.string(forKey: "aiju_ios_prompt_rule_/api/style/rule-library"),
                  let data = raw.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            // 兼容旧版仅保存原始 JSON 字符串的缓存。
            let parsed = StyleRuleLibrary.parse(obj)
            if !parsed.styles.isEmpty || !parsed.globals.isEmpty {
                styleRuleLibrary = parsed
                if let encoded = try? JSONEncoder().encode(parsed) {
                    defaults.set(encoded, forKey: styleLibraryCacheKey)
                }
            }
        }
        rulesRefreshed = !agentRules.isEmpty || !storyboardRules.isEmpty || !styleRuleLibrary.styles.isEmpty
    }

    func refreshRuleLibraries() async {
        guard isLoggedIn else { return }
        do {
            let r = try await voiceApi.fetchRuleLibrary(path: "/api/aiju/agent-rules")
            if (r["success"] as? Bool) != false, let rules = r["rules"] as? [[String: Any]] {
                agentRules = rules
                saveRuleCache(rules, forKey: agentRulesCacheKey)
            }
        } catch {}
        do {
            let r = try await voiceApi.fetchRuleLibrary(path: "/api/aiju/storyboard-rules")
            if (r["success"] as? Bool) != false, let rules = r["rules"] as? [[String: Any]] {
                storyboardRules = rules
                saveRuleCache(rules, forKey: storyboardRulesCacheKey)
            }
        } catch {}
        // 风格规则库：解析为本地可读对象并持久化，断网时使用上次解析缓存。
        if let r = try? await voiceApi.fetchRuleLibrary(path: "/api/style/rule-library"),
           (r["success"] as? Bool) != false,
           let lib = r["library"] as? [String: Any] {
            let parsed = StyleRuleLibrary.parse(lib)
            if !parsed.styles.isEmpty || !parsed.globals.isEmpty {
                styleRuleLibrary = parsed
                if let encoded = try? JSONEncoder().encode(parsed) {
                    defaults.set(encoded, forKey: styleLibraryCacheKey)
                }
                if let data = try? JSONSerialization.data(withJSONObject: lib),
                   let text = String(data: data, encoding: .utf8) {
                    defaults.set(text, forKey: "aiju_ios_prompt_rule_/api/style/rule-library")
                }
            }
        }
        // 其余提示词规则库保留原始 JSON 缓存（与安卓 PromptRuleStore 同步范围一致）。
        for path in ["/api/character/rule-library", "/api/product/rule-library", "/api/i2v/rule-library"] {
            if let r = try? await voiceApi.fetchRuleLibrary(path: path),
               let lib = r["library"] as? [String: Any],
               let data = try? JSONSerialization.data(withJSONObject: lib),
               let text = String(data: data, encoding: .utf8) {
                defaults.set(text, forKey: "aiju_ios_prompt_rule_\(path)")
            }
        }
        rulesRefreshed = true
    }

    /// 本地读取解析后的风格规则（等价安卓 PromptLibrary.styleRules/styleEntry）。
    func localStyleRules(for style: String, limit: Int = 20) -> [String] {
        styleRuleLibrary.rules(for: style, limit: limit)
    }

    func localStyleEntry(for style: String) -> StyleRuleEntry? {
        styleRuleLibrary.entry(for: style)
    }

    private func applyProposedRules(_ proposal: [String: Any], storyboard: Bool) async -> String {
        let items = (proposal["issues"] as? [[String: Any]]) ?? []
        var rules: [[String: Any]] = []
        for it in items {
            guard (it["found"] as? Bool) == true,
                  let matches = it["matches"] as? [[String: Any]],
                  let mt = matches.first else { continue }
            let proposed = (it["proposedRule"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                ? (it["proposedRule"] as? String ?? "")
                : (mt["proposedRule"] as? String ?? "")
            let repo = (mt["repo"] as? String) ?? ""
            let path = (mt["path"] as? String) ?? ""
            if proposed.isEmpty || repo.isEmpty || path.isEmpty { continue }
            rules.append([
                "issue": (it["issue"] as? String) ?? "",
                "proposedRule": proposed,
                "source": [
                    "repo": repo, "path": path,
                    "quote": (mt["quote"] as? String) ?? "",
                    "url": (mt["url"] as? String) ?? ""
                ]
            ])
        }
        guard !rules.isEmpty else {
            return "白名单 GitHub 仓库与 GitHub 搜索均未找到匹配规则，规则库未改动"
        }
        do {
            let res = try await voiceApi.applyRule(
                path: storyboard ? "/api/aiju/storyboard-rule-apply" : "/api/aiju/agent-rule-apply",
                rules: Array(rules.prefix(12))
            )
            let added = (res["added"] as? Int) ?? 0
            let existing = (res["existing"] as? Int) ?? 0
            await refreshRuleLibraries()
            return "GitHub 规则库已更新：新增 \(added) 条，已存在 \(existing) 条"
        } catch {
            return "GitHub 规则更新失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)"
        }
    }

    private func uniqueIssues(_ issues: [String]) -> [String] {
        var seen = Set<String>()
        return issues.filter { seen.insert($0).inserted }
    }

    private func syncGithubRulesForIssues(issues: [String], projectId: String, storyboard: Bool) async -> String {
        let list = Array(uniqueIssues(issues).prefix(12))
        do {
            let proposal = try await voiceApi.proposeRules(issues: list, projectId: projectId)
            return await applyProposedRules(proposal, storyboard: storyboard)
        } catch {
            return "GitHub 规则检索失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)"
        }
    }

    func checkScriptWithRules() async -> [String] {
        guard let current = currentProject else { return ["未选择项目"] }
        let script = current.segments.sorted(by: { $0.startSec < $1.startSec }).map { $0.content }.joined(separator: "\n\n")
        guard !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return ["当前项目还没有剧本内容"] }
        let report = ScriptCheckEngine.check(script: script, characterNames: current.characters.map { $0.name })
        let issues = report.all
        var lines: [String] = []
        let count = report.hard.count + report.issues.count
        lines.append(
            (count == 0 ? "✓ 剧本检查通过：0 条问题" : "剧本检查发现 \(count) 条问题")
                + "（\(report.segments) 段 · \(report.dialogues) 句台词）"
        )
        if !report.hard.isEmpty {
            lines.append("【硬规则问题 \(report.hard.count) 条】")
            lines.append(contentsOf: report.hard.map { "· \($0)" })
        }
        if !report.issues.isEmpty {
            lines.append("【GitHub 剧本问题 \(report.issues.count) 条】")
            lines.append(contentsOf: report.issues.map { "· \($0)" })
        }
        if !report.warnings.isEmpty {
            lines.append("【提醒 / 风险提示 \(report.warnings.count) 条】")
            lines.append(contentsOf: report.warnings.map { "· \($0)" })
        }
        if isLoggedIn {
            await refreshRuleLibraries()
            lines.append("")
            lines.append("【GitHub 规则同步】")
            if issues.isEmpty {
                lines.append("已同步网页端 GitHub 剧本规则 \(agentRules.count) 条")
            } else {
                lines.append(await syncGithubRulesForIssues(issues: issues, projectId: current.id, storyboard: false))
            }
        } else {
            lines.append("未登录：使用 App 内置 GitHub 规则检查")
        }
        return lines
    }

    func checkStoryboardWithRules() async -> [String] {
        guard let current = currentProject else { return ["未选择项目"] }
        if current.shots.isEmpty { return ["当前还没有分镜，请先点击「从剧本生成分镜」"] }
        let issues = StoryboardCheckEngine.check(current.shots)
        var lines: [String] = []
        lines.append(
            (issues.isEmpty ? "✓ 分镜检查通过：0 条问题" : "分镜检查发现 \(issues.count) 条问题")
                + "（\(current.shots.count) 镜）"
        )
        lines.append(contentsOf: issues.map { "· \($0)" })
        if isLoggedIn {
            await refreshRuleLibraries()
            lines.append("")
            lines.append("【GitHub 规则同步】")
            if issues.isEmpty {
                lines.append("已同步网页端 GitHub 分镜规则 \(storyboardRules.count) 条")
            } else {
                lines.append(await syncGithubRulesForIssues(issues: issues, projectId: current.id, storyboard: true))
            }
        }
        return lines
    }

    func checkScript() -> [String] {
        guard let current = currentProject else { return ["未选择项目"] }
        if current.segments.isEmpty { return ["当前项目还没有剧本内容"] }
        let script = current.segments.sorted(by: { $0.startSec < $1.startSec }).map { $0.content }.joined(separator: "\n\n")
        return ScriptCheckEngine.check(script: script, characterNames: current.characters.map { $0.name }).all
    }

    /// 对齐安卓 autoGitRuleLoop：导入/新建/Agent 生成/重新分镜后自动本地检查 → 规则检索 → 回写服务端。
    func scheduleAutoGitRuleLoop(projectId: String) {
        guard isLoggedIn, voiceApi.hasToken else { return }
        if autoGitRunning.contains(projectId) {
            autoGitPending.insert(projectId)
            return
        }
        autoGitRunning.insert(projectId)
        Task { @MainActor in
            await self.runAutoGitRuleLoop(projectId: projectId)
            self.autoGitRunning.remove(projectId)
            if self.autoGitPending.remove(projectId) != nil {
                self.scheduleAutoGitRuleLoop(projectId: projectId)
            }
        }
    }

    private func runAutoGitRuleLoop(projectId: String) async {
        guard isLoggedIn, voiceApi.hasToken else { return }
        await refreshRuleLibraries()
        guard let current = projects.first(where: { $0.id == projectId }) else { return }
        let script = current.segments.sorted(by: { $0.startSec < $1.startSec })
            .map { $0.content }.joined(separator: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !script.isEmpty {
            let report = ScriptCheckEngine.check(script: script, characterNames: current.characters.map { $0.name })
            if !report.all.isEmpty {
                _ = await syncGithubRulesForIssues(issues: report.all, projectId: projectId, storyboard: false)
            }
        }
        if !current.shots.isEmpty {
            let issues = StoryboardCheckEngine.check(current.shots)
            if !issues.isEmpty {
                _ = await syncGithubRulesForIssues(issues: issues, projectId: projectId, storyboard: true)
            }
        }
    }

    func createProjectWithScript(name: String, script: String) {
        guard isLoggedIn else {
            showToast("游客模式：请先登录")
            return
        }
        let clean = script.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            showToast("生成内容为空")
            return
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "AI短剧" : name
        let id = createProject(name: cleanName, select: true)
        guard let index = projects.firstIndex(where: { $0.id == id }) else { return }
        let segments = ScriptAnalyzer.parseSegments(clean)
        let safeSegments = segments.isEmpty ? [ScriptSegment(startSec: 0, endSec: 45, content: clean)] : segments
        projects[index].segments = safeSegments
        projects[index].characters = ScriptAnalyzer.extractCharacters(clean)
        projects[index].shots = ScriptAnalyzer.buildStoryboard(clean)
        projects[index].updatedAt = Date()
        saveProjects()
        showToast("已创建项目：\(cleanName)")
        scheduleAutoGitRuleLoop(projectId: id)
    }

    func updateSegment(_ segment: ScriptSegment) {
        guard isLoggedIn, let pid = currentProject?.id,
              let pIndex = projects.firstIndex(where: { $0.id == pid }),
              let sIndex = projects[pIndex].segments.firstIndex(where: { $0.id == segment.id }) else { return }
        projects[pIndex].segments[sIndex].content = segment.content
        projects[pIndex].updatedAt = Date()
        saveProjects()
    }

    func addSegment() {
        guard isLoggedIn, let pid = currentProject?.id,
              let index = projects.firstIndex(where: { $0.id == pid }) else { return }
        let nextStart = projects[index].segments.map { $0.endSec }.max() ?? 0
        projects[index].segments.append(ScriptSegment(startSec: nextStart, endSec: nextStart + 45, content: ""))
        projects[index].updatedAt = Date()
        saveProjects()
    }

    func deleteSegment(_ segment: ScriptSegment) {
        guard isLoggedIn, let pid = currentProject?.id,
              let index = projects.firstIndex(where: { $0.id == pid }) else { return }
        projects[index].segments.removeAll(where: { $0.id == segment.id })
        saveProjects()
    }

    func updateCharacter(_ character: CharacterProfile) {
        guard isLoggedIn, let pid = currentProject?.id,
              let pIndex = projects.firstIndex(where: { $0.id == pid }),
              let cIndex = projects[pIndex].characters.firstIndex(where: { $0.id == character.id }) else { return }
        projects[pIndex].characters[cIndex] = character
        projects[pIndex].updatedAt = Date()
        saveProjects()
    }

    func addCharacter() {
        guard isLoggedIn, let pid = currentProject?.id,
              let index = projects.firstIndex(where: { $0.id == pid }) else { return }
        projects[index].characters.append(CharacterProfile(name: "新角色", persona: "", appearance: ""))
        saveProjects()
    }

    func deleteCharacter(_ character: CharacterProfile) {
        guard isLoggedIn, let pid = currentProject?.id,
              let index = projects.firstIndex(where: { $0.id == pid }) else { return }
        projects[index].characters.removeAll(where: { $0.id == character.id })
        saveProjects()
    }

    func updateShot(_ shot: StoryboardShot) {
        guard isLoggedIn, let pid = currentProject?.id,
              let pIndex = projects.firstIndex(where: { $0.id == pid }),
              let sIndex = projects[pIndex].shots.firstIndex(where: { $0.id == shot.id }) else { return }
        projects[pIndex].shots[sIndex] = shot
        projects[pIndex].updatedAt = Date()
        saveProjects()
    }

    func addShot() {
        guard isLoggedIn, let pid = currentProject?.id,
              let index = projects.firstIndex(where: { $0.id == pid }) else { return }
        projects[index].shots.append(StoryboardShot(durationSec: 15, sceneDescription: "", visualDescription: ""))
        saveProjects()
    }

    func deleteShot(_ shot: StoryboardShot) {
        guard isLoggedIn, let pid = currentProject?.id,
              let index = projects.firstIndex(where: { $0.id == pid }) else { return }
        projects[index].shots.removeAll(where: { $0.id == shot.id })
        saveProjects()
    }

    func regenerateCharacters() {
        guard isLoggedIn else {
            showToast("游客模式：请先登录")
            return
        }
        guard let current = currentProject else { return }
        let script = current.segments.sorted(by: { $0.startSec < $1.startSec }).map { $0.content }.joined(separator: "\n\n")
        guard !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showToast("当前项目还没有剧本内容")
            return
        }
        ensureAgentGreeting()
        agentMessages.append(AgentMessage(role: "assistant", content: "正在从剧本提取角色…", streaming: true))
        let assistantID = agentMessages.last?.id
        let chars = ScriptAnalyzer.extractCharacters(script)
        if let index = projects.firstIndex(where: { $0.id == current.id }) {
            projects[index].characters = chars
            projects[index].updatedAt = Date()
            saveProjects()
        }
        if let id = assistantID, let mIndex = agentMessages.firstIndex(where: { $0.id == id }) {
            agentMessages[mIndex].content = "已从当前剧本提取 \(chars.count) 个角色" + (chars.isEmpty ? "。" : "：\(chars.map { $0.name }.joined(separator: "、"))")
            agentMessages[mIndex].streaming = false
        }
        showToast("角色已更新（\(chars.count) 个）")
    }

    func regenerateStoryboard() {
        guard isLoggedIn else {
            showToast("游客模式：请先登录")
            return
        }
        guard let current = currentProject else { return }
        let script = current.segments.sorted(by: { $0.startSec < $1.startSec }).map { $0.content }.joined(separator: "\n\n")
        guard !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showToast("当前项目还没有剧本内容")
            return
        }
        ensureAgentGreeting()
        let shots = ScriptAnalyzer.buildStoryboard(script)
        if let index = projects.firstIndex(where: { $0.id == current.id }) {
            projects[index].shots = shots
            projects[index].updatedAt = Date()
            saveProjects()
        }
        agentMessages.append(AgentMessage(role: "assistant", content: "已根据当前剧本拆出 \(shots.count) 条分镜，可在「分镜」页查看和编辑。"))
        showToast("分镜已更新（\(shots.count) 条）")
        scheduleAutoGitRuleLoop(projectId: current.id)
    }

    func importTxt(fileName: String, text: String) {
        guard isLoggedIn else {
            showToast("游客模式：请先登录后导入")
            return
        }
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            showToast("TXT 文件内容为空")
            return
        }
        let baseName = (fileName as NSString).deletingPathExtension
        let cleanName = baseName.isEmpty ? "导入剧本" : baseName
        let id = createProject(name: cleanName, select: true)
        if let index = projects.firstIndex(where: { $0.id == id }) {
            let parsed = ScriptAnalyzer.parseSegments(cleaned)
            projects[index].segments = parsed.isEmpty ? [ScriptSegment(startSec: 0, endSec: 45, content: cleaned)] : parsed
            projects[index].characters = ScriptAnalyzer.extractCharacters(cleaned)
            projects[index].shots = ScriptAnalyzer.buildStoryboard(cleaned)
            projects[index].updatedAt = Date()
            saveProjects()
        }
        videoURL = nil
        videoStatus = ""
        showToast("已导入 TXT 并生成项目：\(cleanName)")
        scheduleAutoGitRuleLoop(projectId: id)
    }

    private func ensureAgentGreeting() {
        if !agentMessages.isEmpty { return }
        agentMessages = [
            AgentMessage(
                role: "assistant",
                content: "我是短剧总导演 Agent。你只需要给一个想法，剩下的交给我一步步拆成能直接拍的剧本。\n\n【输入怎么写】主角是谁 + 遇到什么困境 + 最想要的反转或爽点。\n例：现代医生穿成冷宫弃妃，太后寿宴上有人窒息，太医不敢碰凤体，她冒险施救并赌命翻案。\n\n【接下来会发生什么】我会先根据你的想法给出 3 个短剧样式/故事方向（含题材、核心设定、主角、主要矛盾、开头钩子和结局）；你可以选①、点「①+②混搭」、点「↻ 换一批」再发散或自己写；选定后我再写核心设定、分集大纲和第 1 集。\n\n过程中随时可以：直接输入新想法重开、修改风格、点「你来定」，或按方块按钮停止生成。"
            )
        ]
    }

    private func resetDirectorState(idea: String = "", style: String = PromptLibrary.defaultStyle, total: Int = PromptLibrary.defaultTotalSeconds) {
        activeDirectorTaskToken += 1
        clearDirectorTaskProgress()
        directorIdea = idea
        directorStyle = style
        directorTotal = total
        directorAnswers = [:]
        directorBible = nil
        directorOutline = ""
        directorScript = ""
        directorStage = "idle"
        directorEpisode = 1
        directorEpisodesMap = [:]
        directorLastGenreOptions = []
        directorRetryAction = nil
        pendingTaskSuccessTitle = ""
        directorChoice = nil
        directorProgress = ""
        autoScriptCheck = nil
        directorActiveTimeline = -1
        refreshDirectorTimeline()
    }

    func resetAgentConversation() {
        if isStreaming { return }
        agentMessages = []
        resetDirectorState()
        ensureAgentGreeting()
        directorActiveTimeline = -1
        loadIdeaSuggestions(style: PromptLibrary.defaultStyle, force: true)
        showToast("已重来，Agent 对话已重置")
    }

    private func setAgentMessage(_ id: UUID, _ content: String, streaming: Bool = false) {
        if let idx = agentMessages.firstIndex(where: { $0.id == id }) {
            agentMessages[idx].content = content
            agentMessages[idx].streaming = streaming
        }
    }

    private func appendAgentFile(_ title: String, _ meta: String, _ content: String, open: Bool = false, actions: Bool = false) {
        let target = title.trimmingCharacters(in: .whitespacesAndNewlines)
        agentMessages.removeAll { ($0.fileTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines) == target }
        agentMessages.append(AgentMessage(role: "assistant", content: content, fileTitle: title, fileMeta: meta, fileOpen: open, fileActions: actions))
    }

    private func directorStateJson() -> [String: Any] {
        [
            "idea": directorIdea,
            "style": directorStyle,
            "total_seconds": directorTotal,
            "answers": directorAnswers,
            "questions": [[String: Any]](),
            "has_bible": directorBible != nil,
            "has_outline": !directorOutline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            "episode_count": directorEpisodesMap.count,
            "last_episode_tail": String(directorScript.suffix(600))
        ]
    }

    private func directorAgentRequest(_ message: String) async throws -> [String: Any] {
        let payload: [String: Any] = [
            "task": "novel_chat",
            "mode": "director_agent",
            "style": directorStyle,
            "message": message,
            "state": directorStateJson(),
            "total_seconds": directorTotal,
            "show_thinking": false
        ]
        let res = try await voiceApi.promoWait(payload: payload)
        let data = (res["data"] as? [String: Any]) ?? res
        if let err = data["error"] as? String, !err.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw VoiceApiError(err)
        }
        return data
    }

    private func directorAssistantRequest(_ instruction: String) async throws -> String {
        let payload: [String: Any] = [
            "task": "novel_chat",
            "mode": "assistant",
            "style": directorStyle,
            "document": "",
            "instruction": instruction,
            "messages": [["role": "user", "content": directorIdea]],
            "seg": 15,
            "total_seconds": directorTotal,
            "show_thinking": false
        ]
        let res = try await voiceApi.promoWait(payload: payload)
        let data = (res["data"] as? [String: Any]) ?? res
        if let err = data["error"] as? String, !err.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw VoiceApiError(err)
        }
        let reply = ((data["reply"] as? String) ?? (res["reply"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reply.isEmpty else { throw VoiceApiError("AI 没有返回内容") }
        return reply
    }

    private func refreshDirectorTimeline() {
        let answerKeys = ["market", "audience", "lead", "genre"]
        let answerCount = answerKeys.filter { !(directorAnswers[$0] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
        let answersReady = answerCount >= 3 && answerCount == answerKeys.count
        let hasProgress = directorStage != "idle" || !directorIdea.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !directorAnswers.isEmpty || directorBible != nil || !directorOutline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !directorScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !directorEpisodesMap.isEmpty
        if !hasProgress {
            directorTimeline = []
        } else {
            directorTimeline = [
                DirectorTimelineStep(label: "定基调", done: answersReady, running: directorStage == "questions"),
                DirectorTimelineStep(label: "核心设定选项", done: directorBible != nil, running: directorStage == "bible" || directorStage == "bible_choice"),
                DirectorTimelineStep(label: "分集大纲选项", done: !directorOutline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, running: directorStage == "outline" || directorStage == "outline_choice"),
                DirectorTimelineStep(label: "写第 \(directorEpisode) 集", done: !directorScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, running: directorStage == "writing"),
                DirectorTimelineStep(label: "交付", done: false, running: directorStage == "summary")
            ]
        }
        directorEpisodes = directorEpisodesMap.keys.sorted().map { DirectorEpisode(no: $0, text: directorEpisodesMap[$0] ?? "") }
    }

    private func startDirectorTaskProgress(_ title: String, token: Int) {
        guard token == activeDirectorTaskToken else { return }
        directorTaskTickerTask?.cancel()
        directorTaskHideTask?.cancel()
        directorTaskStartedAt = Date()
        directorTask = DirectorTaskState(visible: true, status: "running", title: title.isEmpty ? "正在处理…" : title, message: "正在请求云端模型，通常需要 10–40 秒，请不要关闭页面。", elapsedSec: 0, progress: 0.08, canRetry: false)
        directorTaskTickerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard let self = self else { break }
                if token != self.activeDirectorTaskToken { break }
                let cur = self.directorTask
                if cur.status != "running" { break }
                let sec = max(0, Int(Date().timeIntervalSince(self.directorTaskStartedAt ?? Date())))
                let next = min(0.90, cur.progress + max(0.006, (0.90 - cur.progress) * 0.045))
                let msg = sec >= 15 ? "模型还在生成，请再稍等一会儿；完成后会显示成功，失败会显示原因和重试按钮。" : cur.message
                self.directorTask = DirectorTaskState(visible: true, status: "running", title: cur.title, message: msg, elapsedSec: sec, progress: next, canRetry: false)
            }
        }
    }

    private func succeedDirectorTaskProgress(_ text: String, token: Int) {
        guard token == activeDirectorTaskToken else { return }
        directorTaskTickerTask?.cancel()
        directorTaskHideTask?.cancel()
        let sec = max(0, Int(Date().timeIntervalSince(directorTaskStartedAt ?? Date())))
        directorTask = DirectorTaskState(visible: true, status: "success", title: "✓ " + (text.isEmpty ? "生成成功" : text), message: "已完成" + (sec > 0 ? "，共等待 \(sec) 秒。" : "。"), elapsedSec: sec, progress: 1.0, canRetry: false)
        AijuFeedback.shared.success()
        directorTaskHideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard let self = self else { return }
            if token == self.activeDirectorTaskToken && self.directorTask.status == "success" {
                self.directorTask.visible = false
            }
        }
    }

    private func failDirectorTaskProgress(_ message: String, token: Int) {
        guard token == activeDirectorTaskToken else { return }
        directorTaskTickerTask?.cancel()
        directorTaskHideTask?.cancel()
        let sec = max(0, Int(Date().timeIntervalSince(directorTaskStartedAt ?? Date())))
        directorTask = DirectorTaskState(visible: true, status: "fail", title: "✗ 生成失败", message: message.isEmpty ? "请求失败，请重试" : message, elapsedSec: sec, progress: 1.0, canRetry: directorRetryAction != nil)
        AijuFeedback.shared.failure()
    }

    private func stopDirectorTaskProgress(token: Int) {
        guard token == activeDirectorTaskToken else { return }
        directorTaskTickerTask?.cancel()
        directorTaskHideTask?.cancel()
        let sec = max(0, Int(Date().timeIntervalSince(directorTaskStartedAt ?? Date())))
        directorTask = DirectorTaskState(visible: true, status: "stopped", title: "■ 已停止当前生成", message: "已停止，可重新发送。", elapsedSec: sec, progress: 1.0, canRetry: false)
        directorTaskHideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard let self = self else { return }
            if token == self.activeDirectorTaskToken && self.directorTask.status == "stopped" {
                self.directorTask.visible = false
            }
        }
    }

    private func clearDirectorTaskProgress() {
        directorTaskTickerTask?.cancel(); directorTaskTickerTask = nil
        directorTaskHideTask?.cancel(); directorTaskHideTask = nil
        directorTask = DirectorTaskState()
    }

    func retryDirectorTask() {
        guard !isStreaming else { return }
        directorRetryAction?()
    }

    private func launchDirectorTask(progress: String, successTitle: String = "处理完成", retry: (() -> Void)? = nil, _ work: @escaping () async throws -> Void) {
        streamTask?.cancel()
        activeDirectorTaskToken += 1
        let token = activeDirectorTaskToken
        directorRetryAction = retry
        pendingTaskSuccessTitle = successTitle
        isStreaming = true
        directorProgress = progress
        startDirectorTaskProgress(progress, token: token)
        streamTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                try await work()
                let title = self.pendingTaskSuccessTitle.isEmpty ? successTitle : self.pendingTaskSuccessTitle
                self.succeedDirectorTaskProgress(title, token: token)
            } catch is CancellationError {
                if token == self.activeDirectorTaskToken {
                    self.stopDirectorTaskProgress(token: token)
                    self.agentMessages.append(AgentMessage(role: "assistant", content: "已停止生成，可以调整想法后重新发送。"))
                    self.showToast("已停止生成")
                }
            } catch {
                if token == self.activeDirectorTaskToken {
                    let msg = (error as? VoiceApiError)?.message ?? error.localizedDescription
                    self.failDirectorTaskProgress(msg, token: token)
                    self.agentMessages.append(AgentMessage(role: "assistant", content: "请求失败：\(msg)"))
                    self.showToast("Agent 请求失败：\(msg)")
                }
            }
            if token == self.activeDirectorTaskToken {
                self.isStreaming = false
                self.directorProgress = ""
                self.streamTask = nil
            }
        }
    }

    private func runDirectorAgentTurn(_ message: String, progress: String) {
        launchDirectorTask(progress: progress, retry: { [weak self] in
            self?.runDirectorAgentTurn(message, progress: progress)
        }) { [weak self] in
            guard let self = self else { return }
            let data = try await self.directorAgentRequest(message)
            try await self.handleDirectorAgentData(data)
        }
    }

    private func isDirectorContinuationCommand(_ text: String) -> Bool {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return false }
        let p1 = "^(继续|继续写|继续生成|续集|续写|接着写|接着|下一集|下一话|下一段|再来一集|再写一集|写下一集|生成下一集|重写第\\s*[0-9一二三四五六七八九十两]{1,3}\\s*集|修改第\\s*[0-9一二三四五六七八九十两]{1,3}\\s*集|第\\s*[0-9一二三四五六七八九十两]{1,3}\\s*集|写第\\s*[0-9一二三四五六七八九十两]{1,3}\\s*集|生成第\\s*[0-9一二三四五六七八九十两]{1,3}\\s*集)"
        let p2 = "(继续写|续写|接着写|下一集|下一话|续集|写第\\s*[0-9一二三四五六七八九十两]{1,3}\\s*集|生成第\\s*[0-9一二三四五六七八九十两]{1,3}\\s*集)"
        return s.range(of: p1, options: .regularExpression) != nil || s.range(of: p2, options: .regularExpression) != nil
    }

    func submitPrompt(prompt: String, style: String, totalSeconds: Int) {
        guard isLoggedIn else {
            showToast("游客模式：请先登录解锁完整功能")
            return
        }
        guard !isStreaming else { return }
        let clean = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            showToast("请先输入创作需求")
            return
        }
        let styleName = style.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? PromptLibrary.defaultStyle : style
        let total = PromptLibrary.durations.contains(totalSeconds) ? totalSeconds : PromptLibrary.defaultTotalSeconds
        ensureAgentGreeting()
        if !directorOutline.isEmpty, directorChoice?.stage == "write_confirm",
           clean.range(of: "^(按大纲)?写第?\\s*1\\s*集$|^写第1集$|^开始写第1集$", options: .regularExpression) != nil {
            startDirectorEpisodeWrite(clean)
            return
        }
        if !directorOutline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && isDirectorContinuationCommand(clean) {
            _ = clean
            let lastNo = directorEpisodesMap.keys.max() ?? directorEpisode
            if clean.contains("重写") || clean.contains("修改") {
                if let r = clean.range(of: "第\\s*([0-9一二三四五六七八九十两]{1,3})\\s*集", options: .regularExpression) {
                    let seg = String(clean[r]).replacingOccurrences(of: "第", with: "").replacingOccurrences(of: "集", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                    directorEpisode = max(1, Int(seg) ?? directorEpisode)
                }
            } else if !directorEpisodesMap.isEmpty {
                directorEpisode = lastNo
            }
            directorChoice = nil
            directorStage = directorEpisodesMap.isEmpty && !clean.contains("写") ? "outline" : "writing"
            refreshDirectorTimeline()
            agentMessages.append(AgentMessage(role: "user", content: clean))
            runDirectorAgentTurn(clean, progress: "导演正在理解你的想法，重新思考下一步…")
            return
        }
        resetDirectorState(idea: clean, style: styleName, total: total)
        directorStage = "questions"
        refreshDirectorTimeline()
        agentMessages.append(AgentMessage(role: "user", content: clean))
        runDirectorAgentTurn(clean, progress: "导演正在理解你的想法，准备生成 3 个短剧样式/故事方向…")
    }

    private func handleDirectorAgentData(_ data: [String: Any]) async throws {
        if let ans = data["answers"] as? [String: Any] {
            for (k, v) in ans {
                let s = String(describing: v).trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty && s != "<null>" { directorAnswers[k] = s }
            }
        } else if let ans = data["answers"] as? [String: String] {
            for (k, v) in ans where !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                directorAnswers[k] = v.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        let reply = ((data["reply"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !reply.isEmpty { agentMessages.append(AgentMessage(role: "assistant", content: reply)) }
        let action = (data["action"] as? String ?? "reply").trimmingCharacters(in: .whitespacesAndNewlines)
        switch action {
        case "ask":
            let q = data["question"] as? [String: Any]
            let key = ((data["question_key"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? (q?["key"] as? String) ?? "genre"
            if let choice = parseGenreChoice(q, key: key) {
                directorChoice = choice
                if key == "genre" { directorLastGenreOptions = choice.options.map { $0.raw.isEmpty ? $0.title : $0.raw } }
            } else if reply.isEmpty {
                agentMessages.append(AgentMessage(role: "assistant", content: "请继续回答导演的问题。"))
            }
            directorStage = "questions"
            pendingTaskSuccessTitle = "定基调问题已生成"
            refreshDirectorTimeline()
        case "generate_bible":
            try await requestBibleOptions(refresh: false)
        case "generate_outline":
            try await requestOutlineOptions(refresh: false)
        case "write_episode":
            let ep = max(1, (data["episode"] as? Int) ?? 1)
            try await writeDirectorEpisode(ep: ep)
        default:
            directorChoice = nil
            pendingTaskSuccessTitle = "处理完成"
            if reply.isEmpty { agentMessages.append(AgentMessage(role: "assistant", content: "收到。")) }
            if !directorEpisodesMap.isEmpty {
                showDirectorNextEpisodeCard()
            } else if !directorOutline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                showDirectorWriteConfirm()
            }
            refreshDirectorTimeline()
        }
    }

    private func parseGenreChoice(_ q: [String: Any]?, key: String = "genre") -> DirectorChoiceState? {
        guard let q = q else { return nil }
        var arr: [Any] = []
        if let a = q["options"] as? [Any] { arr = a } else if let a = q["options"] as? [String] { arr = a }
        var opts: [DirectorChoiceOption] = []
        for (i, item) in arr.enumerated() {
            let raw = String(describing: item).trimmingCharacters(in: .whitespacesAndNewlines)
            if raw.isEmpty { continue }
            if key != "genre" {
                opts.append(DirectorChoiceOption(index: i, title: raw, fields: [], raw: raw))
                continue
            }
            let parts = raw.components(separatedBy: CharacterSet(charactersIn: "｜|")).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            var fields: [[String]] = []
            var title = ""
            for p in parts {
                if let r = p.range(of: "：") ?? p.range(of: ":") {
                    let k = String(p[..<r.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                    let v = String(p[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if k == "方向名" && title.isEmpty { title = v }
                    if !v.isEmpty { fields.append([k, v]) }
                }
            }
            if title.isEmpty { title = fields.first?.last ?? String(raw.prefix(24)) }
            opts.append(DirectorChoiceOption(index: i, title: title, fields: fields, raw: raw))
        }
        if opts.isEmpty { return nil }
        let recRaw = (q["recommended"] as? Int) ?? Int(String(describing: q["recommended"] ?? 0)) ?? 0
        let rec = max(0, min(opts.count - 1, recRaw))
        let label = (q["label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return DirectorChoiceState(
            stage: key,
            title: label.isEmpty ? (key == "genre" ? "生成样式" : key) : label,
            question: (q["question"] as? String) ?? "你想生成哪种样式的短剧？",
            options: opts,
            recommended: rec,
            reason: (q["reason"] as? String) ?? ""
        )
    }

    private func extractJsonValue(_ raw: String) -> Any? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("```") {
            s = s.replacingOccurrences(of: "^```[a-zA-Z]*\\s*", with: "", options: .regularExpression)
            s = s.replacingOccurrences(of: "\\s*```$", with: "", options: .regularExpression)
            s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let data = s.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: data) {
            return obj
        }
        let chars = Array(s)
        guard let start = chars.firstIndex(where: { $0 == "{" || $0 == "[" }) else { return nil }
        let closing: Character = chars[start] == "{" ? "}" : "]"
        guard let end = chars.lastIndex(of: closing), end > start else { return nil }
        let sub = String(chars[start...end])
        if let data = sub.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: data) {
            return obj
        }
        return nil
    }

    private func parseBibleOptions(_ reply: String) -> (options: [DirectorChoiceOption], recommended: Int, reason: String)? {
        guard let data = extractJsonValue(reply) else { return nil }
        let arr: [Any]
        if let a = data as? [Any] { arr = a }
        else if let d = data as? [String: Any], let a = d["options"] as? [Any] { arr = a }
        else { return nil }
        var list: [DirectorChoiceOption] = []
        for (i, item) in arr.enumerated() {
            guard let o = item as? [String: Any] else { continue }
            let rawTitle = ((o["title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let title = rawTitle.isEmpty ? "核心设定 \(i + 1)" : rawTitle
            var fields: [[String]] = []
            for (label, key) in [("主角", "protagonist"), ("反派", "antagonist"), ("背景", "background"), ("记忆点", "memory_point"), ("调性", "tone")] {
                let v = ((o[key] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !v.isEmpty { fields.append([label, v]) }
            }
            if let chars = o["characters"] as? [[String: Any]] {
                let names = chars.compactMap { ($0["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                if !names.isEmpty { fields.append(["人物", names.joined(separator: "、")]) }
            }
            if let rules = o["rules"] as? [Any] {
                let rs = rules.map { String(describing: $0).trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                if !rs.isEmpty { fields.append(["守则", rs.joined(separator: "；")]) }
            }
            list.append(DirectorChoiceOption(index: i, title: title, fields: fields, raw: title, json: o))
        }
        if list.isEmpty { return nil }
        let d = data as? [String: Any]
        let recRaw = (d?["recommended"] as? Int) ?? 0
        let rec = max(0, min(list.count - 1, recRaw))
        return (list, rec, (d?["reason"] as? String) ?? "")
    }

    private func parseOutlineOptions(_ reply: String) -> (options: [DirectorChoiceOption], recommended: Int, reason: String)? {
        guard let data = extractJsonValue(reply) else { return nil }
        let arr: [Any]
        if let a = data as? [Any] { arr = a }
        else if let d = data as? [String: Any], let a = d["options"] as? [Any] { arr = a }
        else { return nil }
        var list: [DirectorChoiceOption] = []
        for (i, item) in arr.enumerated() {
            guard let o = item as? [String: Any] else { continue }
            let outline = ((o["outline"] as? String) ?? (o["text"] as? String) ?? (o["content"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if outline.isEmpty { continue }
            let rawTitle = ((o["title"] as? String) ?? (o["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let title = rawTitle.isEmpty ? "大纲方向 \(i + 1)" : rawTitle
            list.append(DirectorChoiceOption(index: i, title: title, fields: [["分集大纲", outline]], raw: title, outline: outline))
        }
        if list.isEmpty { return nil }
        let d = data as? [String: Any]
        let recRaw = (d?["recommended"] as? Int) ?? 0
        let rec = max(0, min(list.count - 1, recRaw))
        return (list, rec, (d?["reason"] as? String) ?? "")
    }

    private func formatDirectorBible() -> String {
        guard let b = directorBible else { return "" }
        var lines: [String] = []
        for (label, key) in [("标题", "title"), ("市场", "market"), ("受众", "audience"), ("题材", "genre"), ("主角", "protagonist"), ("背景", "background"), ("反派", "antagonist"), ("记忆点", "memory_point"), ("调性", "tone")] {
            let v = ((b[key] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty { lines.append("\(label)：\(v)") }
        }
        if let rules = b["rules"] as? [Any] {
            let rs = rules.map { String(describing: $0).trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if !rs.isEmpty { lines.append("守则：\(rs.joined(separator: "；"))") }
        }
        if let chars = b["characters"] as? [[String: Any]], !chars.isEmpty {
            lines.append("【人物锁定表】")
            for (i, c) in chars.enumerated() {
                let name = ((c["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let bits: [String] = [
                    ("role", "定位"), ("gender_age", "性别年龄"), ("identity", "身份"), ("appearance", "固定外貌"), ("outfit", "固定服装"), ("voice", "声音"), ("relationship", "关系")
                ].compactMap { pair in
                    let (key, label) = pair
                    let v = ((c[key] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    return v.isEmpty ? nil : "\(label)：\(v)"
                }
                lines.append("\(i + 1). \(name)\(bits.isEmpty ? "" : "｜" + bits.joined(separator: "；"))")
            }
        }
        return lines.joined(separator: "\n")
    }

    private func rulesText() -> String {
        guard let rules = directorBible?["rules"] as? [Any] else { return "（未返回守则）" }
        let rs = rules.map { String(describing: $0).trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if rs.isEmpty { return "（未返回守则）" }
        return rs.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
    }

    private func buildBibleInstruction(refreshInfo: String = "") -> String {
        let answerText = [("market", "市场"), ("audience", "受众"), ("lead", "主角人设"), ("genre", "题材类型")].compactMap { pair -> String? in
            let (key, label) = pair
            let v = (directorAnswers[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return v.isEmpty ? nil : "\(label)：\(v)"
        }.joined(separator: "\n")
        var lines: [String] = []
        lines.append("你是爱剧AI短剧导演，只输出合法 JSON，不要 markdown 或解释。")
        lines.append("【用户想法】\n\(directorIdea)")
        lines.append("【已确认】\n\(answerText)")
        lines.append("【当前风格】\(directorStyle)")
        lines.append("请生成 3 个差异明显的核心设定选项：主角身份、核心矛盾、反派压力、主场景和记忆点必须有实质差异；每个选项都要紧扣用户想法、当前风格和已确认方向。")
        lines.append("每个选项最多 5 条项目守则，背景/反派各不超过100字；memory_point 必须是可拍的反转/打脸结果；人物表写清主角、反派和重要配角。")
        lines.append("只输出 JSON：{\"recommended\":0,\"reason\":\"推荐理由（不超过80字）\",\"options\":[{\"title\":\"\",\"market\":\"\",\"audience\":\"\",\"genre\":\"\",\"protagonist\":\"\",\"background\":\"\",\"antagonist\":\"\",\"memory_point\":\"\",\"tone\":\"\",\"rules\":[\"...\"],\"characters\":[{\"name\":\"\",\"role\":\"\",\"gender_age\":\"\",\"identity\":\"\",\"appearance\":\"\",\"outfit\":\"\",\"voice\":\"\",\"relationship\":\"\"}],\"episode_title\":\"\"}]}")
        lines.append("单集时长：\(directorTotal) 秒")
        if !refreshInfo.isEmpty {
            lines.append("【换一批】上一批核心设定方向：\(refreshInfo)。请重新生成3个与上一批差异明显的新方向，仍然只输出同一 JSON 格式。")
        }
        return lines.joined(separator: "\n")
    }

    private func buildOutlineInstruction(refreshInfo: String = "") -> String {
        var lines: [String] = []
        lines.append("你是爱剧AI短剧导演，只输出合法 JSON，不要 markdown 或解释。")
        lines.append("【核心设定】\n\(formatDirectorBible())")
        lines.append("【用户想法】\n\(directorIdea)")
        lines.append("【当前风格】\(directorStyle)")
        lines.append("请生成 3 个差异明显的分集大纲选项：核心事件、反派策略、反转/爽点、结尾钩子和人物关系走向必须明显不同。")
        lines.append("每个选项的 outline 字段从第1集写到第6集，每集一行，格式：第N集：核心事件（谁要什么+谁阻拦+本集压/放/压放功能）｜压迫升级：...｜反转/爽点：...｜结尾钩子（注明钩子类型+切断画面）：...；单份大纲控制在700字内。")
        lines.append("只输出 JSON：{\"recommended\":0,\"reason\":\"推荐理由（不超过80字）\",\"options\":[{\"title\":\"大纲方向名\",\"outline\":\"完整分集大纲文本，每集一行\"}]}")
        if !refreshInfo.isEmpty {
            lines.append("【换一批】上一批分集大纲方向：\(refreshInfo)。请重新生成3个与上一批差异明显的新大纲，仍然只输出同一 JSON 格式。")
        }
        return lines.joined(separator: "\n")
    }

    private func buildEpisodeInstruction(ep: Int = 1) -> String {
        let total = max(45, min(270, directorTotal))
        let nSeg = max(1, Int(round(Double(total) / 45.0)))
        let minChars = max(300, Int(round(Double(total) * 7.0)))
        var lines: [String] = []
        lines.append("你是爱剧AI短剧导演，只输出正文，不要解释，不要 markdown。")
        lines.append("【核心设定】\n\(formatDirectorBible())")
        lines.append("【分集大纲】\n\(directorOutline)")
        lines.append("【用户想法】\n\(directorIdea)")
        lines.append("【当前风格】\(directorStyle)")
        lines.append("写第 \(ep) 集。只输出正文，段头必须写【第N段｜45秒】，台词写成 角色名：<d>[Chinese] 台词</d>。")
        lines.append("本集总时长 \(total) 秒，每段45秒，必须且只能写正好 \(nSeg) 段：" + (1...nSeg).map { "【第\($0)段｜45秒】" }.joined())
        lines.append("每段只能出现1个说话人，由同一人连续说4-8句，总字数70-130字，每句不超过22字；其他角色只写动作/表情反应，绝不写台词。")
        lines.append("每段写完整事件链：目标→阻碍→策略/反转→可见结果→更强钩子；动作、道具、走位、表情反应和结果写清楚；对白与动作比例接近1:1；整集正文不少于 \(minChars) 字。")
        lines.append("人物姓名、性别年龄、身份、固定服装发型和声音严格按核心设定人物锁定表执行；禁止旁白、心理活动、字幕、可读长文字、Markdown 和制作术语。")
        lines.append("结尾停在大纲指定的钩子画面；发现格式或人物问题先在内部改好再输出，不输出自检过程。")
        if ep > 1 {
            let prev = directorEpisodesMap[ep - 1] ?? directorScript
            if !prev.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append("【上一集结尾】")
                lines.append(String(prev.suffix(1200)))
            }
        }
        return lines.joined(separator: "\n")
    }

    private func requestBibleOptions(refresh: Bool) async throws {
        let refreshInfo = refresh ? (directorChoice?.options.map { o in
            [o.title, (o.json?["protagonist"] as? String) ?? "", (o.json?["antagonist"] as? String) ?? ""].filter { !$0.isEmpty }.joined(separator: "：")
        }.joined(separator: "；") ?? "") : ""
        directorStage = "bible"
        refreshDirectorTimeline()
        directorProgress = "正在生成 3 个核心设定选项…"
        let reply = try await directorAssistantRequest(buildBibleInstruction(refreshInfo: String(refreshInfo.prefix(500))))
        guard let parsed = parseBibleOptions(reply) else { throw VoiceApiError("导演没有返回可用的核心设定选项") }
        directorChoice = DirectorChoiceState(stage: "bible", title: "核心设定选项（3 选 1）", question: "请选择一个核心设定方向，选定后继续生成分集大纲选项。", options: parsed.options, recommended: parsed.recommended, reason: parsed.reason)
        directorStage = "bible_choice"
        pendingTaskSuccessTitle = refresh ? "已换一批核心设定选项" : "已生成 \(parsed.options.count) 个核心设定选项"
        refreshDirectorTimeline()
    }

    private func requestOutlineOptions(refresh: Bool) async throws {
        let refreshInfo = refresh ? (directorChoice?.options.map { "\($0.title)：\(String($0.outline.prefix(80)))" }.joined(separator: "；") ?? "") : ""
        directorStage = "outline"
        refreshDirectorTimeline()
        directorProgress = "正在生成 3 个分集大纲选项…"
        let reply = try await directorAssistantRequest(buildOutlineInstruction(refreshInfo: String(refreshInfo.prefix(600))))
        guard let parsed = parseOutlineOptions(reply) else { throw VoiceApiError("导演没有返回可用的分集大纲选项") }
        directorChoice = DirectorChoiceState(stage: "outline", title: "分集大纲选项（3 选 1）", question: "请选择一个分集大纲方向，选定后继续写第 1 集。", options: parsed.options, recommended: parsed.recommended, reason: parsed.reason)
        directorStage = "outline_choice"
        pendingTaskSuccessTitle = refresh ? "已换一批分集大纲选项" : "已生成 \(parsed.options.count) 个分集大纲选项"
        refreshDirectorTimeline()
    }

    private func directorCharacters(reply: String) -> [CharacterProfile] {
        var out: [CharacterProfile] = []
        if let chars = directorBible?["characters"] as? [[String: Any]] {
            for c in chars {
                let name = ((c["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if name.isEmpty { continue }
                let persona = [c["role"] as? String, c["gender_age"] as? String, c["identity"] as? String, c["voice"] as? String, c["relationship"] as? String]
                    .compactMap { ($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: "；")
                let look = [c["appearance"] as? String, c["outfit"] as? String]
                    .compactMap { ($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: "；")
                out.append(CharacterProfile(name: name, persona: persona, appearance: look))
            }
        }
        return out.isEmpty ? ScriptAnalyzer.extractCharacters(reply) : out
    }

    private func buildRepairInstruction(issues: [String], reply: String, ep: Int) -> String {
        var lines: [String] = []
        lines.append("你是爱剧AI短剧导演，请只修复下面正文中的硬规则问题，其他剧情、人物、台词尽量保持不变。只输出修改后的完整第\(ep)集正文，不要解释，不要 markdown。")
        lines.append("【需要修复的问题】\n" + issues.prefix(20).map { "- \($0)" }.joined(separator: "\n"))
        lines.append("【输出格式】段头【第N段｜45秒】，台词写成 角色名：<d>[Chinese] 台词</d>；每段只能1个说话人、4-8句、总字数70-130字、每句不超过22字；每段写完整动作/道具/表情反应，结尾停在大纲指定钩子。")
        lines.append("【上一版正文】\n" + String(reply.prefix(12000)))
        return lines.joined(separator: "\n")
    }

    private func repairEpisodeHardRules(reply: String, names: [String], ep: Int) async -> String {
        var best = reply
        var bestIssues = ScriptCheckEngine.check(script: reply, characterNames: names).hard
        if bestIssues.isEmpty { return best }
        for round in 1...3 {
            if bestIssues.isEmpty { break }
            directorProgress = "检测到文稿格式/一致性问题，正在自动修复（\(round)/3）…"
            guard let fixed = try? await directorAssistantRequest(buildRepairInstruction(issues: bestIssues, reply: best, ep: ep)), !fixed.isEmpty else { break }
            let newIssues = ScriptCheckEngine.check(script: fixed, characterNames: names).hard
            if newIssues.count < bestIssues.count {
                best = fixed
                bestIssues = newIssues
            } else {
                break
            }
        }
        return best
    }

    private func writeDirectorEpisode(ep: Int) async throws {
        directorChoice = nil
        directorEpisode = ep
        directorStage = "writing"
        refreshDirectorTimeline()
        directorProgress = "正在写第 \(ep) 集…"
        var reply = try await directorAssistantRequest(buildEpisodeInstruction(ep: ep))
        if reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw VoiceApiError("模型没有返回第 \(ep) 集正文")
        }
        var chars = directorCharacters(reply: reply)
        reply = await repairEpisodeHardRules(reply: reply, names: chars.map { $0.name }, ep: ep)
        if chars.isEmpty { chars = directorCharacters(reply: reply) }
        let segments = ScriptAnalyzer.parseSegments(reply)
        let looksLikeScript = reply.contains("【第") || reply.contains("<d>") || segments.count >= 2
        directorScript = reply
        directorEpisodesMap[ep] = reply
        if let last = directorEpisodesMap.keys.max() { directorEpisode = last }
        if looksLikeScript && !segments.isEmpty {
            var pid = currentProject?.id
            if pid == nil || currentProject?.isDemo == true {
                let title = ((directorBible?["episode_title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let shortName = String((title.isEmpty ? directorIdea : title).prefix(12))
                pid = createProject(name: shortName.isEmpty ? "AI短剧" : shortName, select: true)
            }
            if let targetID = pid, let index = projects.firstIndex(where: { $0.id == targetID }) {
                projects[index].segments = segments
                projects[index].characters = chars
                projects[index].shots = ScriptAnalyzer.buildStoryboard(reply)
                projects[index].updatedAt = Date()
                saveProjects()
                let report = ScriptCheckEngine.check(script: reply, characterNames: chars.map { $0.name })
                var lines: [String] = []
                let count = report.hard.count + report.issues.count
                lines.append(count == 0 ? "✓ 剧本检查通过：0 条问题（\(report.segments) 段 · \(report.dialogues) 句台词）" : "剧本检查发现 \(count) 条问题（\(report.segments) 段 · \(report.dialogues) 句台词）")
                if !report.hard.isEmpty {
                    lines.append("【硬规则问题 \(report.hard.count) 条】")
                    lines.append(contentsOf: report.hard.map { "· \($0)" })
                }
                if !report.issues.isEmpty {
                    lines.append("【GitHub 剧本问题 \(report.issues.count) 条】")
                    lines.append(contentsOf: report.issues.map { "· \($0)" })
                }
                if !report.warnings.isEmpty {
                    lines.append("【提醒 / 风险提示 \(report.warnings.count) 条】")
                    lines.append(contentsOf: report.warnings.map { "· \($0)" })
                }
                autoScriptCheck = lines
                scheduleAutoGitRuleLoop(projectId: targetID)
            }
            showToast("自动剧本检查完成")
        } else {
            showToast("第 \(ep) 集已生成")
        }
        directorStage = "episode"
        pendingTaskSuccessTitle = "第 \(ep) 集已生成"
        appendAgentFile("新剧定稿/第\(ep)集.md", "已生成", reply, open: true, actions: true)
        refreshDirectorTimeline()
        showDirectorNextEpisodeCard()
    }

    private func showDirectorWriteConfirm() {
        directorChoice = DirectorChoiceState(stage: "write_confirm", title: "分集大纲已生成", question: "已停在这里，不会自动写第 1 集；手动点按钮或在输入框发送「写第1集」开始。", options: [], recommended: 0, reason: "")
    }

    private func showDirectorNextEpisodeCard() {
        let eps = directorEpisodesMap.keys.sorted()
        guard let lastNo = eps.last else { return }
        let nextNo = lastNo + 1
        directorChoice = DirectorChoiceState(stage: "episode_next", title: "第 \(lastNo) 集已生成", question: "继续写第 \(nextNo) 集，会自动承接上一集结尾、人物设定和分集大纲。", options: [], recommended: 0, reason: "", episodeNo: lastNo)
    }

    private func sendDirectorConfirm() {
        if isStreaming { return }
        let parts = [("市场", directorAnswers["market"] ?? ""), ("受众", directorAnswers["audience"] ?? ""), ("主角人设", directorAnswers["lead"] ?? ""), ("题材类型", directorAnswers["genre"] ?? "")]
            .map { "\($0.0)：\($0.1.replacingOccurrences(of: "；", with: "，").replacingOccurrences(of: ";", with: "，"))" }
            .joined(separator: "；")
        let msg = "确认回答：\(parts)"
        agentMessages.append(AgentMessage(role: "user", content: msg))
        directorStage = "bible"
        refreshDirectorTimeline()
        runDirectorAgentTurn(msg, progress: "正在生成核心设定与项目守则…")
    }

    private func applyGenreAndContinue(_ genreValue: String) {
        directorChoice = nil
        directorAnswers["genre"] = genreValue
        directorAnswers["market"] = fallbackMarketOptions[0]
        let strong = (directorStyle + " " + directorIdea).range(of: "励志逆袭|战神归来|逆袭", options: .regularExpression) != nil
        directorAnswers["audience"] = fallbackAudienceOptions[strong ? 1 : 0]
        directorAnswers["lead"] = fallbackLeadOptions[strong ? 1 : 0]
        directorStage = "bible"
        refreshDirectorTimeline()
        sendDirectorConfirm()
    }

    private func startDirectorEpisodeWrite(_ message: String) {
        if isStreaming { return }
        if directorOutline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        directorChoice = nil
        directorStage = "writing"
        refreshDirectorTimeline()
        agentMessages.append(AgentMessage(role: "user", content: message))
        runDirectorAgentTurn(message, progress: "正在写第 1 集…")
    }

    func confirmWriteDirectorEpisode() {
        if isStreaming { return }
        if directorChoice?.stage != "write_confirm" { return }
        startDirectorEpisodeWrite("写第1集")
    }

    func submitDirectorGenreText(_ value: String) {
        guard !isStreaming, let choice = directorChoice, choice.stage == "genre" else { return }
        let raw = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty { return }
        applyGenreAndContinue(resolveDirectorGenreInput(raw, choice: choice))
    }

    private func resolveDirectorGenreInput(_ input: String, choice: DirectorChoiceState) -> String {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let glyphs = Array("①②③④⑤")
        var nums: [Int] = []
        for ch in s {
            var idx = glyphs.firstIndex(of: ch)
            if idx == nil, let d = Int(String(ch)), d >= 1, d <= 5 { idx = d - 1 }
            if let idx = idx, idx < choice.options.count, !nums.contains(idx) { nums.append(idx) }
        }
        let hasMix = s.range(of: "混搭|组合|结合|融合|\\+|＋", options: .regularExpression) != nil
        if nums.count >= 2 && hasMix {
            let picked = nums.prefix(2).map { i -> String in
                let opt = choice.options[i]
                let raw = opt.raw.isEmpty ? opt.title : opt.raw
                return "【\(glyphs[i])】\(String(raw.prefix(170)))"
            }.joined(separator: "；")
            return "混搭融合以下方向：\(picked)"
        }
        if nums.count == 1 && s.range(of: "^[选]?\\s*[①②③④⑤1-5]\\s*[号方向]?$", options: .regularExpression) != nil {
            let opt = choice.options[nums[0]]
            return opt.raw.isEmpty ? opt.title : opt.raw
        }
        return s
    }

    func chooseDirectorOption(_ index: Int) {
        guard !isStreaming, let choice = directorChoice, let opt = choice.options.first(where: { $0.index == index }) else { return }
        switch choice.stage {
        case "genre":
            applyGenreAndContinue(opt.raw.isEmpty ? opt.title : opt.raw)
        case "bible":
            directorChoice = nil
            guard let bible = opt.json else { return }
            directorBible = bible
            appendAgentFile("项目守则.md", "已更新", rulesText())
            appendAgentFile("03 核心设定/设定.md", "已生成", formatDirectorBible())
            let protagonist = String(((bible["protagonist"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
            agentMessages.append(AgentMessage(role: "assistant", content: "已选择核心设定方向「\(opt.title)」" + (protagonist.isEmpty ? "" : "：\(protagonist)")))
            directorStage = "bible"
            refreshDirectorTimeline()
            runDirectorAgentTurn("核心设定和项目守则已生成，继续", progress: "正在拟分集大纲选项…")
        case "outline":
            directorChoice = nil
            directorOutline = opt.outline.trimmingCharacters(in: .whitespacesAndNewlines)
            if directorOutline.isEmpty { return }
            appendAgentFile("分集大纲.md", "已生成", directorOutline)
            agentMessages.append(AgentMessage(role: "assistant", content: "已选择分集大纲方向「\(opt.title)」，接下来按这份大纲写第 1 集。"))
            directorStage = "outline"
            refreshDirectorTimeline()
            showDirectorWriteConfirm()
        case "write_confirm":
            confirmWriteDirectorEpisode()
        default:
            break
        }
    }

    func useRecommendedDirectorOption() {
        guard let choice = directorChoice else { return }
        let opt = choice.options.first(where: { $0.index == choice.recommended }) ?? choice.options.first
        guard let picked = opt else { return }
        chooseDirectorOption(picked.index)
    }

    func mixDirectorGenre() {
        guard let choice = directorChoice, choice.stage == "genre", choice.options.count >= 2 else { return }
        let a = (choice.options[0].raw.isEmpty ? choice.options[0].title : choice.options[0].raw)
        let b = (choice.options[1].raw.isEmpty ? choice.options[1].title : choice.options[1].raw)
        applyGenreAndContinue("混搭融合以下方向：【①】\(String(a.prefix(170)))；【②】\(String(b.prefix(170)))")
    }

    func decideDirectorGenre() {
        guard let choice = directorChoice, choice.stage == "genre" else { return }
        let opt = choice.options.first(where: { $0.index == choice.recommended }) ?? choice.options.first
        guard let picked = opt else { return }
        applyGenreAndContinue(picked.raw.isEmpty ? picked.title : picked.raw)
    }

    func refreshDirectorChoice() {
        guard !isStreaming, let choice = directorChoice else { return }
        switch choice.stage {
        case "genre":
            launchDirectorTask(progress: "正在换一批短剧样式方向…", retry: { [weak self] in self?.refreshDirectorChoice() }) { [weak self] in
                guard let self = self else { return }
                let avoid = self.directorLastGenreOptions.joined(separator: "、")
                let payload: [String: Any] = [
                    "task": "novel_chat",
                    "mode": "director_question",
                    "question_key": "genre",
                    "style": self.directorStyle,
                    "message": "换一批：请给出与上一批明显不同的 3 个短剧样式方向，不要重复这些已出现的内容：\(avoid.isEmpty ? "无" : String(avoid.prefix(1200)))",
                    "state": self.directorStateJson(),
                    "total_seconds": self.directorTotal,
                    "show_thinking": false
                ]
                let res = try await self.voiceApi.promoWait(payload: payload)
                let data = (res["data"] as? [String: Any]) ?? res
                if let err = data["error"] as? String, !err.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw VoiceApiError(err) }
                guard let q = data["question"] as? [String: Any], let parsed = self.parseGenreChoice(q, key: "genre") else {
                    throw VoiceApiError("AI 没有返回可用的短剧样式")
                }
                self.directorChoice = parsed
                self.directorLastGenreOptions = parsed.options.map { $0.raw.isEmpty ? $0.title : $0.raw }
                self.directorStage = "questions"
                self.pendingTaskSuccessTitle = "已换一批短剧样式方向"
                self.refreshDirectorTimeline()
            }
        case "bible":
            launchDirectorTask(progress: "正在换一批核心设定选项…", retry: { [weak self] in self?.refreshDirectorChoice() }) { [weak self] in
                try await self?.requestBibleOptions(refresh: true)
            }
        case "outline":
            launchDirectorTask(progress: "正在换一批分集大纲选项…", retry: { [weak self] in self?.refreshDirectorChoice() }) { [weak self] in
                try await self?.requestOutlineOptions(refresh: true)
            }
        default:
            break
        }
    }

    func rewriteDirectorEpisode(_ epNo: Int = 1) {
        guard !isStreaming else { return }
        guard directorBible != nil, !directorOutline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let ep = max(1, epNo)
        directorChoice = nil
        directorEpisode = ep
        directorStage = "writing"
        refreshDirectorTimeline()
        agentMessages.append(AgentMessage(role: "user", content: "重写第\(ep)集"))
        runDirectorAgentTurn("重写第\(ep)集", progress: "正在重写第 \(ep) 集…")
    }

    func continueNextDirectorEpisode() {
        guard !isStreaming else { return }
        let lastNo = directorEpisodesMap.keys.max() ?? directorEpisode
        let nextNo = lastNo + 1
        directorChoice = nil
        directorStage = "writing"
        refreshDirectorTimeline()
        agentMessages.append(AgentMessage(role: "user", content: "继续写第\(nextNo)集"))
        runDirectorAgentTurn("继续写第\(nextNo)集", progress: "正在写第 \(nextNo) 集…")
    }

    func revealDirectorTimelineStep(_ idx: Int) {
        if isStreaming { return }
        let step = max(0, min(4, idx))
        directorActiveTimeline = step
        switch step {
        case 0:
            let tone = formatToneFile()
            if tone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { showToast("这一步还没有生成内容"); return }
            if !revealFileCard("定基调.md") { appendAgentFile("定基调.md", "已确认", tone) }
        case 1:
            if directorBible == nil { showToast("核心设定还没有生成"); return }
            if !revealFileCard("03 核心设定/设定.md") { appendAgentFile("03 核心设定/设定.md", "已生成", formatDirectorBible()) }
        case 2:
            if directorOutline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { showToast("分集大纲还没有生成"); return }
            if !revealFileCard("分集大纲.md") { appendAgentFile("分集大纲.md", "已生成", directorOutline) }
        case 3:
            let no = max(1, directorEpisode)
            let epText = directorEpisodesMap[no] ?? directorScript
            if epText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { showToast("第 \(no) 集还没有生成"); return }
            let title = "新剧定稿/第\(no)集.md"
            if !revealFileCard(title) { appendAgentFile(title, "已生成", epText, open: true, actions: true) }
        default:
            showToast("交付总结还没有生成")
        }
    }

    func openDirectorEpisode(_ no: Int) {
        let n = max(1, no)
        directorActiveTimeline = 3
        guard let text = directorEpisodesMap[n] else { return }
        let title = "新剧定稿/第\(n)集.md"
        if !revealFileCard(title) { appendAgentFile(title, "已生成", text, open: true, actions: true) }
    }

    @discardableResult
    private func revealFileCard(_ title: String) -> Bool {
        let target = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var found = false
        for i in agentMessages.indices {
            if (agentMessages[i].fileTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines) == target {
                found = true
                if !agentMessages[i].fileOpen {
                    agentMessages[i].fileOpen = true
                }
            }
        }
        return found
    }

    private func formatToneFile() -> String {
        var lines: [String] = []
        if !directorIdea.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { lines.append("故事想法：\(directorIdea)") }
        lines.append("风格：\(directorStyle.isEmpty ? PromptLibrary.defaultStyle : directorStyle)")
        lines.append("单集时长：\(directorTotal) 秒")
        for (key, label) in [("market", "市场"), ("audience", "受众"), ("lead", "主角人设"), ("genre", "题材类型")] {
            let v = (directorAnswers[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty { lines.append("\(label)：\(v)") }
        }
        return lines.joined(separator: "\n")
    }

    func loadIdeaSuggestions(style: String, force: Bool = false) {
        guard voiceApi.hasToken else {
            directorIdeaPrompts = DirectorIdeaPromptsState(style: style)
            return
        }
        let s = style.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? PromptLibrary.defaultStyle : style
        let cur = directorIdeaPrompts
        if !force && cur.style == s && cur.prompts.count >= 3 { return }
        if !force && cur.loading && cur.style == s { return }
        suggestTask?.cancel()
        suggestSeq += 1
        let seq = suggestSeq
        directorIdeaPrompts = DirectorIdeaPromptsState(
            prompts: cur.style == s ? cur.prompts : [],
            loading: true,
            notice: force ? "AI 正在换一批「\(s)」灵感提示…" : "AI 正在根据「\(s)」风格生成灵感提示…",
            style: s
        )
        suggestTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let history = self.directorIdeaHistory[s] ?? []
                let payload: [String: Any] = [
                    "task": "novel_chat",
                    "mode": "director_prompts",
                    "style": s,
                    "avoid": Array(history.suffix(12)),
                    "state": ["style": s, "total_seconds": self.directorTotal],
                    "total_seconds": self.directorTotal,
                    "show_thinking": false
                ]
                let res = try await self.voiceApi.promoWait(payload: payload)
                if seq != self.suggestSeq { return }
                let data = (res["data"] as? [String: Any]) ?? res
                if let err = data["error"] as? String, !err.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw VoiceApiError(err) }
                let arr = (data["prompts"] as? [Any]) ?? []
                let prompts = arr.map { String(describing: $0).trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(3)
                if prompts.count < 3 { throw VoiceApiError("AI 没有返回足够的灵感提示") }
                let promptList = Array(prompts)
                let prev = self.directorIdeaPrompts.prompts
                if prev.count >= 3 && promptList.allSatisfy({ prev.contains($0) }) { throw VoiceApiError("AI 没有返回新的灵感提示") }
                var hist = history
                for p in promptList where !hist.contains(p) { hist.append(p) }
                if hist.count > 30 { hist = Array(hist.suffix(30)) }
                self.directorIdeaHistory[s] = hist
                self.directorIdeaPrompts = DirectorIdeaPromptsState(prompts: promptList, loading: false, notice: "", style: s)
            } catch is CancellationError {
            } catch {
                if seq != self.suggestSeq { return }
                self.directorIdeaPrompts.loading = false
                self.directorIdeaPrompts.notice = "AI 灵感暂时没生成出来，点「换一批」重试"
            }
        }
    }

    func refreshIdeaSuggestions(style: String) {
        loadIdeaSuggestions(style: style, force: true)
    }

    func stopStreaming() {
        streamTask?.cancel()
        streamTask = nil
    }

    func generateVideo() {
        guard isLoggedIn else {
            showToast("游客模式：请先登录")
            return
        }
        guard let current = currentProject else {
            showToast("请先选择项目")
            return
        }
        guard !current.segments.isEmpty else {
            showToast("请先生成或导入剧本内容")
            return
        }
        if isVideoGenerating { return }
        isVideoGenerating = true
        videoURL = nil
        videoStatus = "正在提交视频生成任务…"
        let project = current
        let projectID = project.id
        Task { [weak self] in
            guard let self = self else { return }
            defer { self.isVideoGenerating = false }
            do {
                let rawModels = try await self.voiceApi.videoModels()
                var models = rfParseModels(rawModels)
                let prefer = models.filter { $0.name.lowercased().contains("aimasker") || $0.name.lowercased().contains("happywan") }
                if !prefer.isEmpty { models = prefer }
                guard let model = models.first else { throw VoiceApiError("服务器未配置可用视频模型") }
                let shots = project.shots.isEmpty
                    ? project.segments.sorted(by: { $0.startSec < $1.startSec }).map {
                        StoryboardShot(durationSec: max(2, min(45, $0.endSec - $0.startSec)), sceneDescription: "", visualDescription: $0.content)
                    }
                    : project.shots
                let pieces = shots.isEmpty ? [StoryboardShot(durationSec: 15, sceneDescription: "", visualDescription: project.name)] : shots
                var urls: [String] = []
                for (index, shot) in pieces.enumerated() {
                    if Task.isCancelled { return }
                    let sec = max(model.minSec, min(model.maxSec, shot.durationSec > 0 ? shot.durationSec : 15))
                    let prompt = [shot.sceneDescription, shot.visualDescription]
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                        .joined(separator: "。")
                    self.videoStatus = "正在生成第 \(index + 1)/\(pieces.count) 段…"
                    let payload: [String: Any] = [
                        "prompts": [prompt.isEmpty ? project.name : prompt],
                        "images": [String](),
                        "seconds": sec,
                        "billing_seconds": sec,
                        "model": model.name,
                        "ratio": "9:16",
                        "project_id": projectID,
                        "segment_index": index,
                        "client_task_id": "novel_\(rfMs())_\(index)"
                    ]
                    let tid = try await self.voiceApi.submitVideo(payload: payload)
                    var finished = false
                    var fails = 0
                    for _ in 0..<120 {
                        if Task.isCancelled { await self.voiceApi.cancelVideo(taskId: tid); return }
                        try? await Task.sleep(nanoseconds: 2_500_000_000)
                        let q: [String: Any]
                        do {
                            q = try await self.voiceApi.queryVideo(taskId: tid)
                            fails = 0
                        } catch {
                            fails += 1
                            if fails >= 5 { throw error }
                            continue
                        }
                        let r = rfQueryResult(q)
                        if rfIsDoneStatus(r.status) {
                            guard !r.url.isEmpty else { throw VoiceApiError("生成完成但没有返回视频地址") }
                            urls.append(r.url)
                            finished = true
                            break
                        }
                        if rfIsFailStatus(r.status) {
                            throw VoiceApiError(r.error.isEmpty ? "第 \(index + 1) 段生成失败" : r.error)
                        }
                        self.videoStatus = "正在生成第 \(index + 1)/\(pieces.count) 段… \(max(1, r.progress))%"
                    }
                    if !finished { throw VoiceApiError("第 \(index + 1) 段生成超时") }
                }
                let merged: String
                if urls.count <= 1 {
                    merged = urls.first ?? ""
                } else {
                    self.videoStatus = "正在合成成片…"
                    merged = try await self.voiceApi.mergeVideos(files: urls.map { rfBasename($0) }, projectId: projectID)
                }
                guard !merged.isEmpty else { throw VoiceApiError("没有返回成片地址") }
                let full = rfResolve(merged)
                self.videoURL = full
                self.defaults.set(full, forKey: self.cloudVideoPrefix + projectID)
                self.videoStatus = "视频生成完成"
                self.saveProjects()
                self.showToast("视频生成完成，已保存到云端")
            } catch {
                self.videoStatus = "视频生成失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)"
                self.showToast(self.videoStatus)
            }
        }
    }

    func exportScriptText() -> String {
        guard let current = currentProject else { return "" }
        var lines: [String] = ["项目：\(current.name)", ""]
        for (index, seg) in current.segments.sorted(by: { $0.startSec < $1.startSec }).enumerated() {
            lines.append("【第\(index + 1)段｜\(seg.startSec)-\(seg.endSec)秒】")
            lines.append(seg.content)
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    func exportStoryboardText() -> String {
        guard let current = currentProject else { return "" }
        var lines: [String] = ["项目：\(current.name)", ""]
        for (index, shot) in current.shots.enumerated() {
            lines.append("镜头 \(index + 1)｜\(shot.durationSec)秒")
            lines.append("场景：\(shot.sceneDescription)")
            lines.append("画面：\(shot.visualDescription)")
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
}
