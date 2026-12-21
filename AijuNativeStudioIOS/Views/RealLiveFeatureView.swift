import SwiftUI

struct RealLiveFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void

    @State private var gpuStatus: [String: Any] = [:]
    @State private var liveStatus: [String: Any] = [:]
    @State private var avatars: [[String: Any]] = []
    @State private var settingsText = "{}"
    @State private var speakText = ""
    @State private var voice = "zh-CN-XiaoyiNeural"
    @State private var busy = false
    @State private var statusLine = "连接 GPU 直播服务中…"
    @State private var streamUrl = ""
    @State private var showStream = false
    @State private var toastText = ""

    private let voices: [(String, String)] = [
        ("zh-CN-XiaoyiNeural", "晓伊 · 活泼女声（推荐）"),
        ("zh-CN-XiaoxiaoNeural", "晓晓 · 温柔女声"),
        ("zh-CN-YunxiNeural", "云希 · 阳光男声"),
        ("zh-CN-YunyangNeural", "云扬 · 专业男声"),
        ("zh-CN-YunjianNeural", "云健 · 沉稳男声"),
        ("zh-CN-YunxiaNeural", "云夏 · 少年男声")
    ]

    private var api: AijuVoiceApi { store.voiceApi }

    private func toast(_ s: String) {
        toastText = s
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if toastText == s { toastText = "" }
        }
    }

    private func prettyJSON(_ obj: Any) -> String {
        guard JSONSerialization.isValidJSONObject(obj),
              let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    private func summarize(_ dict: [String: Any], fallback: String) -> String {
        var parts: [String] = []
        let state = rfStr(dict, "status", "state", "phase")
        if !state.isEmpty { parts.append("状态：\(state)") }
        let msg = rfStr(dict, "message", "error", "detail")
        if !msg.isEmpty { parts.append(msg) }
        if rfBool(dict, "running") { parts.append("运行中") }
        if rfBool(dict, "streaming") { parts.append("直播中") }
        let active = dict["active"]
        if let b = active as? Bool, b { parts.append("在线") }
        let timestr = rfStr(dict, "current_time", "elapsed", "duration")
        if !timestr.isEmpty { parts.append("时长：\(timestr)") }
        return parts.isEmpty ? fallback : parts.joined(separator: " · ")
    }

    @MainActor
    private func refreshAll() async {
        guard store.isLoggedIn else {
            statusLine = "请先登录后使用 AI 直播工坊"
            return
        }
        do {
            let gs = try await api.liveGpuStatus()
            gpuStatus = gs
            statusLine = "GPU：" + summarize(gs, fallback: "已连接")
        } catch {
            statusLine = "GPU：" + ((error as? VoiceApiError)?.message ?? error.localizedDescription)
        }
        do {
            liveStatus = try await api.liveStatus()
        } catch {
            liveStatus = [:]
        }
    }

    @MainActor
    private func loadInitial() async {
        guard store.isLoggedIn else { return }
        if let list = try? await api.liveGpuAvatars(), !list.isEmpty {
            avatars = list
            if let first = avatars.first {
                let firstVoice = rfStr(first, "default_voice")
                if !firstVoice.isEmpty { voice = firstVoice }
            }
        }
        if let data = try? await api.liveSettings() {
            if let settings = data["settings"] as? [String: Any] {
                settingsText = prettyJSON(settings)
            } else {
                settingsText = prettyJSON(data)
            }
        }
        await refreshAll()
    }

    private func startGpu() {
        guard store.isLoggedIn else { toast("请先登录后开启直播"); onShowLogin(); return }
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            do {
                gpuStatus = try await api.liveGpuStart()
                toast("GPU 直播服务已启动")
                await refreshAll()
            } catch {
                toast("启动失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
            busy = false
        }
    }

    private func stopGpu() {
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            do {
                gpuStatus = try await api.liveGpuStop()
                toast("GPU 直播服务已停止")
                await refreshAll()
            } catch {
                toast("停止失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
            busy = false
        }
    }

    private func sendSpeak() {
        guard store.isLoggedIn else { toast("请先登录"); return }
        let clean = speakText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { toast("请输入要播报的口播内容"); return }
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            do {
                _ = try await api.liveSpeak(text: clean, voice: voice)
                speakText = ""
                toast("口播已发送")
                await refreshAll()
            } catch {
                toast("发送失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
            busy = false
        }
    }

    private func interrupt() {
        guard !busy else { return }
        Task { @MainActor in
            do {
                _ = try await api.liveInterrupt()
                toast("已打断当前播报")
            } catch {
                toast("打断失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
        }
    }

    private func scriptAction(_ action: String, label: String) {
        guard !busy else { return }
        Task { @MainActor in
            do {
                _ = try await api.liveScriptAction(action)
                toast("剧本已\(label)")
                await refreshAll()
            } catch {
                toast("操作失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
        }
    }

    private func saveSettings() {
        guard store.isLoggedIn else { toast("请先登录"); return }
        guard !busy else { return }
        let raw = settingsText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            toast("设置不是有效的 JSON 对象")
            return
        }
        busy = true
        Task { @MainActor in
            do {
                _ = try await api.liveSaveSettings(obj)
                toast("设置已保存")
                await refreshAll()
            } catch {
                toast("保存失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
            busy = false
        }
    }

    private func reloadSettings() {
        Task { @MainActor in
            do {
                let data = try await api.liveSettings()
                if let settings = data["settings"] as? [String: Any] {
                    settingsText = prettyJSON(settings)
                } else {
                    settingsText = prettyJSON(data)
                }
                toast("设置已读取")
            } catch {
                toast("读取失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
        }
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    RealPageHeader(title: "AI直播工坊", subtitle: "GPU 实况直播、实时口播与剧本控制（纯原生）", onBack: onBack)
                    StudioFlowHeaderView(
                        steps: ["连接与状态", "直播口播", "设置与剧本"],
                        activeStep: 0,
                        statusText: busy ? "处理中…" : statusLine,
                        onNewProject: onNewProject,
                        onStatusClick: { Task { await refreshAll() } },
                        onStepClick: { _ in }
                    )
                    if !store.isLoggedIn {
                        FeatureGuestBannerView(onShowLogin: onShowLogin)
                    }
                    gpuCard
                    streamCard
                    speakCard
                    scriptCard
                    settingsCard
                    if !avatars.isEmpty { avatarCard }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 28)
            }
            .background(AijuTheme.bg.ignoresSafeArea())
            .refreshable { await refreshAll() }
            RealToastOverlay(text: toastText)
        }
        .task {
            await loadInitial()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if Task.isCancelled { break }
                await refreshAll()
            }
        }
    }

    private var gpuCard: some View {
        RealCard("GPU 直播服务", subtitle: "启动、停止与实时状态轮询") {
            Text(statusLine)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(AijuTheme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !liveStatus.isEmpty {
                Text("直播状态：" + summarize(liveStatus, fallback: "已连接"))
                    .font(.system(size: 11))
                    .foregroundColor(AijuTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
                Button("启动 GPU 直播") { startGpu() }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(busy || !store.isLoggedIn)
                Button("停止 GPU 直播") { stopGpu() }
                    .buttonStyle(.bordered)
                    .disabled(busy)
                Button("刷新状态") { Task { await refreshAll() } }
                    .buttonStyle(.bordered)
            }
        }
    }

    private var streamCard: some View {
        RealCard("直播画面", subtitle: "原生播放器预览直播流；画面由 GPU 服务实时输出") {
            HStack(spacing: 8) {
                Button(showStream ? "刷新直播画面" : "打开直播画面") {
                    streamUrl = api.liveStreamURL()
                    showStream = true
                }
                .buttonStyle(AijuPrimaryButtonStyle())
                if showStream {
                    Button("关闭画面") {
                        showStream = false
                        streamUrl = ""
                    }
                    .buttonStyle(.bordered)
                }
            }
            if showStream && !streamUrl.isEmpty {
                DemoVideoPlayerView(urlString: streamUrl)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var speakCard: some View {
        RealCard("实时口播", subtitle: "输入文案并选择音色，GPU 将实时合成语音与主播画面") {
            TextEditor(text: $speakText)
                .frame(minHeight: 90)
                .padding(6)
                .background(AijuTheme.surface)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(AijuTheme.line.opacity(0.7), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            Picker("音色", selection: $voice) {
                ForEach(voices, id: \.0) { item in
                    Text(item.1).tag(item.0)
                }
            }
            .pickerStyle(.menu)
            HStack(spacing: 8) {
                Button("发送口播") { sendSpeak() }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(busy || !store.isLoggedIn)
                Button("打断当前播报") { interrupt() }
                    .buttonStyle(.bordered)
            }
        }
    }

    private var scriptCard: some View {
        RealCard("剧本控制", subtitle: "控制直播剧本的开始、暂停、继续与停止") {
            let buttons: [(String, String)] = [("start", "开始"), ("pause", "暂停"), ("resume", "继续"), ("stop", "停止")]
            HStack(spacing: 6) {
                ForEach(buttons, id: \.0) { item in
                    Button(item.1) { scriptAction(item.0, label: item.1) }
                        .font(.system(size: 12, weight: .semibold))
                        .buttonStyle(.bordered)
                        .disabled(busy || !store.isLoggedIn)
                }
            }
        }
    }

    private var settingsCard: some View {
        RealCard("直播设置（JSON）", subtitle: "对应网页端 /settings：形象、推流、互动与剧本参数") {
            TextEditor(text: $settingsText)
                .font(.system(size: 11, design: .monospaced))
                .frame(minHeight: 150)
                .padding(6)
                .background(AijuTheme.surface)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(AijuTheme.line.opacity(0.7), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            HStack(spacing: 8) {
                Button("保存设置") { saveSettings() }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(busy || !store.isLoggedIn)
                Button("重新读取") { reloadSettings() }
                    .buttonStyle(.bordered)
            }
        }
    }

    private var avatarCard: some View {
        RealCard("直播形象", subtitle: "来自 GPU 服务 /avatars") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(avatars.indices, id: \.self) { idx in
                        let a = avatars[idx]
                        let name = rfStr(a, "name", "id")
                        let tag = rfStr(a, "tag")
                        VStack(spacing: 3) {
                            Text(name).font(.system(size: 12, weight: .semibold))
                            if !tag.isEmpty {
                                Text(tag).font(.system(size: 10)).foregroundColor(AijuTheme.textSecondary)
                            }
                        }
                        .padding(8)
                        .background(AijuTheme.surfaceVariant)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
    }
}
