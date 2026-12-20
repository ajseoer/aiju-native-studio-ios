import SwiftUI
import Combine

struct StudioFlowHeaderView: View {
    let steps: [String]
    let activeStep: Int
    let statusText: String
    let onNewProject: () -> Void
    var onStatusClick: (() -> Void)? = nil
    var onStepClick: ((Int) -> Void)? = nil

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(steps.indices, id: \.self) { index in
                    let label = steps[index]
                    let active = index == activeStep
                    Button {
                        onStepClick?(index)
                    } label: {
                        Text(label)
                            .font(.system(size: 12, weight: active ? .bold : .medium))
                            .foregroundColor(active ? AijuTheme.primary : AijuTheme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 3)
                            .background(active ? AijuTheme.primary.opacity(0.12) : AijuTheme.surface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(active ? AijuTheme.primary.opacity(0.4) : AijuTheme.line.opacity(0.6), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(onStepClick == nil)
                }
            }
            HStack(spacing: 8) {
                Button {
                    onNewProject()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text("新建项目")
                    }
                }
                .buttonStyle(AijuPrimaryButtonStyle())

                Button {
                    onStatusClick?()
                } label: {
                    Text(statusText)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(AijuTheme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(AijuTheme.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(AijuTheme.line.opacity(0.8), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(onStatusClick == nil)
            }
        }
        .padding(8)
        .aijuCard(radius: 16)
    }
}

struct FeatureGuestBannerView: View {
    let onShowLogin: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text("游客模式：请先登录后使用")
                .font(.system(size: 12))
                .foregroundColor(Color(hex: "7A2308"))
            Spacer()
            Button("登录") { onShowLogin() }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(AijuTheme.primary)
                .buttonStyle(.plain)
        }
        .padding(10)
        .background(AijuTheme.primarySoft.opacity(0.7))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct InfoNoteCardView: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("i")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(hex: "3C6E9E"))
                .frame(width: 20, height: 20)
                .background(Color(hex: "E3EFF8"))
                .clipShape(Circle())
            Text(text)
                .font(.system(size: 11))
                .foregroundColor(AijuTheme.infoText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(AijuTheme.infoBg)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(AijuTheme.infoLine, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct FeatureScreenView: View {
    @EnvironmentObject var store: StudioStore
    let feature: String
    let onBack: () -> Void
    let onHome: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void
    let onNavigate: (String) -> Void
    let onOpenTab: (Int) -> Void

    var body: some View {
        Group {
            switch feature {
            case "项目管理":
                ProjectsFeatureView(onBack: onBack, onNewProject: onNewProject, onProjectSelected: onHome)
            case "会员充值":
                MemberFeatureView(onBack: onBack, onShowLogin: onShowLogin)
            case "开户代理":
                AgentFeatureView(onBack: onBack, onShowLogin: onShowLogin)
            case "AI翻唱工坊":
                VoiceFeatureView(onBack: onBack, onNewProject: onNewProject, onShowLogin: onShowLogin)
            case "AI直播工坊":
                LiveFeatureView(onBack: onBack, onNewProject: onNewProject, onShowLogin: onShowLogin)
            case "AI视频工坊":
                VideoStudioFeatureView(onBack: onBack, onOpenTab: onOpenTab, onOpenFeature: onNavigate)
            case "图生视频":
                ImageToVideoFeatureView(onBack: { onNavigate("AI视频工坊") }, onNewProject: onNewProject, onShowLogin: onShowLogin)
            case "商家带货视频":
                MerchantVideoFeatureView(onBack: { onNavigate("AI视频工坊") }, onNewProject: onNewProject, onShowLogin: onShowLogin, onOpenTab: onOpenTab)
            case "动作复刻":
                MotionCloneFeatureView(onBack: { onNavigate("AI视频工坊") }, onNewProject: onNewProject, onShowLogin: onShowLogin)
            case "画质修复":
                VideoRepairFeatureView(onBack: { onNavigate("AI视频工坊") }, onNewProject: onNewProject, onShowLogin: onShowLogin)
            case "智能剪辑":
                SmartEditFeatureView(onBack: { onNavigate("AI视频工坊") }, onNewProject: onNewProject, onShowLogin: onShowLogin)
            case "数字人口播":
                DigitalHumanFeatureView(onBack: { onNavigate("AI视频工坊") }, onNewProject: onNewProject, onShowLogin: onShowLogin)
            default:
                ScrollView {
                    EmptyHintView(text: "暂未找到该功能页面。")
                        .padding(12)
                }
                .background(AijuTheme.bg)
            }
        }
    }
}

struct ProjectsFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onProjectSelected: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                VStack(spacing: 8) {
                    HStack {
                        Text("全部")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(AijuTheme.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(AijuTheme.primarySoft.opacity(0.55))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(AijuTheme.primary.opacity(0.35), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    HStack(spacing: 8) {
                        Button {
                            onNewProject()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                Text("新建项目")
                            }
                        }
                        .buttonStyle(AijuPrimaryButtonStyle())
                        Text("共 \(store.projects.count) 个项目")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(AijuTheme.text)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(AijuTheme.surface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(AijuTheme.line.opacity(0.8), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
                .padding(8)
                .aijuCard(radius: 16)

                if store.projects.isEmpty {
                    Text("还没有项目，去对应功能页新建一个。")
                        .font(.system(size: 14))
                        .foregroundColor(AijuTheme.textSecondary)
                        .padding(.top, 150)
                } else {
                    ForEach(store.projects) { project in
                        let selected = project.id == store.selectedProjectID
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(project.name)
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(AijuTheme.text)
                                    .lineLimit(1)
                                Text(project.isDemo ? "内置示例 · 只读" : "本地项目 · 可编辑")
                                    .font(.system(size: 11))
                                    .foregroundColor(AijuTheme.textSecondary)
                            }
                            Spacer()
                            if !project.isDemo && store.isLoggedIn {
                                Button {
                                    store.deleteProject(project.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 15))
                                        .foregroundColor(AijuTheme.textSecondary)
                                        .frame(width: 34, height: 34)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 12)
                        .background(selected ? AijuTheme.primarySoft.opacity(0.55) : AijuTheme.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(selected ? AijuTheme.primary.opacity(0.3) : AijuTheme.line.opacity(0.45), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            store.selectProject(project.id)
                            onProjectSelected()
                        }
                    }
                }
            }
            .padding(12)
        }
        .background(AijuTheme.bg)
    }
}

struct MemberMetricTileView: View {
    let title: String
    let value: String
    let hint: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(AijuTheme.textSecondary)
            Text(value)
                .font(.system(size: 17, weight: .heavy))
                .foregroundColor(AijuTheme.text)
            Text(hint)
                .font(.system(size: 10))
                .foregroundColor(AijuTheme.textSecondary)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aijuCard(radius: 14)
    }
}

struct MemberFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onShowLogin: () -> Void
    @State private var selectedPlan = "月卡"
    @State private var selectedTab = 1

    private let plans: [(String, String, String)] = [
        ("7 天体验", "¥0", "本地体验，适合先熟悉 Agent 创作"),
        ("月卡", "¥39", "本地演示套餐"),
        ("季卡", "¥99", "本地演示套餐"),
        ("年卡", "¥299", "本地演示套餐")
    ]
    private let pointPacks: [(String, String, String)] = [
        ("100 积分", "¥10", "适合轻度体验"),
        ("500 积分", "¥45", "适合日常创作"),
        ("1200 积分", "¥99", "适合高频生成")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("充值中心")
                        .font(.system(size: 17, weight: .heavy))
                    Text("App 内本地充值演示：积分与会员开通均在本地完成，不产生真实扣费。")
                        .font(.system(size: 12))
                        .foregroundColor(AijuTheme.textSecondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard()

                HStack(spacing: 8) {
                    MemberMetricTileView(title: "🪙 积分余额", value: store.isMember ? "300" : "0", hint: "可用于生成")
                    MemberMetricTileView(title: "👑 会员状态", value: store.isMember ? "体验会员" : "普通用户", hint: store.isMember ? "本地演示已开通" : "未开通")
                }
                HStack(spacing: 8) {
                    MemberMetricTileView(title: "💳 积分获取", value: "按需", hint: "充值或开通会员获得")
                    MemberMetricTileView(title: "🔥 消耗规则", value: "按次", hint: "生成内容按需消耗")
                }

                HStack(spacing: 8) {
                    ChoiceChipView(label: "积分充值", selected: selectedTab == 0) { selectedTab = 0 }
                    ChoiceChipView(label: "会员订阅", selected: selectedTab == 1) { selectedTab = 1 }
                }

                Text(selectedTab == 0 ? "积分充值 · 按需购买积分" : "会员订阅 · 开通会员权益")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AijuTheme.textSecondary)

                let items = selectedTab == 0 ? pointPacks : plans
                ForEach(items.indices, id: \.self) { planIndex in
                    let plan = items[planIndex]
                    let selected = selectedPlan == plan.0
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(plan.0)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(AijuTheme.text)
                            Text(plan.2)
                                .font(.system(size: 11))
                                .foregroundColor(AijuTheme.textSecondary)
                        }
                        Spacer()
                        Text(plan.1)
                            .font(.system(size: 17, weight: .heavy))
                            .foregroundColor(AijuTheme.primary)
                    }
                    .padding(13)
                    .background(selected ? AijuTheme.primarySoft.opacity(0.4) : AijuTheme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(selected ? AijuTheme.primary.opacity(0.45) : AijuTheme.line.opacity(0.5), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(Rectangle())
                    .onTapGesture { selectedPlan = plan.0 }
                }

                if !store.isLoggedIn {
                    Button("先登录") { onShowLogin() }
                        .buttonStyle(AijuOutlineButtonStyle())
                }

                Button(store.isMember ? "已开通本地体验会员" : "开通「\(selectedPlan)」本地体验会员") {
                    store.activateLocalMembership()
                }
                .buttonStyle(AijuPrimaryButtonStyle())
                .disabled(!store.isLoggedIn || store.isMember)
                .opacity(store.isLoggedIn && !store.isMember ? 1 : 0.45)

                Text("本地体验会员仅在 App 内演示权限，不产生真实扣费。")
                    .font(.system(size: 11))
                    .foregroundColor(AijuTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(12)
        }
        .background(AijuTheme.bg)
    }
}

struct AgentStatChipView: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(AijuTheme.textSecondary)
            Text(value)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(AijuTheme.text)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .aijuCard(radius: 12)
    }
}

struct AgentFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onShowLogin: () -> Void
    @State private var name = ""
    @State private var contact = ""
    @State private var phone = ""
    @State private var wechat = ""
    @State private var region = ""
    @State private var level = "普通代理"
    @State private var note = ""
    @State private var submitted = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("开户代理")
                        .font(.system(size: 17, weight: .heavy))
                    Text("代理开户、推广赚钱、提现申请与管理；客户通过推广链接注册并充值后记录提成（本地演示）。")
                        .font(.system(size: 12))
                        .foregroundColor(AijuTheme.textSecondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard()

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        AgentStatChipView(label: "我的代理", value: submitted ? "1" : "0")
                        AgentStatChipView(label: "启用中", value: submitted ? "1" : "0")
                        AgentStatChipView(label: "已停用", value: "0")
                        AgentStatChipView(label: "累计提成", value: "¥0.00")
                        AgentStatChipView(label: "可提现", value: "¥0.00")
                        AgentStatChipView(label: "提现中", value: "¥0.00")
                    }
                }

