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
    private var rulesRefreshed = false
    @Published var agentMessages: [AgentMessage] = []
    @Published var isStreaming: Bool = false
    @Published var toast: String?
    @Published var authError: String?
    @Published var videoStatus: String = ""
    @Published var videoURL: String?
    @Published var isVideoGenerating: Bool = false

    let voiceApi = AijuVoiceApi.shared
    private var streamTask: Task<Void, Never>?
    private let defaults = UserDefaults.standard
    private let selectedKey = "aiju_ios_selected_project"

    static let sampleVideoURL = "https://storage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4"

    init() {
        isLoggedIn = voiceApi.hasToken
        isAdmin = voiceApi.isAdmin
        isMember = defaults.bool(forKey: "aiju_ios_member")
        loadProjects()
        if isLoggedIn { Task { await refreshRuleLibraries() } }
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
        selectedProjectID = nil
        defaults.removeObject(forKey: selectedKey)
        saveProjects()
    }

    func saveProjects() {
        if let data = try? JSONEncoder().encode(projects) {
            try? data.write(to: projectsFileURL, options: .atomic)
        }
        if let id = selectedProjectID {
            defaults.set(id, forKey: selectedKey)
        }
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
            showToast("已登录，已连接爱剧AI账号")
            return true
        } catch {
            let msg = (error as? VoiceApiError)?.message ?? error.localizedDescription
            authError = msg
            return false
        }
    }

    func logout() {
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

    func pollWebUpdate() async {
        guard let url = URL(string: "https://ainiseo.com/api/version?t=\(Int(Date().timeIntervalSince1970 * 1000))") else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let ver = obj["version"] as? String, !ver.isEmpty else { return }
            let key = "aiju_ios_last_web_version"
            if let last = defaults.string(forKey: key), !last.isEmpty {
                if last != ver { updateLabel = "网页端有更新" }
            } else {
                defaults.set(ver, forKey: key)
            }
        } catch {}
    }

    func acceptWebUpdate() {
        updateLabel = ""
    }

    func selectProject(_ id: String) {
        if isStreaming { return }
        selectedProjectID = id
        videoURL = nil
        videoStatus = ""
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
        }
        saveProjects()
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

    func refreshRuleLibraries() async {
        guard isLoggedIn else { return }
        do {
            let r = try await voiceApi.fetchRuleLibrary(path: "/api/aiju/agent-rules")
            agentRules = (r["rules"] as? [[String: Any]]) ?? []
        } catch {}
        do {
            let r = try await voiceApi.fetchRuleLibrary(path: "/api/aiju/storyboard-rules")
            storyboardRules = (r["rules"] as? [[String: Any]]) ?? []
        } catch {}
        // 同步网页端提示词规则库缓存
        for path in ["/api/style/rule-library", "/api/character/rule-library", "/api/product/rule-library", "/api/i2v/rule-library"] {
            if let r = try? await voiceApi.fetchRuleLibrary(path: path),
               let lib = r["library"] as? [String: Any],
               let data = try? JSONSerialization.data(withJSONObject: lib),
               let text = String(data: data, encoding: .utf8) {
                defaults.set(text, forKey: "aiju_ios_prompt_rule_\(path)")
            }
        }
        rulesRefreshed = true
    }

    private func localScriptReport(_ script: String) -> [String] {
        var issues: [String] = []
        let markRe = try! NSRegularExpression(pattern: "【第\\s*(\\d+)\\s*段[^】]*】")
        let ns = script as NSString
        let marks = markRe.matches(in: script, range: NSRange(location: 0, length: ns.length))
        if marks.isEmpty { issues.append("没有检测到【第N段｜45秒】段头") }
        let dialogueRe = try! NSRegularExpression(pattern: "([\\u4e00-\\u9fa5A-Za-z0-9·]{1,10})(?:[（(][^）)\\n]{0,20}[）)])?\\s*[：:]\\s*<d>([^<]*)</d>")
        let sceneRe = try! NSRegularExpression(pattern: "【本段空间与道具】([^\\n]+)")
        let transRe = try! NSRegularExpression(pattern: "走进|走出|进入|来到|回到|赶到|冲进|跑出|推门|穿过|走到|走向|转身|离开|坐下|站起")
        for (i, m) in marks.enumerated() {
            let start = m.range.location + m.range.length
            let end = i + 1 < marks.count ? marks[i + 1].range.location : ns.length
            let seg = ns.substring(with: NSRange(location: start, length: max(0, end - start)))
            let no = i + 1
            let dl = dialogueRe.matches(in: seg, range: NSRange(location: 0, length: (seg as NSString).length)).map { match -> (String, String) in
                let sn = seg as NSString
                return (sn.substring(with: match.range(at: 1)), sn.substring(with: match.range(at: 2)))
            }
            let speakers = Array(Set(dl.map { $0.0 }))
            if dl.count > 0 && (dl.count < 4 || dl.count > 8) { issues.append("第\(no)段台词 \(dl.count) 句（要求 4–8 句）") }
            if speakers.count > 1 { issues.append("第\(no)段出现多个说话人：\(speakers.joined(separator: "、"))") }
            let cjk = dl.reduce(0) { $0 + $1.1.unicodeScalars.filter { $0.value >= 0x4E00 && $0.value <= 0x9FA5 }.count }
            if !dl.isEmpty && (cjk < 70 || cjk > 130) { issues.append("第\(no)段台词 \(cjk) 字（要求 70–130 字）") }
            if dl.contains(where: { $0.1.unicodeScalars.filter { $0.value >= 0x4E00 && $0.value <= 0x9FA5 }.count > 22 }) { issues.append("第\(no)段存在单句超过 22 字") }
            let segNS = seg as NSString
            if sceneRe.firstMatch(in: seg, range: NSRange(location: 0, length: segNS.length)) == nil {
                issues.append("第\(no)段缺少【本段空间与道具】空间锚点")
            }
            let action = seg.replacingOccurrences(of: "<d>[\\s\\S]*?</d>", with: "", options: .regularExpression)
            if transitionNeeded(seg) && transRe.firstMatch(in: action, range: NSRange(location: 0, length: (action as NSString).length)) == nil {
                issues.append("第\(no)段场景切换缺少人物走位/可见过渡动作")
            }
        }
        return Array(NSOrderedSet(array: issues)) as? [String] ?? issues
    }

    private func transitionNeeded(_ seg: String) -> Bool {
        seg.contains("场景") && (seg.contains("切到") || seg.contains("来到") || seg.contains("转到"))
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

    func checkScriptWithRules() async -> [String] {
        guard let current = currentProject else { return ["未选择项目"] }
        let script = current.segments.sorted(by: { $0.startSec < $1.startSec }).map { $0.content }.joined(separator: "\n\n")
        guard !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return ["当前项目还没有剧本内容"] }
        let issues = localScriptReport(script)
        var lines: [String] = []
        if issues.isEmpty {
            lines.append("✓ 剧本检查通过：0 条问题")
        } else {
            lines.append("剧本检查发现 \(issues.count) 条问题")
            lines.append(contentsOf: issues.map { "· \($0)" })
        }
        if isLoggedIn {
            await refreshRuleLibraries()
            lines.append("")
            lines.append("【GitHub 规则同步】")
            if issues.isEmpty {
                lines.append("已同步网页端 GitHub 剧本规则 \(agentRules.count) 条")
            } else {
                do {
                    let proposal = try await voiceApi.proposeRules(issues: issues, projectId: current.id)
                    lines.append(await applyProposedRules(proposal, storyboard: false))
                } catch {
                    lines.append("GitHub 规则检索失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
                }
            }
        } else {
            lines.append("未登录：使用 App 内置 GitHub 规则检查")
        }
        return lines
    }

    func checkStoryboardWithRules() async -> [String] {
        guard let current = currentProject else { return ["未选择项目"] }
        if current.shots.isEmpty { return ["当前还没有分镜，请先点击「从剧本生成分镜」"] }
        var issues: [String] = []
        for (i, shot) in current.shots.enumerated() {
            let no = i + 1
            if shot.durationSec < 2 || shot.durationSec > 5 {
                issues.append("镜头 \(no) 时长 \(shot.durationSec) 秒，超出 GitHub 规则 2–5 秒/镜")
            }
            if shot.sceneDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { issues.append("镜头 \(no) 缺少场景描述") }
            if shot.visualDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { issues.append("镜头 \(no) 缺少画面/动作描述") }
        }
        var lines: [String] = []
        if issues.isEmpty { lines.append("✓ 分镜检查通过：0 条问题") }
        else {
            lines.append("分镜检查发现 \(issues.count) 条问题")
            lines.append(contentsOf: issues.map { "· \($0)" })
        }
        if isLoggedIn {
            await refreshRuleLibraries()
            lines.append("")
            lines.append("【GitHub 规则同步】")
            if issues.isEmpty {
                lines.append("已同步网页端 GitHub 分镜规则 \(storyboardRules.count) 条")
            } else {
                do {
                    let proposal = try await voiceApi.proposeRules(issues: issues, projectId: current.id)
                    lines.append(await applyProposedRules(proposal, storyboard: true))
                } catch {
                    lines.append("GitHub 规则检索失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
                }
            }
        }
        return lines
    }

    func checkScript() -> [String] {
        guard let current = currentProject else { return ["未选择项目"] }
        if current.segments.isEmpty { return ["当前项目还没有剧本内容"] }
        return localScriptReport(current.segments.sorted(by: { $0.startSec < $1.startSec }).map { $0.content }.joined(separator: "\n\n"))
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
    }

    private func ensureAgentGreeting() {
        if !agentMessages.isEmpty { return }
        agentMessages = [
            AgentMessage(
                role: "assistant",
                content: "我是短剧总导演 Agent，你只需要给一个想法，剩下的交给我一步步拆成能直接拍的剧本。\n\n【输入怎么写】主角是谁 + 遇到什么困境 + 最想要的反转或爽点。\n例：现代医生穿成冷宫弃妃，太后寿宴上有人窒息，太医不敢碰凤体，她冒险施救并赐命翻案。\n\n【接下来会发生什么】我会先根据你的想法给出 3 个短剧样式/故事方向（含题材、核心设定、主角、主要矛盾、开头钩子和结局）；你可以选①、点「①+②混搭」、点「↻ 换一批」再发散或自己写；选定后我再写核心设定、分集大纲和第 1 集。"
            )
        ]
    }

    func resetAgentConversation() {
        if isStreaming { return }
        agentMessages = []
        ensureAgentGreeting()
        showToast("已重来，Agent 对话已重置")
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
        agentMessages.append(AgentMessage(role: "user", content: clean))
        agentMessages.append(AgentMessage(role: "assistant", content: "正在按「\(styleName)」构思 \(total / 45) 段剧本…", streaming: true))
        let assistantID = agentMessages.last!.id
        isStreaming = true
        streamTask = Task { [weak self] in
            guard let self = self else { return }
            var project = self.currentProject
            if project == nil || project!.isDemo {
                let shortName = String(clean.prefix(12))
                let newID = self.createProject(name: shortName.isEmpty ? "AI短剧" : shortName, select: true)
                project = self.projects.first(where: { $0.id == newID })
            }
            guard let pid = project?.id else {
                self.isStreaming = false
                return
            }
            let full = ScriptAnalyzer.buildMockScript(prompt: clean, style: styleName, totalSeconds: total)
            let chars = Array(full)
            var built = ""
            var offset = 0
            while offset < chars.count {
                if Task.isCancelled {
                    if let idx = self.agentMessages.firstIndex(where: { $0.id == assistantID }) {
                        self.agentMessages[idx].content = "已停止生成，可以调整想法后重新发送。"
                        self.agentMessages[idx].streaming = false
                    }
                    self.isStreaming = false
                    self.showToast("已停止生成")
                    return
                }
                let end = min(offset + 16, chars.count)
                built += String(chars[offset..<end])
                offset = end
                let preview = built.count > 520 ? "…" + String(built.suffix(520)) : built
                if let idx = self.agentMessages.firstIndex(where: { $0.id == assistantID }) {
                    self.agentMessages[idx].content = preview.isEmpty ? "正在接收流式内容…" : preview
                    self.agentMessages[idx].streaming = true
                }
                try? await Task.sleep(nanoseconds: 35_000_000)
            }
            let segments = ScriptAnalyzer.parseSegments(full)
            guard !segments.isEmpty else {
                if let idx = self.agentMessages.firstIndex(where: { $0.id == assistantID }) {
                    self.agentMessages[idx].content = "生成失败：无法解析剧本分段"
                    self.agentMessages[idx].streaming = false
                }
                self.isStreaming = false
                return
            }
            let extracted = ScriptAnalyzer.extractCharacters(full)
            let shots = ScriptAnalyzer.buildStoryboard(full)
            if let index = self.projects.firstIndex(where: { $0.id == pid }) {
                self.projects[index].segments = segments
                self.projects[index].characters = extracted
                self.projects[index].shots = shots
                self.projects[index].updatedAt = Date()
                self.saveProjects()
            }
            let firstLine = segments.first.map { String($0.content.replacingOccurrences(of: "\n", with: " ").prefix(64)) } ?? ""
            var summary = "已按「\(styleName)」生成 \(segments.count) 段剧本（\(total) 秒），提取 \(extracted.count) 个角色，拆出 \(shots.count) 条分镜。"
            if !firstLine.isEmpty { summary += "\n\n开场预览：\(firstLine)" }
            if let idx = self.agentMessages.firstIndex(where: { $0.id == assistantID }) {
                self.agentMessages[idx].content = summary
                self.agentMessages[idx].streaming = false
            }
            self.showToast("生成完成：\(segments.count) 段剧本 · \(extracted.count) 个角色 · \(shots.count) 条分镜")
            self.isStreaming = false
            self.streamTask = nil
        }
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
        Task { [weak self] in
            guard let self = self else { return }
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            self.videoStatus = "任务已提交，等待生成…"
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            self.videoURL = StudioStore.sampleVideoURL
            self.videoStatus = "视频生成完成（本地演示）"
            self.isVideoGenerating = false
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
