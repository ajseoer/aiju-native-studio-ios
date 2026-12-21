import SwiftUI

struct RealDigitalHumanFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void

    @State private var avatars: [[String: Any]] = [
        ["id": "wav2lip_avatar_female_model", "name": "小雅", "tag": "温柔女主播", "desc": "亲和自然 · 适合日常聊天和带货", "thumb": "/mj/files/avatar_wav2lip_avatar_female_model.jpg", "default_voice": "zh-CN-XiaoyiNeural"],
        ["id": "wav2lip_avatar_long_hair_girl", "name": "小语", "tag": "长发甜妹", "desc": "甜美娱乐 · 适合互动和才艺直播", "thumb": "/mj/files/avatar_wav2lip_avatar_long_hair_girl.jpg", "default_voice": "zh-CN-XiaoyiNeural"],
        ["id": "wav2lip_avatar_glass_man", "name": "阿哲", "tag": "斯文眼镜男主播", "desc": "知性讲解 · 适合知识分享和商品讲解", "thumb": "/mj/files/avatar_wav2lip_avatar_glass_man.jpg", "default_voice": "zh-CN-YunxiNeural"]
    ]
    @State private var avatarId = "wav2lip_avatar_female_model"
    @State private var text = ""
    @State private var voice = "zh-CN-XiaoyiNeural"
    @State private var ratio = "9:16"
    @State private var busy = false
    @State private var statusText = ""
    @State private var elapsed = 0
    @State private var resultUrl = ""
    @State private var jobId = ""
    @State private var pollTask: Task<Void, Never>?
    @State private var toastText = ""

    private let voices: [(String, String)] = [
        ("zh-CN-XiaoyiNeural", "晓伊 · 活泼女声（推荐）"),
        ("zh-CN-XiaoxiaoNeural", "晓晓 · 温柔女声"),
        ("zh-CN-YunxiNeural", "云希 · 阳光男声"),
        ("zh-CN-YunyangNeural", "云扬 · 专业男声"),
        ("zh-CN-YunjianNeural", "云健 · 沉稳男声"),
        ("zh-CN-YunxiaNeural", "云夏 · 少年男声")
    ]
    private let ratios: [(String, String)] = [
        ("9:16", "9:16 竖屏 · 720×1280"),
        ("16:9", "16:9 横屏 · 1280×720"),
        ("3:4", "3:4 原始 · 576×768")
    ]
    private let samples: [(String, String)] = [
        ("带货口播", "家人们看过来！今天给大家推荐一款超实用的好物，颜值高、上手简单，日常使用非常方便。喜欢的家人记得点赞关注，有任何问题都可以在评论区问我。"),
        ("知识分享", "大家好，今天用三十秒带你了解一个实用小知识。很多时候我们觉得事情很难，其实只是没有找对方法。学会今天这一招，效率立刻提升一倍。"),
        ("直播预告", "明天晚上八点，小雅会在直播间准时等你！到时候我们一起聊短剧、猜剧情、玩互动小游戏，还有惊喜福利送给大家，记得点个关注不要错过。")
    ]

    private var api: AijuVoiceApi { store.voiceApi }

    private func toast(_ s: String) {
        toastText = s
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if toastText == s { toastText = "" }
        }
    }

    private func loadAvatars() async {
        do {
            let list = try await api.dhAvatars()
            if !list.isEmpty {
                avatars = list
                if !avatars.contains(where: { rfStr($0, "id") == avatarId }) {
                    avatarId = rfStr(avatars.first, "id")
                }
            }
        } catch {}
    }

    private func startGenerate() {
        guard store.isLoggedIn else {
            toast("请先登录后生成数字人口播")
            onShowLogin()
            return
        }
        guard !busy else { return }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            toast("请输入口播文案")
            return
        }
        guard clean.count <= 600 else {
            toast("文案最多 600 字，请精简后再生成")
            return
        }
        resultUrl = ""
        jobId = ""
        elapsed = 0
        busy = true
        statusText = "正在提交生成任务…"
        pollTask?.cancel()
        pollTask = Task { @MainActor in
            do {
                let jid = try await api.dhRender(text: clean, voice: voice, ratio: ratio, avatar: avatarId)
                if Task.isCancelled { return }
                jobId = jid
                var fails = 0
                for _ in 0..<180 {
                    if Task.isCancelled { return }
                    try? await Task.sleep(nanoseconds: 1_800_000_000)
                    if Task.isCancelled { return }
                    elapsed += 2
                    let job: [String: Any]
                    do {
                        job = try await api.dhJob(jobId: jid)
                        fails = 0
                    } catch {
                        fails += 1
                        if fails >= 4 { throw error }
                        continue
                    }
                    let status = rfStr(job, "status").lowercased()
                    if status == "done" {
                        let rawUrl = rfStr(job, "url")
                        guard !rawUrl.isEmpty else { throw VoiceApiError("没有返回成片地址") }
                        let full = rfResolve(rawUrl)
                        resultUrl = full
                        busy = false
                        statusText = "生成完成，已保存"
                        let now = rfMs()
                        let name = "数字人口播 · \(rfStr(avatars.first(where: { rfStr($0, "id") == avatarId }), "name")) · \(rfStamp())"
                        let item: [String: Any] = [
                            "id": rfNewId("dh"),
                            "name": name,
                            "script": clean,
                            "category": "口播",
                            "avatar": avatarId,
                            "voice": voice,
                            "aspect": ratio,
                            "updated": now,
                            "resultSummary": rawUrl,
                            "url": full,
                            "job_id": jid
                        ]
                        _ = await rfSaveCloudArray(api, key: "aiju_dh_projects_v1", item: item)
                        toast("数字人口播视频已生成")
                        return
                    }
                    if status == "error" || status == "failed" {
                        throw VoiceApiError(rfStr(job, "error", "message").isEmpty ? "生成失败" : rfStr(job, "error", "message"))
                    }
                    let msg = rfStr(job, "message")
                    statusText = (msg.isEmpty ? "正在生成口播视频…" : msg) + " · 已用时 \(elapsed) 秒"
                }
                throw VoiceApiError("生成超时，请稍后重试")
            } catch {
                busy = false
                statusText = "生成失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)"
                toast(statusText)
            }
        }
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    RealPageHeader(title: "数字人口播", subtitle: "填写文案 · 选择形象与音色 · GPU 生成口播视频", onBack: onBack)
                    StudioFlowHeaderView(
                        steps: ["填写文案", "选择形象", "生成视频", "成片"],
                        activeStep: !resultUrl.isEmpty ? 3 : (busy ? 2 : (text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0 : 1)),
                        statusText: busy ? "生成中" : (!resultUrl.isEmpty ? "已成片" : (text.isEmpty ? "待填写文案" : "已填写文案")),
                        onNewProject: onNewProject,
                        onStatusClick: { startGenerate() },
                        onStepClick: { _ in }
                    )
                    if !store.isLoggedIn {
                        FeatureGuestBannerView(onShowLogin: onShowLogin)
                    }

                    RealCard("数字人形象") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(avatars.indices, id: \.self) { idx in
                                    let a = avatars[idx]
                                    let id = rfStr(a, "id")
                                    let selected = id == avatarId
                                    Button {
                                        if !busy {
                                            avatarId = id
                                            let dv = rfStr(a, "default_voice")
                                            if voices.contains(where: { $0.0 == dv }) { voice = dv }
                                        }
                                    } label: {
                                        VStack(spacing: 4) {
                                            let thumb = rfResolve(rfStr(a, "thumb", "image", "cover"))
                                            AsyncImage(url: URL(string: thumb)) { phase in
                                                if let img = phase.image {
                                                    img.resizable().scaledToFill()
                                                } else {
                                                    Image(systemName: "person.crop.circle.fill")
                                                        .font(.system(size: 30))
                                                        .foregroundColor(AijuTheme.textSecondary)
                                                }
                                            }
                                            .frame(width: 84, height: 84)
                                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                            Text(rfStr(a, "name").isEmpty ? id : rfStr(a, "name"))
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundColor(AijuTheme.text)
                                            Text(rfStr(a, "tag"))
                                                .font(.system(size: 9))
                                                .foregroundColor(AijuTheme.textSecondary)
                                                .lineLimit(1)
                                        }
                                        .padding(8)
                                        .frame(width: 102)
                                        .background(selected ? AijuTheme.primarySoft.opacity(0.65) : AijuTheme.surface)
                                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(selected ? AijuTheme.primary.opacity(0.55) : AijuTheme.line.opacity(0.6), lineWidth: selected ? 1.5 : 1))
                                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(busy)
                                }
                            }
                        }
                    }

                    RealCard("口播文案", subtitle: "支持 1–600 字") {
                        AijuTextEditor(text: $text, placeholder: "请输入口播文案…", minHeight: 110)
                            .disabled(busy)
                        HStack {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(samples.indices, id: \.self) { idx in
                                        Button(samples[idx].0) {
                                            if !busy { text = samples[idx].1 }
                                        }
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(AijuTheme.primary)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(AijuTheme.primarySoft.opacity(0.6))
                                        .clipShape(Capsule())
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            Spacer()
                            Text("\(text.count) / 600")
                                .font(.system(size: 11))
                                .foregroundColor(text.count > 600 ? Color(hex: "B42318") : AijuTheme.textSecondary)
                        }
                        Text("主播音色")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                        PickerBoxView(selectedValue: voice, options: voices.map { PickerOption(value: $0.0, label: $0.1) }, onSelect: { voice = $0 })
                            .disabled(busy)
                        Text("画面比例")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                        PickerBoxView(selectedValue: ratio, options: ratios.map { PickerOption(value: $0.0, label: $0.1) }, onSelect: { ratio = $0 })
                            .disabled(busy)
                        if !statusText.isEmpty {
                            Text(statusText)
                                .font(.system(size: 12))
                                .foregroundColor(statusText.contains("失败") ? Color(hex: "B42318") : AijuTheme.textSecondary)
                        }
                        Button(busy ? "正在生成口播视频…" : "生成口播视频") { startGenerate() }
                            .buttonStyle(AijuPrimaryButtonStyle())
                            .disabled(!store.isLoggedIn || busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .opacity(store.isLoggedIn && !busy && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 1 : 0.45)
                    }

                    if !resultUrl.isEmpty {
                        RealCard("成片", subtitle: "数字人口播视频已生成") {
                            DemoVideoPlayerView(urlString: resultUrl)
                            HStack(spacing: 8) {
                                Button("打开 / 下载视频") {
                                    if let u = URL(string: resultUrl) { UIApplication.shared.open(u) }
                                }
                                .buttonStyle(AijuPrimaryButtonStyle())
                                Button("复制链接") {
                                    UIPasteboard.general.string = resultUrl
                                    toast("视频链接已复制")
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
        .task { await loadAvatars() }
        .onDisappear {
            pollTask?.cancel()
            pollTask = nil
        }
    }
}