                VStack(alignment: .leading, spacing: 9) {
                    Text("新增代理开户")
                        .font(.system(size: 15, weight: .bold))
                    Text("填写代理信息后点击「确认开户」，生成唯一代理编号和推广链接。")
                        .font(.system(size: 12))
                        .foregroundColor(AijuTheme.textSecondary)
                    AijuTextField(title: "代理名称（必填）", text: $name).disabled(submitted || !store.isLoggedIn)
                    AijuTextField(title: "联系人", text: $contact).disabled(submitted || !store.isLoggedIn)
                    HStack(spacing: 8) {
                        AijuTextField(title: "手机号", text: $phone).disabled(submitted || !store.isLoggedIn)
                        AijuTextField(title: "微信号", text: $wechat).disabled(submitted || !store.isLoggedIn)
                    }
                    AijuTextField(title: "地区", text: $region).disabled(submitted || !store.isLoggedIn)
                    Text("代理级别")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    HStack(spacing: 8) {
                        ForEach(["普通代理", "高级代理", "区域代理"], id: \.self) { item in
                            ChoiceChipView(label: item, selected: level == item) { level = item }
                        }
                    }
                    AijuTextEditor(text: $note, placeholder: "备注", minHeight: 64).disabled(submitted || !store.isLoggedIn)
                    Button(submitted ? "已确认开户" : "确认开户") {
                        submitted = true
                    }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(!store.isLoggedIn || name.trimmingCharacters(in: .whitespaces).isEmpty || submitted)
                    .opacity(store.isLoggedIn && !name.trimmingCharacters(in: .whitespaces).isEmpty && !submitted ? 1 : 0.45)
                    if !store.isLoggedIn {
                        Button("先登录") { onShowLogin() }
                            .buttonStyle(AijuOutlineButtonStyle())
                    }
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 16)

