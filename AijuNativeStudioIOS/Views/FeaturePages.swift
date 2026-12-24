import SwiftUI
import Combine
import UIKit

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
    @ObservedObject private var uiConfig = AppUiConfigStore.shared
    let feature: String
    let onBack: () -> Void
    let onHome: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void
    let onNavigate: (String) -> Void
    let onOpenTab: (Int) -> Void

    var body: some View {
        Group {
            if uiConfig.overridePage(feature, isAdmin: store.isAdmin) != nil {
                DynamicConfigPage(
                    pageKey: feature,
                    onBack: onBack,
                    onHome: onHome,
                    onNewProject: onNewProject,
                    onOpenTab: onOpenTab,
                    onNavigate: onNavigate,
                    onShowLogin: onShowLogin
                )
            } else {
            switch feature {
            case "项目管理":
                ProjectsFeatureView(onBack: onBack, onNewProject: onNewProject, onProjectSelected: onHome)
            case "API模型配置":
                AdminModelsFeatureView(onBack: onBack)
            case "会员充值":
                MemberFeatureView(onBack: onBack, onShowLogin: onShowLogin)
            case "会员管理":
                RealMemberAdminFeatureView(onBack: onBack, onOpenRecharge: { onNavigate("会员充值") }, onShowLogin: onShowLogin)
            case "APP广告", "APP广告代码管理":
                RealAppAdsFeatureView(onBack: onBack, onShowLogin: onShowLogin)
            case "开户代理":
                RealAgentFeatureView(onBack: onBack, onShowLogin: onShowLogin)
            case "AI翻唱工坊":
                VoiceFeatureView(onBack: onBack, onNewProject: onNewProject, onShowLogin: onShowLogin)
            case "AI直播工坊":
                RealLiveFeatureView(onBack: onBack, onNewProject: onNewProject, onShowLogin: onShowLogin)
            case "AI视频工坊":
                VideoStudioFeatureView(onBack: onBack, onOpenTab: onOpenTab, onOpenFeature: onNavigate)
            case "剧情视频":
                LongVideoFeatureView(
                    onBack: { onNavigate("AI视频工坊") },
                    onNewProject: onNewProject,
                    onShowLogin: onShowLogin,
                    onOpenHome: onHome
                )
            case "图生视频":
                RealI2vFeatureView(onBack: { onNavigate("AI视频工坊") }, onNewProject: onNewProject, onShowLogin: onShowLogin)
            case "商家带货视频":
                RealMerchantFeatureView(onBack: { onNavigate("AI视频工坊") }, onNewProject: onNewProject, onShowLogin: onShowLogin, onOpenTab: onOpenTab)
            case "动作复刻":
                RealMotionCloneFeatureView(onBack: { onNavigate("AI视频工坊") }, onNewProject: onNewProject, onShowLogin: onShowLogin)
            case "画质修复":
                VideoRepairFeatureView(onBack: { onNavigate("AI视频工坊") }, onNewProject: onNewProject, onShowLogin: onShowLogin)
            case "智能剪辑":
                RealSmartEditFeatureView(onBack: { onNavigate("AI视频工坊") }, onNewProject: onNewProject, onShowLogin: onShowLogin)
            case "数字人口播":
                RealDigitalHumanFeatureView(onBack: { onNavigate("AI视频工坊") }, onNewProject: onNewProject, onShowLogin: onShowLogin)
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
}

private struct DirProjectItem: Identifiable {
    let id: String
    let kind: String
    let name: String
    let status: String
    let tone: String
    let detail: String
    let mediaUrl: String
    let isVideo: Bool
    let updated: Int64
    var isDemo: Bool = false
    var canEdit: Bool = false
    var canDelete: Bool = true
    var modeLabel: String = ""
    var ratio: String = "9:16"
    var seconds: Int = 0
    var isCloud: Bool = false
}

private struct DirGroupItem: Identifiable {
    let id: String
    let label: String
    let items: [DirProjectItem]
}

private let dirGroupOrder: [(String, String)] = [
    ("cover", "AI翻唱"),
    ("i2v", "图生视频"),
    ("edit", "视频剪辑"),
    ("dance", "视频复刻"),
    ("long", "剧情视频"),
    ("merchant", "商家视频")
]

struct ProjectsFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onProjectSelected: () -> Void

    private let defaults = UserDefaults.standard
    private let coverHistoryKey = "aiju_cover_history_local"
    private let coverStateKey = "aiju_cover_state_local"

    @State private var activeKind = "all"
    @State private var groups: [DirGroupItem] = []
    @State private var pendingDelete: DirProjectItem?
    @State private var pendingRename: DirProjectItem?
    @State private var renameText = ""
    @State private var preview: DirProjectItem?
    @State private var toastText: String?
    @State private var cloudItems: [String: [DirProjectItem]] = [:]

    private var total: Int { groups.reduce(0) { $0 + $1.items.count } }
    private var visibleGroups: [DirGroupItem] {
        activeKind == "all" ? groups : groups.filter { $0.id == activeKind }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("项目目录")
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundColor(AijuTheme.text)
                    Text("按实际项目类型自动分类；点分类筛选，点卡片直接进入对应项目。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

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

                    Text("共 \(total) 个项目")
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

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        dirTabChip(label: "全部", count: total, selected: activeKind == "all") { activeKind = "all" }
                        ForEach(groups) { g in
                            dirTabChip(label: g.label, count: g.items.count, selected: activeKind == g.id) { activeKind = g.id }
                        }
                    }
                    .padding(.vertical, 2)
                }

                if visibleGroups.isEmpty {
                    Text("还没有项目，去对应功能页新建一个。")
                        .font(.system(size: 14))
                        .foregroundColor(AijuTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 140)
                } else {
                    ForEach(visibleGroups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(group.label)
                                    .font(.system(size: 17, weight: .heavy))
                                    .foregroundColor(AijuTheme.text)
                                Spacer()
                                Text("\(group.items.count) 个项目")
                                    .font(.system(size: 11))
                                    .foregroundColor(AijuTheme.textSecondary)
                            }
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                                ForEach(group.items) { item in
                                    dirCard(item)
                                }
                            }
                        }
                        .padding(.top, 4)
                    }
                }
            }
            .padding(12)
        }
        .background(AijuTheme.bg)
        .onAppear { reload() }
        .onChange(of: store.projects) { _ in reload() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task { await loadCloud() }
        }
        .alert("删除项目", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )) {
            Button("确认删除", role: .destructive) {
                if let target = pendingDelete {
                    pendingDelete = nil
                    deleteItem(target)
                }
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        } message: {
            Text(deleteMessage(pendingDelete))
        }
        .alert("编辑剧名", isPresented: Binding(
            get: { pendingRename != nil },
            set: { if !$0 { pendingRename = nil } }
        )) {
            TextField("剧名", text: $renameText)
            Button("确定") {
                if let target = pendingRename {
                    let newName = renameText
                    pendingRename = nil
                    renameItem(target, newName)
                }
            }
            Button("取消", role: .cancel) { pendingRename = nil }
        } message: {
            Text("编辑剧名（显示在项目卡片上）")
        }
        .sheet(item: $preview) { item in
            DirPreviewSheet(item: item, onToast: { showToast($0) })
        }
        .refreshable { await loadCloud() }
        .task(id: store.isLoggedIn) { await loadCloud() }
        .overlay(alignment: .bottom) {
            if let t = toastText {
                Text(t)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.78))
                    .clipShape(Capsule())
                    .padding(.bottom, 20)
            }
        }
    }

    @ViewBuilder
    private func dirTabChip(label: String, count: Int, selected: Bool, onClick: @escaping () -> Void) -> some View {
        Button(action: onClick) {
            HStack(spacing: 5) {
                Text(label)
                    .font(.system(size: 12, weight: selected ? .bold : .medium))
                Text("\(count)")
                    .font(.system(size: 11, weight: .bold))
            }
            .foregroundColor(selected ? AijuTheme.primary : AijuTheme.textSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(selected ? AijuTheme.primarySoft.opacity(0.75) : AijuTheme.surface)
            .overlay(
                Capsule().stroke(selected ? AijuTheme.primary.opacity(0.45) : AijuTheme.line.opacity(0.7), lineWidth: 1)
            )
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func dirCard(_ item: DirProjectItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                LinearGradient(
                    colors: [AijuTheme.primarySoft.opacity(0.75), AijuTheme.surfaceVariant.opacity(0.8)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Text(dirIcon(item.kind))
                    .font(.system(size: 30))
                VStack {
                    HStack {
                        Spacer()
                        if item.canEdit {
                            dirSmallButton("✎") {
                                renameText = item.name
                                pendingRename = item
                            }
                        }
                        if item.canDelete {
                            dirSmallButton("🗑") {
                                pendingDelete = item
                            }
                        }
                    }
                    Spacer()
                }
                .padding(5)
            }
            .frame(height: 82)

            VStack(alignment: .leading, spacing: 5) {
                Text(item.name)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(AijuTheme.text)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, minHeight: 38, alignment: .topLeading)
                HStack(spacing: 6) {
                    dirStatusBadge(item.status, tone: item.tone)
                    if !item.detail.isEmpty {
                        Text(item.detail)
                            .font(.system(size: 10))
                            .foregroundColor(AijuTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
        }
        .background(AijuTheme.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(AijuTheme.line.opacity(0.55), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
        .contentShape(Rectangle())
        .onTapGesture { openItem(item) }
    }

    @ViewBuilder
    private func dirSmallButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(AijuTheme.textSecondary)
                .frame(width: 26, height: 26)
                .background(AijuTheme.surface.opacity(0.9))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(AijuTheme.line.opacity(0.55), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func dirStatusBadge(_ text: String, tone: String) -> some View {
        let color: Color = {
            switch tone {
            case "ok": return AijuTheme.green
            case "run": return AijuTheme.blue
            case "fail": return Color(hex: "B42318")
            default: return Color(hex: "8A5A00")
            }
        }()
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
    }

    private func dirIcon(_ kind: String) -> String {
        switch kind {
        case "cover": return "🎵"
        case "i2v": return "🎬"
        case "edit": return "✂️"
        case "dance": return "🎞️"
        case "merchant": return "🛍️"
        default: return "📖"
        }
    }

    private func modeLabel(_ mode: String) -> String {
        switch mode {
        case "speech": return "说话"
        case "acapella": return "清唱"
        default: return "唱歌"
        }
    }

    private func resolveUrl(_ raw: String) -> String {
        let u = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if u.isEmpty { return "" }
        if u.hasPrefix("http://") || u.hasPrefix("https://") { return u }
        if u.hasPrefix("//") { return "https:" + u }
        if u.hasPrefix("/") { return "https://ainiseo.com" + u }
        return "https://ainiseo.com/" + u
    }

    private func reload() {
        groups = loadGroups()
        if activeKind != "all" && !groups.contains(where: { $0.id == activeKind }) {
            activeKind = "all"
        }
    }

    private func loadGroups() -> [DirGroupItem] {
        var byKind: [String: [DirProjectItem]] = [:]

        // AI翻唱
        var coverItems: [VoiceCoverHistoryItem] = []
        if let data = defaults.data(forKey: coverHistoryKey),
           let decoded = try? JSONDecoder().decode([VoiceCoverHistoryItem].self, from: data) {
            coverItems = decoded
        }
        if coverItems.isEmpty, let data = defaults.data(forKey: coverStateKey),
           let st = try? JSONDecoder().decode(VoiceState.self, from: data),
           let res = st.result, !res.url.isEmpty {
            coverItems = [VoiceCoverHistoryItem(
                id: "cover_current",
                url: res.url,
                video: res.video,
                title: res.title.isEmpty ? "AI翻唱" : res.title,
                mode: st.mode,
                updated: st.updated
            )]
        }
        for item in coverItems where !item.url.isEmpty {
            let full = resolveUrl(item.url)
            byKind["cover", default: []].append(DirProjectItem(
                id: item.id,
                kind: "cover",
                name: item.title.isEmpty ? "AI翻唱" : item.title,
                status: "已生成",
                tone: "ok",
                detail: modeLabel(item.mode),
                mediaUrl: full,
                isVideo: item.video,
                updated: item.updated,
                canEdit: false,
                canDelete: true,
                modeLabel: modeLabel(item.mode)
            ))
        }

        // 剧情视频 / 商家视频（本地短剧项目）
        for p in store.projects {
            let merchant = p.name.contains("带货视频") || p.name.hasSuffix("带货")
            byKind[merchant ? "merchant" : "long", default: []].append(DirProjectItem(
                id: p.id,
                kind: merchant ? "merchant" : "long",
                name: p.name.isEmpty ? "未命名项目" : p.name,
                status: p.isDemo ? "只读示例" : "已保存",
                tone: p.isDemo ? "wait" : "ok",
                detail: p.isDemo ? "内置示例 · 只读" : "短剧项目",
                mediaUrl: "",
                isVideo: false,
                updated: Int64(p.updatedAt.timeIntervalSince1970 * 1000),
                isDemo: p.isDemo,
                canEdit: !p.isDemo,
                canDelete: !p.isDemo
            ))
        }

        for (kind, items) in cloudItems {
            for item in items {
                let list = byKind[kind, default: []]
                if !list.contains(where: { $0.id == item.id || (!item.mediaUrl.isEmpty && $0.mediaUrl == item.mediaUrl) }) {
                    byKind[kind, default: []].append(item)
                }
            }
        }
        return dirGroupOrder.compactMap { (kind, label) in
            let list = (byKind[kind] ?? []).sorted { $0.updated > $1.updated }
            return list.isEmpty ? nil : DirGroupItem(id: kind, label: label, items: list)
        }
    }

    private func parseObject(_ raw: Any?) -> [String: Any] {
        if let s = raw as? String, let d = s.data(using: .utf8),
           let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { return o }
        if let o = raw as? [String: Any] { return o }
        return [:]
    }
    private func parseArray(_ raw: Any?) -> [[String: Any]] {
        if let s = raw as? String, let d = s.data(using: .utf8),
           let a = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] { return a }
        if let a = raw as? [[String: Any]] { return a }
        return []
    }
    private func optStr(_ o: [String: Any], _ keys: String...) -> String {
        for k in keys {
            if let v = o[k] as? String, !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return v }
        }
        return ""
    }
    private func optInt(_ o: [String: Any], _ keys: String...) -> Int {
        for k in keys {
            if let v = o[k] as? Int { return v }
            if let v = o[k] as? Double { return Int(v) }
            if let v = o[k] as? NSNumber { return v.intValue }
            if let v = o[k] as? String, let n = Int(v) { return n }
        }
        return 0
    }
    private func optTime(_ o: [String: Any]) -> Int64 {
        for k in ["updated", "created", "ts", "time", "updatedAt", "createdAt"] {
            if let v = o[k] as? Double { return v > 1_000_000_000_000 ? Int64(v) : Int64(v * 1000) }
            if let v = o[k] as? Int64 { return v > 1_000_000_000_000 ? v : v * 1000 }
            if let v = o[k] as? Int { return v > 1_000_000_000 ? Int64(v) : Int64(v) * 1000 }
            if let v = o[k] as? NSNumber { let d = v.doubleValue; return d > 1_000_000_000_000 ? Int64(d) : Int64(d * 1000) }
            if let v = o[k] as? String, let d = Double(v) { return d > 1_000_000_000_000 ? Int64(d) : Int64(d * 1000) }
        }
        return Int64(Date().timeIntervalSince1970 * 1000)
    }
    private func cloudName(_ o: [String: Any], fallback: String) -> String {
        let generic: Set<String> = ["短剧", "未命名项目", "短剧 Agent 项目", "新建项目", "无标题", "未命名短剧", "新短剧"]
        let stored = optStr(o, "display_name")
        if !stored.isEmpty && !generic.contains(stored) { return stored }
        let direct = optStr(o, "name", "title")
        if !direct.isEmpty && !generic.contains(direct) { return direct }
        let story = (o["story"] as? [String: Any]) ?? [:]
        let storyTitle = optStr(story, "title")
        if !storyTitle.isEmpty && !generic.contains(storyTitle) { return storyTitle }
        let text = [optStr(story, "story"), optStr((o["plan"] as? [String: Any]) ?? [:], "title")].filter { !$0.isEmpty }.joined(separator: "\n")
        if let r = text.range(of: "《([^》]{1,40})》", options: .regularExpression) {
            let hit = String(text[r]).dropFirst().dropLast()
            if !hit.isEmpty { return String(hit) }
        }
        let product = optStr((o["merchant"] as? [String: Any]) ?? [:], "product", "name")
        if !product.isEmpty { return product }
        if !direct.isEmpty { return direct }
        if !stored.isEmpty { return stored }
        return fallback
    }
    private func cloudMedia(_ kind: String, _ o: [String: Any]) -> String {
        let prod = (o["prod"] as? [String: Any]) ?? [:]
        let v = (prod["video"] as? [String: Any]) ?? [:]
        var raw = ""
        if kind == "cover" {
            raw = optStr(o, "url", "audio_url", "video_url")
            if raw.isEmpty { raw = optStr(v, "url", "remote") }
        } else {
            raw = optStr(o, "video_url", "videoUrl", "url", "output_url")
            if raw.isEmpty { raw = optStr(v, "url", "remote") }
        }
        if raw.isEmpty { return "" }
        return resolveUrl(raw)
    }
    private func merchantHasRealWork(_ o: [String: Any]) -> Bool {
        let m = (o["merchant"] as? [String: Any]) ?? [:]
        let cf = (m["cf"] as? [String: Any]) ?? [:]
        if let refs = o["refs"] as? [[String: Any]], refs.contains(where: { !optStr($0, "url", "path").isEmpty }) { return true }
        let prod = (o["prod"] as? [String: Any]) ?? [:]
        let v = (prod["video"] as? [String: Any]) ?? [:]
        if !optStr(v, "url", "remote").isEmpty { return true }
        if let segs = o["segments"] as? [Any], !segs.isEmpty { return true }
        if let segs = cf["segments"] as? [Any], !segs.isEmpty { return true }
        if let sp = cf["selling_points"] as? [Any], !sp.isEmpty { return true }
        if let sp = m["selling_points"] as? [Any], !sp.isEmpty { return true }
        if !optStr(o, "pitch", "script").isEmpty || !optStr(cf, "script").isEmpty { return true }
        if let story = o["story"] as? [String: Any], !optStr(story, "story", "title").isEmpty { return true }
        for k in ["name", "product", "points", "category", "shop_name", "brand_name", "offer", "audience", "notes", "summary"] {
            if !optStr(m, k).isEmpty { return true }
        }
        return false
    }
    private func isQuickDeleted(_ kind: String, _ id: String, _ map: [String: Any]) -> Bool {
        if id.isEmpty { return false }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let epoch: Int64 = 1796663000000
        func ts(_ v: Any?) -> Int64 {
            if let d = v as? Double { return Int64(d) }
            if let i = v as? Int { return Int64(i) }
            if let n = v as? NSNumber { return n.int64Value }
            if let s = v as? String { return Int64(s) ?? 0 }
            return 0
        }
        let t = ts(map["\(kind):\(id)"] ?? map[id])
        if t <= 0 { return false }
        if t < epoch || t > now + 86400000 { return false }
        return true
    }
    private func parseDeletedIds(_ raw: Any?) -> Set<String> {
        var arr: [Any] = []
        if let s = raw as? String, let d = s.data(using: .utf8), let a = try? JSONSerialization.jsonObject(with: d) as? [Any] { arr = a }
        else if let a = raw as? [Any] { arr = a }
        var out: Set<String> = []
        for x in arr {
            if let s = x as? String, !s.isEmpty { out.insert(s) }
            else if let o = x as? [String: Any] { let id = optStr(o, "id"); if !id.isEmpty { out.insert(id) } }
        }
        return out
    }

    @MainActor
    private func loadCloud() async {
        guard store.isLoggedIn else { return }
        do {
            let keys = ["aiju_quick_jobs", "aiju_video_replica_projects", "aiju_video_replica_state", "aiju_deleted_projects", "aiju_video_replica_deleted"]
            let r = try await store.voiceApi.userDataGetKeys(keys)
            let data = (r["data"] as? [String: Any]) ?? [:]
            let quick = parseObject(data["aiju_quick_jobs"])
            let deletedMap = parseObject(data["aiju_deleted_projects"])
            var out: [String: [DirProjectItem]] = [:]
            var supersededLong = Set<String>()
            for o in parseArray(quick["long"]) {
                let rep = optStr(o, "replaces")
                if !rep.isEmpty { supersededLong.insert(rep) }
            }
            for kind in ["cover", "i2v", "edit", "long", "merchant"] {
                for o in parseArray(quick[kind]) {
                    var id = optStr(o, "id")
                    let media = cloudMedia(kind, o)
                    if id.isEmpty { id = "cloud_\(kind)_\(media.hashValue)" }
                    if kind == "long" && supersededLong.contains(id) { continue }
                    if isQuickDeleted(kind, id, deletedMap) { continue }
                    if kind == "merchant" {
                        let declared = optStr(o, "kind")
                        if declared.isEmpty || declared == "merchant" {
                            if !merchantHasRealWork(o) { continue }
                        }
                    }
                    let repair = kind == "edit" && optStr(o, "mode") == "repair"
                    let story = (o["story"] as? [String: Any]) ?? [:]
                    let name = cloudName(o, fallback: repair ? "视频修复" : "未命名项目")
                    let prod = (o["prod"] as? [String: Any]) ?? [:]
                    let state = optStr(o, "status", "state").lowercased()
                    let jobStatus = optStr((prod["job"] as? [String: Any]) ?? [:], "status").lowercased()
                    let statusText: String
                    let tone: String
                    if kind == "i2v" {
                        if state == "running" || state == "generating" { statusText = "生成中"; tone = "run" }
                        else if state == "failed" || state == "error" { statusText = "生成失败"; tone = "fail" }
                        else if media.isEmpty { statusText = "已停止"; tone = "wait" }
                        else { statusText = "已生成"; tone = "ok" }
                    } else if kind == "edit" {
                        statusText = repair ? "已修复" : "已剪辑"; tone = "ok"
                    } else if kind == "cover" {
                        statusText = "已生成"; tone = "ok"
                    } else {
                        if !media.isEmpty { statusText = "已出片"; tone = "ok" }
                        else if jobStatus == "running" || state == "running" || state == "generating" { statusText = "生成中"; tone = "run" }
                        else if jobStatus == "failed" || state == "failed" || state == "error" { statusText = "生成失败"; tone = "fail" }
                        else { statusText = "已保存"; tone = "wait" }
                    }
                    var seconds = optInt(o, "seconds", "total_seconds", "duration")
                    if kind == "long" && seconds <= 0 {
                        if let plan = o["plan"] as? [String: Any], let segs = plan["segments"] as? [Any], !segs.isEmpty { seconds = segs.count * 45 }
                        else if let segs = o["segments"] as? [Any], !segs.isEmpty { seconds = segs.count * 45 }
                    }
                    let detail: String
                    if kind == "cover" { detail = modeLabel(optStr(o, "mode")) }
                    else if kind == "edit" { detail = optStr(o, "mode") == "repair" ? "视频修复" : "视频剪辑" }
                    else if seconds > 0 { detail = "\(seconds) 秒" }
                    else { detail = "" }
                    let item = DirProjectItem(
                        id: id, kind: kind, name: name, status: statusText, tone: tone, detail: detail,
                        mediaUrl: media, isVideo: kind != "cover" || media.lowercased().hasSuffix(".mp4"),
                        updated: optTime(o),
                        canEdit: kind == "cover" ? false : true,
                        canDelete: true,
                        modeLabel: optStr(o, "mode"),
                        ratio: optStr(o, "ratio").isEmpty ? "9:16" : optStr(o, "ratio"),
                        seconds: seconds,
                        isCloud: true
                    )
                    out[kind, default: []].append(item)
                }
            }
            let danceDeleted = parseDeletedIds(data["aiju_video_replica_deleted"])
            var danceById: [String: [String: Any]] = [:]
            var danceOrder: [String] = []
            func danceScore(_ o: [String: Any]) -> Double {
                let prod = (o["prod"] as? [String: Any]) ?? [:]
                let v = (prod["video"] as? [String: Any]) ?? [:]
                let hasVideo = !optStr(v, "url", "remote").isEmpty
                return (hasVideo ? 1e15 : 0) + Double(optTime(o))
            }
            func addDance(_ o: [String: Any]) {
                let id = optStr(o, "id")
                if id.isEmpty || danceDeleted.contains(id) { return }
                if let existing = danceById[id] {
                    if danceScore(o) > danceScore(existing) { danceById[id] = o }
                } else {
                    danceById[id] = o
                    danceOrder.append(id)
                }
            }
            for o in parseArray(data["aiju_video_replica_projects"]) { addDance(o) }
            let stateObj = parseObject(data["aiju_video_replica_state"])
            if !stateObj.isEmpty { addDance(stateObj) }
            for id in danceOrder {
                guard let o = danceById[id] else { continue }
                let prod = (o["prod"] as? [String: Any]) ?? [:]
                let v = (prod["video"] as? [String: Any]) ?? [:]
                let mediaRaw = optStr(v, "url", "remote")
                let media = mediaRaw.isEmpty ? "" : resolveUrl(mediaRaw)
                let source = (o["source"] as? [String: Any]) ?? [:]
                let sourceReady = !optStr(source, "url", "name").isEmpty
                let segs = (o["segments"] as? [Any]) ?? []
                if !sourceReady && segs.isEmpty && media.isEmpty { continue }
                let job = (prod["job"] as? [String: Any]) ?? [:]
                let jobStatus = optStr(job, "status").lowercased()
                let statusText: String
                let tone: String
                if !media.isEmpty { statusText = "已出片"; tone = "ok" }
                else if jobStatus == "running" { statusText = "生成中"; tone = "run" }
                else if !segs.isEmpty { statusText = "参考资料"; tone = "wait" }
                else { statusText = "待拆解"; tone = "wait" }
                var sec = 0
                for s in segs {
                    if let so = s as? [String: Any] { sec += optInt(so, "seconds") }
                }
                if sec <= 0 {
                    if let d = source["seconds"] as? Double { sec = Int(d.rounded()) }
                    else { sec = optInt(source, "seconds") }
                }
                let item = DirProjectItem(
                    id: id, kind: "dance", name: cloudName(o, fallback: "视频复刻"), status: statusText, tone: tone,
                    detail: sec > 0 ? "\(sec) 秒" : "视频复刻",
                    mediaUrl: media, isVideo: !media.isEmpty,
                    updated: optTime(o), canEdit: false, canDelete: true,
                    seconds: sec, isCloud: true
                )
                out["dance", default: []].append(item)
            }
            cloudItems = out
            reload()
        } catch {}
    }

    private func deleteCloudItem(_ item: DirProjectItem) async {
        guard store.isLoggedIn else { return }
        let kind = item.kind
        do {
            if kind == "dance" {
                let got = try await store.voiceApi.userDataGetKeys(["aiju_video_replica_projects", "aiju_video_replica_state", "aiju_video_replica_deleted"])
                let data = (got["data"] as? [String: Any]) ?? [:]
                let projects = parseArray(data["aiju_video_replica_projects"]).filter { optStr($0, "id") != item.id }
                var deletedList: [Any] = []
                if let raw = data["aiju_video_replica_deleted"] as? String,
                   let d = raw.data(using: .utf8), let arr = try? JSONSerialization.jsonObject(with: d) as? [Any] { deletedList = arr }
                else if let arr = data["aiju_video_replica_deleted"] as? [Any] { deletedList = arr }
                deletedList = deletedList.filter { x in
                    if let s = x as? String { return s != item.id }
                    if let o = x as? [String: Any] { return optStr(o, "id") != item.id }
                    return true
                }
                deletedList.insert(["id": item.id, "at": Int(Date().timeIntervalSince1970 * 1000)], at: 0)
                if deletedList.count > 200 { deletedList = Array(deletedList.prefix(200)) }
                var payload: [String: Any] = [:]
                if let d = try? JSONSerialization.data(withJSONObject: projects), let s = String(data: d, encoding: .utf8) {
                    payload["aiju_video_replica_projects"] = s
                }
                if let d = try? JSONSerialization.data(withJSONObject: deletedList), let s = String(data: d, encoding: .utf8) {
                    payload["aiju_video_replica_deleted"] = s
                }
                let state = parseObject(data["aiju_video_replica_state"])
                if optStr(state, "id") == item.id {
                    if let first = projects.first, let d = try? JSONSerialization.data(withJSONObject: first), let s = String(data: d, encoding: .utf8) {
                        payload["aiju_video_replica_state"] = s
                    } else {
                        payload["aiju_video_replica_state"] = "null"
                    }
                }
                _ = try? await store.voiceApi.userDataSave(data: payload)
                _ = try? await store.voiceApi.deleteProjectFiles(kind: kind, projectId: item.id)
                await loadCloud()
                return
            }
            let got = try await store.voiceApi.userDataGetKeys(["aiju_quick_jobs", "aiju_deleted_projects"])
            let data = (got["data"] as? [String: Any]) ?? [:]
            var deleted = parseObject(data["aiju_deleted_projects"])
            deleted["\(kind):\(item.id)"] = Int(Date().timeIntervalSince1970 * 1000)
            var quick = parseObject(data["aiju_quick_jobs"])
            let arr = parseArray(quick[kind])
            quick[kind] = arr.filter { optStr($0, "id") != item.id }
            var payload: [String: Any] = [:]
            if let d = try? JSONSerialization.data(withJSONObject: deleted), let s = String(data: d, encoding: .utf8) {
                payload["aiju_deleted_projects"] = s
            }
            if let d = try? JSONSerialization.data(withJSONObject: quick), let s = String(data: d, encoding: .utf8) {
                payload["aiju_quick_jobs"] = s
            }
            _ = try? await store.voiceApi.userDataSave(data: payload)
            _ = try? await store.voiceApi.deleteProjectFiles(kind: kind, projectId: item.id)
            await loadCloud()
        } catch {}
    }

    private func renameCloudQuickItem(_ item: DirProjectItem, _ clean: String) {
        Task { @MainActor in
            guard store.isLoggedIn else { return }
            do {
                let got = try await store.voiceApi.userDataGetKeys(["aiju_quick_jobs"])
                let data = (got["data"] as? [String: Any]) ?? [:]
                var quick = parseObject(data["aiju_quick_jobs"])
                var arr = parseArray(quick[item.kind])
                var changed = false
                for i in arr.indices {
                    if optStr(arr[i], "id") == item.id {
                        arr[i]["name"] = clean
                        arr[i]["display_name"] = clean
                        arr[i]["nameLocked"] = true
                        arr[i]["updated"] = Int(Date().timeIntervalSince1970 * 1000)
                        if var story = arr[i]["story"] as? [String: Any] {
                            story["title"] = clean
                            arr[i]["story"] = story
                        }
                        if var plan = arr[i]["plan"] as? [String: Any] {
                            plan["title"] = clean
                            arr[i]["plan"] = plan
                        }
                        changed = true
                    }
                }
                guard changed else { return }
                quick[item.kind] = arr
                if let d = try? JSONSerialization.data(withJSONObject: quick), let s = String(data: d, encoding: .utf8) {
                    _ = try? await store.voiceApi.userDataSave(data: ["aiju_quick_jobs": s])
                }
                await loadCloud()
            } catch {}
        }
    }

    private func openItem(_ item: DirProjectItem) {
        if item.isCloud {
            if item.mediaUrl.isEmpty {
                if item.kind == "dance" { showToast("这条视频复刻没有成片地址") }
                else if item.kind == "i2v" || item.kind == "edit" || item.kind == "cover" { showToast("这条项目没有可用成片地址") }
                else { showToast("该项目还没有成片") }
                return
            }
            preview = item
            return
        }
        if item.kind == "cover" || item.kind == "i2v" || item.kind == "edit" {
            if item.mediaUrl.isEmpty {
                showToast("这条项目没有可用成片地址")
            } else {
                preview = item
            }
            return
        }
        if item.kind == "dance" {
            if item.mediaUrl.isEmpty {
                showToast("这条视频复刻没有成片地址")
            } else {
                preview = item
            }
            return
        }
        store.selectProject(item.id)
        onProjectSelected()
    }

    private func deleteMessage(_ item: DirProjectItem?) -> String {
        guard let item = item else { return "确认删除？删除后不可恢复。" }
        if item.kind == "cover" { return "确认删除翻唱任务「\(item.name)」？" }
        if item.kind == "dance" { return "删除视频复刻项目「\(item.name)」？删除后不可恢复。" }
        return "确认删除项目「\(item.name)」？删除后不可恢复。"
    }

    private func deleteItem(_ item: DirProjectItem) {
        if item.isCloud {
            guard store.isLoggedIn else {
                showToast("请先登录后删除项目")
                return
            }
            Task { @MainActor in
                await deleteCloudItem(item)
                reload()
            }
            showToast("项目已删除并同步云端")
            return
        }
        switch item.kind {
        case "cover":
            var list: [VoiceCoverHistoryItem] = []
            if let data = defaults.data(forKey: coverHistoryKey),
               let decoded = try? JSONDecoder().decode([VoiceCoverHistoryItem].self, from: data) {
                list = decoded
            }
            list.removeAll(where: { $0.id == item.id })
            if let data = try? JSONEncoder().encode(list) {
                defaults.set(data, forKey: coverHistoryKey)
            }
            if let data = defaults.data(forKey: coverStateKey),
               var st = try? JSONDecoder().decode(VoiceState.self, from: data) {
                if let res = st.result, resolveUrl(res.url) == item.mediaUrl {
                    st.result = nil
                    st.jobId = ""
                    st.updated = Int64(Date().timeIntervalSince1970 * 1000)
                    if let encoded = try? JSONEncoder().encode(st) {
                        defaults.set(encoded, forKey: coverStateKey)
                    }
                }
            }
            reload()
            showToast("项目已删除")
        case "long", "merchant":
            if item.isDemo {
                showToast("内置示例项目不可删除")
                return
            }
            store.deleteProject(item.id)
            reload()
        default:
            showToast("项目已删除")
            reload()
        }
        if store.isLoggedIn {
            Task { await deleteCloudItem(item) }
        }
    }

    private func renameItem(_ item: DirProjectItem, _ raw: String) {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        guard !clean.isEmpty else {
            showToast("剧名不能为空")
            return
        }
        let name = String(clean.prefix(40))
        if name == item.name { return }
        if item.isCloud {
            if item.kind == "i2v" || item.kind == "edit" || item.kind == "long" {
                renameCloudQuickItem(item, name)
                showToast("剧名已修改")
            } else {
                showToast("该云端项目暂不支持在 App 改剧名")
            }
            return
        }
        switch item.kind {
        case "cover":
            var list: [VoiceCoverHistoryItem] = []
            if let data = defaults.data(forKey: coverHistoryKey),
               let decoded = try? JSONDecoder().decode([VoiceCoverHistoryItem].self, from: data) {
                list = decoded
            }
            if let idx = list.firstIndex(where: { $0.id == item.id }) {
                let oldUrl = resolveUrl(list[idx].url)
                list[idx].title = name
                list[idx].updated = Int64(Date().timeIntervalSince1970 * 1000)
                if let data = try? JSONEncoder().encode(list) {
                    defaults.set(data, forKey: coverHistoryKey)
                }
                if let data = defaults.data(forKey: coverStateKey),
                   var st = try? JSONDecoder().decode(VoiceState.self, from: data),
                   let res = st.result, resolveUrl(res.url) == oldUrl {
                    st.result?.title = name
                    st.updated = Int64(Date().timeIntervalSince1970 * 1000)
                    if let encoded = try? JSONEncoder().encode(st) {
                        defaults.set(encoded, forKey: coverStateKey)
                    }
                }
            }
            reload()
            showToast("剧名已修改")
        case "long", "merchant":
            if item.isDemo {
                showToast("内置示例项目不可修改")
                return
            }
            store.renameProject(item.id, name: name)
            reload()
        default:
            break
        }
    }

    private func showToast(_ msg: String) {
        toastText = msg
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            if toastText == msg { toastText = nil }
        }
    }
}

private struct DirPreviewSheet: View {
    let item: DirProjectItem
    let onToast: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var audio = VoiceAudioPlayer()

    private var hint: String {
        if item.kind == "cover" {
            return item.name + " · " + (item.modeLabel.isEmpty ? "唱歌" : item.modeLabel)
        }
        if item.kind == "i2v" {
            return item.name + " · " + "\(item.seconds) 秒 · " + (item.ratio.isEmpty ? "9:16" : item.ratio)
        }
        return item.name + " · " + item.status
    }

    private var title: String {
        if item.kind == "cover" { return "AI翻唱" }
        if item.status == "已修复" { return "视频修复" }
        if item.kind == "edit" { return "视频剪辑" }
        if item.kind == "i2v" { return "图生视频" }
        return item.name
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if item.isVideo {
                        DemoVideoPlayerView(urlString: item.mediaUrl)
                            .frame(maxWidth: .infinity)
                    } else {
                        Button {
                            audio.toggle(key: item.id, urlString: item.mediaUrl)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: audio.playingKey == item.id ? "stop.fill" : "play.fill")
                                Text(audio.playingKey == item.id ? "停止播放" : "播放试听")
                            }
                        }
                        .buttonStyle(AijuOutlineButtonStyle())
                    }
                    Text(hint)
                        .font(.system(size: 12))
                        .foregroundColor(AijuTheme.textSecondary)
                    Button {
                        if let url = URL(string: item.mediaUrl) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Text(item.kind == "cover" ? "打开/下载成品" : "打开/下载成片")
                    }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    Button {
                        UIPasteboard.general.string = item.mediaUrl
                        onToast("已复制地址")
                    } label: {
                        Text("复制地址")
                    }
                    .buttonStyle(AijuOutlineButtonStyle())
                    Spacer(minLength: 0)
                }
                .padding(16)
            }
            .background(AijuTheme.bg.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        audio.stop()
                        dismiss()
                    }
                    .foregroundColor(AijuTheme.primary)
                }
            }
        }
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
    @State private var selectedTab = 0
    @State private var payPlan: [String: Any]?
    @State private var payChannel = "alipay"
    @State private var payOrder: [String: Any]?
    @State private var payStatusText = ""
    @State private var payError = ""
    @State private var creating = false
    @State private var pollTask: Task<Void, Never>?
    @State private var customCreditsInput = "500"

    private func intVal(_ v: Any?) -> Int {
        if let i = v as? Int { return i }
        if let d = v as? Double { return Int(d) }
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String { return Int(s) ?? 0 }
        return 0
    }

    private func boolVal(_ v: Any?) -> Bool {
        if let b = v as? Bool { return b }
        if let i = v as? Int { return i != 0 }
        if let n = v as? NSNumber { return n.boolValue }
        return false
    }

    private func money(_ cents: Int) -> String {
        let y = Double(cents) / 100.0
        if y == Double(Int(y)) { return "¥\(Int(y))" }
        return "¥" + String(format: "%.2f", y).replacingOccurrences(of: "0+$", with: "", options: .regularExpression)
    }

    private func customCreditsPriceCents(_ credits: Int) -> Int {
        let n = max(0, credits)
        if n <= 0 { return 0 }
        if n <= 100 { return (n * 990 + 50) / 100 }
        if n <= 500 { return 990 + ((n - 100) * 2910 + 200) / 400 }
        if n <= 1000 { return 3900 + (n - 500) * 6 }
        return 6900 + ((n - 1000) * 11 + 1) / 2
    }

    private func resolvePayUrl(_ raw: String, channel: String) -> String {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if channel == "wechat" && clean.contains("/payments/wechat/index") {
            return clean.replacingOccurrences(of: "/payments/wechat/index", with: "/payments/wechat/payh5")
        }
        return clean
    }

    @discardableResult
    private func openURL(_ raw: String) -> Bool {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, let url = URL(string: s) else { return false }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
        return true
    }

    private func openPay(_ plan: [String: Any]) {
        guard !creating else { return }
        payPlan = plan
        payChannel = "alipay"
        payOrder = nil
        payError = ""
        payStatusText = "请选择支付宝或微信支付，再点击下方支付按钮"
    }

    private func selectChannel(_ channel: String) {
        guard !creating else { return }
        if payChannel == channel && payOrder != nil { return }
        payChannel = channel
        payOrder = nil
        payError = ""
        pollTask?.cancel()
        pollTask = nil
        payStatusText = "已选择\(channel == "wechat" ? "微信支付" : "支付宝")，点击下方按钮去支付"
    }

    private func closePay() {
        pollTask?.cancel()
        pollTask = nil
        payPlan = nil
        payOrder = nil
        payError = ""
        payStatusText = ""
        creating = false
    }

    private func startPay(_ plan: [String: Any], channel: String) {
        guard !creating else { return }
        let code = (plan["code"] as? String) ?? ""
        let customCredits = intVal(plan["custom_credits"])
        payPlan = plan
        payChannel = channel
        payOrder = nil
        payError = ""
        pollTask?.cancel()
        pollTask = nil
        creating = true
        let channelLabel = channel == "wechat" ? "微信支付" : "支付宝"
        payStatusText = "正在创建\(channelLabel)订单…"
        Task { @MainActor in
            do {
                let r = try await store.voiceApi.createPay(planCode: code, channel: channel, customCredits: customCredits)
                payOrder = r
                creating = false
                let deeplink = ((r["wechat_deeplink"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if channel == "wechat" && !deeplink.isEmpty {
                    payStatusText = "订单已创建，正在打开微信支付…"
                    if openURL(deeplink) {
                        payStatusText = "已调起微信支付，完成支付后积分自动到账"
                    } else {
                        payError = "无法直接打开微信支付，请使用下方二维码或「打开微信支付」"
                        payStatusText = "请使用下方二维码扫码支付，或点击「打开微信支付」"
                    }
                } else {
                    let rawUrl = (r["payment_url"] as? String) ?? ""
                    let url = resolvePayUrl(rawUrl, channel: channel)
                    if url.isEmpty {
                        payError = "未获取到支付地址，请重试"
                        payStatusText = "未获取到支付地址"
                    } else {
                        payStatusText = "订单已创建，正在跳转到\(channelLabel)支付页面…"
                        if openURL(url) {
                            payStatusText = "已打开支付页面，完成支付后积分自动到账"
                        } else {
                            payError = "无法打开支付页面，请点击下方按钮重试"
                            payStatusText = "无法打开支付页面"
                        }
                    }
                }
                let orderNo = (r["order_no"] as? String) ?? ""
                if !orderNo.isEmpty { startPolling(orderNo) }
            } catch {
                creating = false
                payError = (error as? VoiceApiError)?.message ?? error.localizedDescription
                payStatusText = "创建订单失败"
            }
        }
    }

    private func startPolling(_ orderNo: String) {
        pollTask?.cancel()
        pollTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if Task.isCancelled { break }
                do {
                    let st = try await store.voiceApi.payStatus(orderNo: orderNo)
                    let order = st["order"] as? [String: Any] ?? [:]
                    let status = (order["status"] as? String) ?? ""
                    if status == "paid" {
                        if let w = st["wallet"] as? [String: Any] { store.syncWallet(w) }
                        payStatusText = "支付成功，积分已到账"
                        payError = ""
                        store.showToast("支付成功，积分已到账")
                        try? await Task.sleep(nanoseconds: 900_000_000)
                        closePay()
                        await store.refreshMemberCenter()
                        break
                    } else if status == "closed" {
                        payStatusText = "订单已关闭，请重新获取支付"
                        break
                    } else {
                        payStatusText = "等待支付…"
                    }
                } catch {
                    payStatusText = "查询支付状态失败，稍后自动重试…"
                }
            }
        }
    }

    private func manualCheck() {
        guard let orderNo = payOrder?["order_no"] as? String, !orderNo.isEmpty else { return }
        payStatusText = "正在查询支付结果…"
        Task { @MainActor in
            do {
                let st = try await store.voiceApi.payStatus(orderNo: orderNo)
                let order = st["order"] as? [String: Any] ?? [:]
                let status = (order["status"] as? String) ?? ""
                if status == "paid" {
                    if let w = st["wallet"] as? [String: Any] { store.syncWallet(w) }
                    payStatusText = "支付成功，积分已到账"
                    store.showToast("支付成功，积分已到账")
                    closePay()
                    await store.refreshMemberCenter()
                } else if status == "closed" {
                    payStatusText = "订单已关闭，请重新获取支付"
                } else {
                    payStatusText = "等待支付…"
                }
            } catch {
                payStatusText = "查询支付状态失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if !store.isLoggedIn {
                    guestCard
                } else {
                    memberHeader
                    memberMetrics
                    planTabs
                    planList
                    customRechargeCard
                    costNote
                }
            }
            .padding(12)
        }
        .background(AijuTheme.bg)
        .task { await store.refreshMemberCenter() }
        .sheet(isPresented: Binding(get: { payPlan != nil }, set: { if !$0 { closePay() } })) {
            paySheet
        }
    }

    private var guestCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("充值中心").font(.system(size: 20, weight: .heavy))
            Text("登录后可查看真实积分余额、会员状态，并通过支付宝 / 微信在线充值，支付成功后积分自动到账。")
                .font(.system(size: 12)).foregroundColor(AijuTheme.textSecondary)
            Button("先登录") { onShowLogin() }.buttonStyle(AijuPrimaryButtonStyle())
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading).aijuCard()
    }

    private var memberHeader: some View {
        let wallet = store.memberWallet
        let isAdmin = boolVal(wallet["is_admin"])
        let isFree = boolVal(wallet["is_free"])
        let memberName = ((wallet["member_name"] as? String) ?? "").isEmpty ? "普通用户" : (wallet["member_name"] as? String ?? "普通用户")
        let badgeText = isAdmin ? "管理员" : (isFree ? "免费使用" : memberName)
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text("充值中心").font(.system(size: 20, weight: .heavy))
                Text("支付宝 / 微信扫码充值，支付成功后积分自动到账。")
                    .font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
            }
            Spacer()
            HStack(spacing: 6) {
                Text(badgeText).font(.system(size: 10, weight: .semibold)).foregroundColor(Color(hex: "6D28D9"))
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Color(hex: "6D28D9").opacity(0.12)).clipShape(Capsule())
                Button("刷新") { Task { await store.refreshMemberCenter() } }
                    .font(.system(size: 11, weight: .bold))
                    .buttonStyle(.plain)
            }
        }
    }

    private var memberMetrics: some View {
        let wallet = store.memberWallet
        let isAdmin = boolVal(wallet["is_admin"])
        let isFree = boolVal(wallet["is_free"])
        let credits = intVal(wallet["credits"])
        let memberName = ((wallet["member_name"] as? String) ?? "").isEmpty ? "普通用户" : (wallet["member_name"] as? String ?? "普通用户")
        let expireText = (wallet["member_expire_text"] as? String) ?? ""
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                MemberMetricTileView(title: "🪙 积分余额", value: isAdmin ? "无限" : "\(credits)", hint: isAdmin ? "管理员不扣积分" : "可用于生成")
                MemberMetricTileView(title: "👑 会员状态", value: isFree ? "免费使用" : memberName, hint: isFree ? "管理员已开启免积分" : (expireText.isEmpty ? "未开通会员" : "到期 \(expireText)"))
            }
            HStack(spacing: 8) {
                MemberMetricTileView(title: "💳 积分获取", value: "按需", hint: "充值或开通会员获得")
                MemberMetricTileView(title: "🔥 消耗规则", value: "按次", hint: "生图 3 / 视频 1.3 起/秒 / ASR 1")
            }
        }
    }

    private var planTabs: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ChoiceChipView(label: "积分充值", selected: selectedTab == 0) { selectedTab = 0 }
                ChoiceChipView(label: "会员订阅", selected: selectedTab == 1) { selectedTab = 1 }
            }
            Text("🔒 虎皮椒安全支付 · ⚡ 支付后自动到账 · 🧾 订单可查")
                .font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
        }
    }

    private var planList: some View {
        let plans = store.memberPlans.filter { selectedTab == 0 ? intVal($0["days"]) == 0 : intVal($0["days"]) > 0 }
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(plans.indices, id: \.self) { idx in
                let p = plans[idx]
                let code = (p["code"] as? String) ?? ""
                let name = (p["name"] as? String) ?? ""
                let desc = (p["description"] as? String) ?? ""
                let days = intVal(p["days"])
                let price = intVal(p["price_cents"])
                let planCredits = intVal(p["credits"])
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(name).font(.system(size: 15, weight: .heavy)).foregroundColor(AijuTheme.text)
                        Spacer()
                        if code == "year" {
                            Text("推荐").font(.system(size: 10, weight: .bold)).foregroundColor(.white)
                                .padding(.horizontal, 7).padding(.vertical, 2).background(AijuTheme.primary).clipShape(Capsule())
                        }
                    }
                    if !desc.isEmpty { Text(desc).font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary) }
                    HStack(alignment: .lastTextBaseline, spacing: 2) {
                        Text(money(price)).font(.system(size: 21, weight: .heavy)).foregroundColor(AijuTheme.primary)
                        Text(days > 0 ? " / \(days)天" : " / 一次").font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                    }
                    Text("✓ 到账 \(planCredits) 积分").font(.system(size: 12)).foregroundColor(AijuTheme.text)
                    if days > 0 { Text("✓ \(days) 天会员权益").font(.system(size: 12)).foregroundColor(AijuTheme.text) }
                    Button("立即充值") { openPay(p) }
                        .buttonStyle(AijuPrimaryButtonStyle()).padding(.top, 3)
                }
                .padding(13).frame(maxWidth: .infinity, alignment: .leading).aijuCard(radius: 16)
            }
            Text(selectedTab == 0 ? "积分可用于生图、配音、视频合成等按次消耗，不改变会员状态。" : "会员到期后恢复普通用户；已到账积分不受影响。")
                .font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
        }
    }

    private var customRechargeCard: some View {
        let n = Int(customCreditsInput.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let valid = n >= 10 && n <= 100000
        let cents = valid ? customCreditsPriceCents(n) : 0
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("自定义充值积分").font(.system(size: 15, weight: .heavy)).foregroundColor(AijuTheme.text)
                    Text("输入需要充值的积分数量，按积分包阶梯单价自动计算金额。").font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                }
                Spacer()
                Text("10–100000 积分").font(.system(size: 10)).foregroundColor(AijuTheme.textSecondary)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(AijuTheme.surfaceVariant).clipShape(Capsule())
            }
            HStack(spacing: 8) {
                TextField("充值积分", text: $customCreditsInput)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                VStack(alignment: .trailing, spacing: 1) {
                    Text("应付").font(.system(size: 10)).foregroundColor(AijuTheme.textSecondary)
                    Text(money(cents)).font(.system(size: 19, weight: .heavy)).foregroundColor(AijuTheme.primary)
                }
            }
            Button(valid ? "自定义充值 \(n) 积分 · \(money(cents))" : "输入 10–100000 积分") {
                openPay([
                    "code": "custom",
                    "name": "自定义充值 \(n) 积分",
                    "credits": n,
                    "days": 0,
                    "price_cents": cents,
                    "custom_credits": n
                ])
            }
            .buttonStyle(AijuPrimaryButtonStyle())
            .disabled(!valid)
            .opacity(valid ? 1 : 0.45)
            Text("阶梯单价与积分包一致：≤100 按 0.099 元/积分；100–500 约 0.073 元/积分；500–1000 约 0.06 元/积分；1000 以上约 0.055 元/积分。")
                .font(.system(size: 10)).foregroundColor(AijuTheme.textSecondary)
        }
        .padding(13).frame(maxWidth: .infinity, alignment: .leading).aijuCard(radius: 16)
    }

    private var costNote: some View {
        Text("成本价积分：生图 3/张 · 视频 1.3–5.4/秒 · 配音 1/25 字（约 10 积分/分钟） · ASR 1/次 · 文案/剧本 1–4/次 · 复刻拆解 1/次 + 分镜 2/次 · 视频剪辑/修复 1/次 · AI 翻唱 8/次。")
            .font(.system(size: 10)).foregroundColor(AijuTheme.textSecondary)
    }

    @ViewBuilder
    private var paySheet: some View {
        if let plan = payPlan {
            let name = (plan["name"] as? String) ?? ""
            let days = intVal(plan["days"])
            let planCredits = intVal(plan["credits"])
            let orderNo = (payOrder?["order_no"] as? String) ?? ""
            let amount = intVal(payOrder?["amount_cents"] ?? plan["price_cents"])
            let payUrl = (payOrder?["payment_url"] as? String) ?? ""
            let qr = (payOrder?["qr_code"] as? String) ?? ""
            let deeplink = ((payOrder?["wechat_deeplink"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let channelLabel = payChannel == "wechat" ? "微信支付" : "支付宝"
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("充值 · \(name)").font(.system(size: 19, weight: .heavy))
                    Text("\(planCredits) 积分" + (days > 0 ? " · \(days) 天会员" : "") + " · 应付 \(money(amount))")
                        .font(.system(size: 12)).foregroundColor(AijuTheme.textSecondary)
                    HStack(spacing: 8) {
                        ChoiceChipView(label: "支付宝", selected: payChannel == "alipay") { selectChannel("alipay") }
                        ChoiceChipView(label: "微信支付", selected: payChannel == "wechat") { selectChannel("wechat") }
                    }
                    Button(creating ? "正在创建支付订单…" : "使用\(channelLabel)支付 \(money(amount))") {
                        startPay(plan, channel: payChannel)
                    }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(creating)
                    if !orderNo.isEmpty {
                        Text("订单号 \(orderNo) · \(money(amount))").font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                    }
                    if !payError.isEmpty {
                        Text("创建订单失败：\(payError)").font(.system(size: 12)).foregroundColor(Color(hex: "B42318"))
                    }
                    if !payStatusText.isEmpty && payError.isEmpty {
                        Text(payStatusText).font(.system(size: 12))
                            .foregroundColor(payStatusText.contains("成功") ? Color(hex: "15803D") : AijuTheme.textSecondary)
                    }
                    if payChannel == "wechat" && !deeplink.isEmpty && !creating {
                        Button("打开微信支付") { _ = openURL(deeplink) }
                            .buttonStyle(AijuPrimaryButtonStyle())
                    }
                    if !qr.isEmpty && !creating {
                        VStack(spacing: 5) {
                            Text(payChannel == "wechat" ? "微信扫码支付" : "支付宝扫码支付")
                                .font(.system(size: 12, weight: .semibold)).foregroundColor(AijuTheme.textSecondary)
                            AsyncImage(url: URL(string: store.voiceApi.resolveUrl(qr))) { phase in
                                switch phase {
                                case .success(let image):
                                    image.resizable().scaledToFit()
                                case .failure:
                                    Color.clear
                                default:
                                    ProgressView()
                                }
                            }
                            .frame(width: 168, height: 168)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Text("请使用\(payChannel == "wechat" ? "微信" : "支付宝")扫描二维码完成支付")
                                .font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    if !payUrl.isEmpty && !creating {
                        Button(payChannel == "wechat" ? "打开微信支付页面" : "打开支付宝页面") {
                            _ = openURL(resolvePayUrl(payUrl, channel: payChannel))
                        }
                        .buttonStyle(AijuPrimaryButtonStyle())
                        Button("我已完成支付") { manualCheck() }.buttonStyle(AijuOutlineButtonStyle())
                        Button("重新获取支付") { startPay(plan, channel: payChannel) }.buttonStyle(AijuOutlineButtonStyle())
                    }
                    Text("支付成功后积分会自动到账；若未到账，请点击「我已完成支付」。")
                        .font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                    Button("关闭") { closePay() }.buttonStyle(AijuOutlineButtonStyle())
                }.padding(20)
            }
        }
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
        ("图生视频", "图片节点 · 文本节点 · 视频节点 · 成片", false),
        ("动作复刻", "参考视频 · 视频分镜 · 生成视频 · 成片", false),
        ("画质修复", "选择视频 · 修复设置 · 开始修复 · 成片", false),
        ("智能剪辑", "选择视频 · 剪辑设置 · 开始剪辑 · 成片", false),
        ("数字人口播", "填写文案 · 选择形象 · 生成视频 · 成片", false),
        ("商家带货视频", "商品与脚本 · 卖点分镜 · 生成视频 · 成片", false)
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