                VStack(alignment: .leading, spacing: 6) {
                    Text("我的代理账户")
                        .font(.system(size: 15, weight: .bold))
                    if !submitted {
                        Text("填写代理信息并点击「确认开户」后，这里会显示代理编号和推广链接。")
                            .font(.system(size: 12))
                            .foregroundColor(AijuTheme.textSecondary)
                    } else {
                        let code = String(format: "%06d", abs(name.hashValue) % 900000 + 100000)
                        Text("代理名称：\(name)\n联系人：\(contact.isEmpty ? "-" : contact) · \(phone.isEmpty ? "-" : phone)\n代理级别：\(level)\n代理编号：AGT-\(code)\n推广链接：https://ainiseo.com/aiju/studio/?ref=agent_\(code)\n\n代理账户已登记（本地演示）。")
                            .font(.system(size: 12))
                            .foregroundColor(AijuTheme.text)
                    }
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 16)
            }
            .padding(12)
        }
        .background(AijuTheme.bg)
    }
}

struct VoiceFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void

    @State private var step = 0
    @State private var voiceSample = ""
    @State private var recording = false
    @State private var songs: [String] = []
    @State private var selectedSong = ""
    @State private var typeMode = "唱歌 / 音乐（保留音高）"
    @State private var execMode = "云端 GPU · TecMZ"
    @State private var showLinkInput = false
    @State private var linkInput = ""
    @State private var onlineHint = ""
    @State private var generating = false
    @State private var result: String? = nil

    private var statusText: String {
        if step == 3 { return "已合成" }
        if voiceSample.isEmpty { return "待录制音色" }
        if selectedSong.isEmpty { return "待选择歌曲" }
        return "准备合成"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                StudioFlowHeaderView(
                    steps: ["录制音色", "选择歌曲", "合成翻唱", "成片"],
                    activeStep: step,
                    statusText: statusText,
                    onNewProject: onNewProject,
                    onStepClick: { step = $0 }
                )

                if !store.isLoggedIn {
                    FeatureGuestBannerView(onShowLogin: onShowLogin)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("AI 翻唱")
                        .font(.system(size: 24, weight: .heavy))
                        .foregroundColor(AijuTheme.text)
                    Text("AI 翻唱 / 歌声合成 / 声音克隆翻唱：先录一段你的声音完成音色采样，之后在曲库点一首原唱歌曲，AI 就用你的音色合成演唱，完成后点击播放试听。")
                        .font(.system(size: 12))
                        .foregroundColor(AijuTheme.textSecondary)
                    HStack(spacing: 6) {
                        ForEach(["歌声合成", "声音克隆翻唱", "曲库点歌"], id: \.self) { tag in
                            Text(tag)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(AijuTheme.text)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(AijuTheme.surface)
                                .overlay(Capsule().stroke(AijuTheme.line.opacity(0.7), lineWidth: 1))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(.top, 4)
                }

                VStack(alignment: .leading, spacing: 9) {
                    Text("① 录制音色样本")
                        .font(.system(size: 15, weight: .bold))
                    Text("想翻唱歌曲，建议录 10–30 秒你唱歌的声音（带感情、安静环境、无伴奏）；AI 会学习你的音色和唱法，比说话样本更自然、不容易平淡。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                    Text(voiceSample.isEmpty ? "未录制" : voiceSample)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(AijuTheme.text)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(AijuTheme.surfaceVariant.opacity(0.7))
                        .clipShape(Capsule())
                    HStack(spacing: 8) {
                        Button(recording ? "录制中…" : "● 录制音色") {
                            guard store.isLoggedIn, !recording else { return }
                            recording = true
                            Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 1_200_000_000)
                                recording = false
                                voiceSample = "我的音色样本（已录制）"
                            }
                        }
                        .buttonStyle(AijuOutlineButtonStyle())
                        .disabled(!store.isLoggedIn || recording)
                        .opacity(store.isLoggedIn && !recording ? 1 : 0.5)

                        Button("上传音色样本") {
                            guard store.isLoggedIn else { return }
                            voiceSample = "已上传音色样本.m4a"
                        }
                        .buttonStyle(AijuOutlineButtonStyle())
                        .disabled(!store.isLoggedIn)
                        .opacity(store.isLoggedIn ? 1 : 0.5)
                    }
                    Text(voiceSample.isEmpty ? "还没有音色样本。录一段 10-30 秒自己的声音，AI 用它学习你的音色。" : "当前音色样本：\(voiceSample)")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 16)

                VStack(alignment: .leading, spacing: 8) {
                    Text("② 从曲库选择原唱歌曲")
                        .font(.system(size: 15, weight: .bold))
                    Text("点一首原唱，AI 会用你的音色合成演唱；曲库没有合适的，上传原唱或把文件拖进来。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                    HStack(spacing: 8) {
                        Button("🔗 从链接添加") { showLinkInput.toggle() }
                            .buttonStyle(AijuOutlineButtonStyle())
                            .disabled(!store.isLoggedIn)
                            .opacity(store.isLoggedIn ? 1 : 0.5)
                        Button("上传原唱") {
                            guard store.isLoggedIn else { return }
                            let title = "上传原唱 \(songs.count + 1).mp3"
                            if !songs.contains(title) { songs.append(title) }
                            selectedSong = title
                        }
                        .buttonStyle(AijuOutlineButtonStyle())
                        .disabled(!store.isLoggedIn)
                        .opacity(store.isLoggedIn ? 1 : 0.5)
                    }
                    if showLinkInput {
                        HStack(spacing: 7) {
                            AijuTextField(title: "粘贴歌曲链接 / 歌名", text: $linkInput)
                            Button("添加") {
                                let title = linkInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "链接歌曲 \(songs.count + 1)" : linkInput.trimmingCharacters(in: .whitespacesAndNewlines)
                                if !songs.contains(title) { songs.append(title) }
                                selectedSong = title
                                linkInput = ""
                                showLinkInput = false
                            }
                            .buttonStyle(AijuPrimaryButtonStyle())
                            .frame(width: 64)
                            .disabled(!store.isLoggedIn)
                        }
                    }
                    Text("去第三方找歌：")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(["网易云音乐", "QQ音乐", "酷狗", "音乐查搜歌"], id: \.self) { label in
                                Button {
                                    if label == "音乐查搜歌" {
                                        onlineHint = "在线搜歌：可先在曲库上方「从链接添加」或「上传原唱」（本地演示不跳转网页）。"
                                    } else {
                                        onlineHint = "已选择 \(label) 找歌（本地演示不跳转网页），找到后请上传授权音频。"
                                    }
                                } label: {
                                    Text(label)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(AijuTheme.text)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(AijuTheme.surface)
                                        .overlay(Capsule().stroke(AijuTheme.line.opacity(0.7), lineWidth: 1))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    Text("输入歌名后点酷狗，会直接打开酷狗搜索结果；合成仍需上传授权音频。")
                        .font(.system(size: 10))
                        .foregroundColor(AijuTheme.textSecondary)
                    if !onlineHint.isEmpty {
                        Text(onlineHint)
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.primary)
                    }
                    if songs.isEmpty {
                        VStack(spacing: 5) {
                            Text("♪")
                                .font(.system(size: 26))
                                .foregroundColor(AijuTheme.textSecondary)
                            Text("曲库还没有歌")
                                .font(.system(size: 13, weight: .bold))
                            Text("上传一首原唱（MP3 / WAV / M4A），或把歌曲文件拖到这里；也可以从链接添加任意歌曲。上传后点歌曲卡片即可选用。")
                                .font(.system(size: 11))
                                .foregroundColor(AijuTheme.textSecondary)
                                .multilineTextAlignment(.center)
                            Button("上传原唱") {
                                guard store.isLoggedIn else { return }
                                let title = "上传原唱 1.mp3"
                                songs.append(title)
                                selectedSong = title
                            }
                            .buttonStyle(AijuOutlineButtonStyle())
                            .frame(width: 130)
                            .disabled(!store.isLoggedIn)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity)
                        .background(AijuTheme.surfaceVariant.opacity(0.35))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else {
                        VStack(spacing: 6) {
                            ForEach(songs, id: \.self) { title in
                                let selected = selectedSong == title
                                Button {
                                    selectedSong = title
                                } label: {
                                    HStack(spacing: 8) {
                                        Text("♪")
                                        Text(title)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(AijuTheme.text)
                                            .lineLimit(1)
                                        Spacer()
                                        Text(selected ? "已选用" : "选用")
                                            .font(.system(size: 11))
                                            .foregroundColor(AijuTheme.primary)
                                    }
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 9)
                                    .background(selected ? AijuTheme.primarySoft.opacity(0.4) : AijuTheme.surface)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .stroke(selected ? AijuTheme.primary.opacity(0.4) : AijuTheme.line.opacity(0.5), lineWidth: 1)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    Text("曲库保存在你的账号里，换设备登录也能看到。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 16)

                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text("③ 合成翻唱")
                            .font(.system(size: 15, weight: .bold))
                        Spacer()
                        Text("云端同步已开启")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(AijuTheme.green)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(AijuTheme.greenSoft)
                            .clipShape(Capsule())
                    }
                    if selectedSong.isEmpty {
                        Text("还没有选歌。")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(AijuTheme.primary)
                        Text("先从上面曲库点一首原唱。")
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.textSecondary)
                    } else {
                        Text("已选原唱：\(selectedSong)")
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.textSecondary)
                    }
                    Text("类型")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    PickerBoxView(
                        selectedValue: typeMode,
                        options: ["说话 / 对白", "唱歌 / 音乐（清唱）", "唱歌 / 音乐（保留音高）"].map { PickerOption(value: $0, label: $0) },
                        onSelect: { typeMode = $0 }
                    )
                    .disabled(!store.isLoggedIn || generating)
                    Text("执行方式")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    PickerBoxView(
                        selectedValue: execMode,
                        options: ["云端 GPU · TecMZ", "第三方：等待提交"].map { PickerOption(value: $0, label: $0) },
                        onSelect: { execMode = $0 }
                    )
                    .disabled(!store.isLoggedIn || generating)
                    Button(generating ? "正在生成 AI 翻唱…" : "生成 AI 翻唱") {
                        guard store.isLoggedIn, !generating, !voiceSample.isEmpty, !selectedSong.isEmpty else { return }
                        step = 2
                        generating = true
                        result = nil
                        let sampleName = voiceSample
                        let songName = selectedSong
                        let typeName = typeMode
                        let execName = execMode
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 1_200_000_000)
                            generating = false
                            result = "成片 · AI 翻唱合成完成（本地演示）\n音色样本：\(sampleName)\n原唱歌曲：\(songName)\n类型：\(typeName)\n执行方式：\(execName)\n状态：合成完成，可继续在 App 内创作。"
                            step = 3
                        }
                    }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(!store.isLoggedIn || generating || voiceSample.isEmpty || selectedSong.isEmpty)
                    .opacity(store.isLoggedIn && !generating && !voiceSample.isEmpty && !selectedSong.isEmpty ? 1 : 0.45)
                    Text("积分消耗：8 积分/次（云端 GPU 成本价，失败自动退）。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                    if voiceSample.isEmpty || selectedSong.isEmpty {
                        Text("请先完成音色样本并选择一首原唱歌曲。")
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.textSecondary)
                    }
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 16)

                if let result = result {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("成片")
                            .font(.system(size: 15, weight: .bold))
                        Text(result)
                            .font(.system(size: 12))
                            .foregroundColor(AijuTheme.text)
                    }
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .aijuCard(radius: 16)
                }
            }
            .padding(12)
        }
        .background(AijuTheme.bg)
    }
}

struct LiveMetricTileView: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(AijuTheme.textSecondary)
            Text(value)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(AijuTheme.text)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aijuCard(radius: 14)
    }
}

struct LiveFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void

    @State private var step = 0
    @State private var roomTitle = "数字人主播 · 小雅"
    @State private var scriptText = "欢迎来到直播间！今天给大家带来三部高能短剧……"
    @State private var scene = "直播间"
    @State private var liveStarted = false
    @State private var seconds = 0
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private func clock(_ total: Int) -> String {
        String(format: "%02d:%02d", total / 60, total % 60)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                StudioFlowHeaderView(
                    steps: ["实时画面", "语音播报", "推流互动", "直播剧本"],
                    activeStep: step,
                    statusText: liveStarted ? "直播中" : "待机",
                    onNewProject: onNewProject,
                    onStepClick: { step = $0 }
                )

                VStack(alignment: .leading, spacing: 8) {
                    Text(liveStarted ? "GPU 直播引擎 · 已开启（本地演示）" : "GPU 直播引擎 · 已关闭")
                        .font(.system(size: 14, weight: .bold))
                    Text(liveStarted ? "直播演练进行中，当前仅在本机运行，不产生算力费用。" : "GPU 已关闭，当前不会产生算力费用。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                    HStack(spacing: 8) {
                        Button("开始直播（开启 GPU）") {
                            guard store.isLoggedIn else { return }
                            if !liveStarted { seconds = 0 }
                            liveStarted = true
                            step = 0
                        }
                        .buttonStyle(AijuPrimaryButtonStyle())
                        .disabled(!store.isLoggedIn || liveStarted)
                        .opacity(store.isLoggedIn && !liveStarted ? 1 : 0.45)

                        Button("停止直播（关闭 GPU）") {
                            liveStarted = false
                        }
                        .buttonStyle(AijuOutlineButtonStyle())
                        .disabled(!liveStarted)
                        .opacity(liveStarted ? 1 : 0.5)
                    }
                    if !store.isLoggedIn {
                        Button("先登录") { onShowLogin() }
                            .buttonStyle(AijuOutlineButtonStyle())
                    }
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 16)

                VStack(alignment: .leading, spacing: 8) {
                    Text("LIVE PREVIEW")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Color(hex: "BFA997"))
                    HStack(spacing: 10) {
                        Text("播")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(Color(hex: "4A2A18"))
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(liveStarted ? "数字人实时画面 · \(clock(seconds))" : "数字人未开播")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                            Text(roomTitle.isEmpty ? "数字人主播 · 小雅" : roomTitle)
                                .font(.system(size: 11))
                                .foregroundColor(Color(hex: "E7D7C9"))
                        }
                        Spacer()
                    }
                    if liveStarted {
                        Text(scriptText.isEmpty ? "等待主播话术…" : scriptText)
                            .font(.system(size: 12))
                            .foregroundColor(Color(hex: "E7D7C9"))
                            .lineLimit(4)
                        Text("场景：\(scene) · 在线观众 \(128 + seconds * 3)")
                            .font(.system(size: 11))
                            .foregroundColor(Color(hex: "BFA997"))
                    } else {
                        Text("点击上方「开始直播（开启 GPU）」后开始本地直播彩排")
                            .font(.system(size: 11))
                            .foregroundColor(Color(hex: "BFA997"))
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(hex: "20120C"))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                HStack(spacing: 8) {
                    LiveMetricTileView(title: "驱动模型", value: "Wav2Lip")
                    LiveMetricTileView(title: "语音合成", value: "EdgeTTS")
                }
                HStack(spacing: 8) {
                    LiveMetricTileView(title: "渲染帧率", value: liveStarted ? "25 FPS" : "-- FPS")
                    LiveMetricTileView(title: "已输出帧", value: liveStarted ? "\(seconds * 25)" : "0")
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("直播剧本")
                        .font(.system(size: 15, weight: .bold))
                    AijuTextField(title: "直播间标题 / 主播名称", text: $roomTitle).disabled(!store.isLoggedIn)
                    AijuTextEditor(text: $scriptText, placeholder: "直播话术 / 商品介绍", minHeight: 90).disabled(!store.isLoggedIn)
                    Text("直播场景")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(["直播间", "门店", "户外", "古风场景"], id: \.self) { item in
                                ChoiceChipView(label: item, selected: scene == item) { scene = item }
                            }
                        }
                    }
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 16)
            }
            .padding(12)
        }
        .background(AijuTheme.bg)
        .onReceive(timer) { _ in
            if liveStarted { seconds += 1 }
        }
    }
}

struct VideoStudioFeatureView: View {
    let onBack: () -> Void
    let onOpenTab: (Int) -> Void
    let onOpenFeature: (String) -> Void

    private let items: [(String, String, Bool)] = [
        ("AI 短视频生成", "使用 App 内视频工作台生成视频", true),
        ("图生视频", "图片节点 · 文本节点 · 视频节点 · 成片", false),
        ("商家带货视频", "商品与脚本 · 卖点分镜 · 生成视频 · 成片", false),
        ("动作复刻", "参考视频 · 视频分镜 · 生成视频 · 成片", false),
        ("画质修复", "选择视频 · 修复设置 · 开始修复 · 成片", false),
        ("智能剪辑", "选择视频 · 剪辑设置 · 开始剪辑 · 成片", false),
        ("数字人口播", "填写文案 · 选择形象 · 生成视频 · 成片", false)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                ForEach(items.indices, id: \.self) { itemIndex in
                    let item = items[itemIndex]
                    Button {
                        if item.2 {
                            onOpenTab(3)
                        } else {
                            onOpenFeature(item.0)
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.0)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(AijuTheme.text)
                                Text(item.1)
                                    .font(.system(size: 11))
                                    .foregroundColor(AijuTheme.textSecondary)
                            }
                            Spacer()
                            Text(item.2 ? "进入 →" : "打开 →")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(AijuTheme.primary)
                        }
                        .padding(13)
                        .aijuCard(radius: 14)
                    }
                    .buttonStyle(.plain)
                }
                Text("以上功能全部在 App 内原生运行，不跳转网页。")
                    .font(.system(size: 11))
                    .foregroundColor(AijuTheme.textSecondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(AijuTheme.surfaceVariant.opacity(0.6))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(12)
        }
        .background(AijuTheme.bg)
    }
}
