import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var store: StudioStore
    @State private var selectedTab: Int = 0
    @State private var activeFeature: String? = nil
    @State private var prompt: String = ""
    @State private var selectedStyle: String = PromptLibrary.defaultStyle
    @State private var totalSeconds: Int = PromptLibrary.defaultTotalSeconds
    @State private var showLogin = false
    @State private var showNewProject = false
    @State private var showAccountDialog = false
    @State private var showDeleteConfirm = false
    @State private var scriptIssues: [String]? = nil
    @State private var showFileImporter = false

    private var scriptAlertMessage: String {
        let issues = scriptIssues ?? store.autoScriptCheck ?? []
        return issues.isEmpty ? "剧本检查通过，未发现明显问题。" : issues.map { "· \($0)" }.joined(separator: "\n")
    }

    private var brandHeader: BrandHeaderView {
        BrandHeaderView(
            loggedIn: store.isLoggedIn,
            onHome: {
                activeFeature = nil
                selectedTab = 0
            },
            onAccount: {
                if store.isLoggedIn {
                    showAccountDialog = true
                } else {
                    showLogin = true
                }
            },
            onQuickAction: { label in
                withAnimation(.easeInOut(duration: 0.18)) {
                    activeFeature = label
                }
            }
        )
    }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 960
            ZStack {
                AijuTheme.bg.ignoresSafeArea()
                VStack(spacing: 0) {
                    if let feature = activeFeature {
                        brandHeader
                        FeatureScreenView(
                            feature: feature,
                            onBack: { activeFeature = nil },
                            onHome: {
                                activeFeature = nil
                                selectedTab = 0
                            },
                            onNewProject: { showNewProject = true },
                            onShowLogin: { showLogin = true },
                            onNavigate: { next in
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    activeFeature = next
                                }
                            },
                            onOpenTab: { tab in
                                activeFeature = nil
                                selectedTab = tab
                            }
                        )
                    } else if wide {
                        ScrollView {
                            VStack(spacing: 0) {
                                WideBrandHeaderView(
                                    screenWidth: geo.size.width,
                                    loggedIn: store.isLoggedIn,
                                    onHome: {
                                        activeFeature = nil
                                        selectedTab = 0
                                    },
                                    onAccount: {
                                        if store.isLoggedIn {
                                            showAccountDialog = true
                                        } else {
                                            showLogin = true
                                        }
                                    },
                                    onQuickAction: { label in
                                        withAnimation(.easeInOut(duration: 0.18)) {
                                            activeFeature = label
                                        }
                                    }
                                )
                                VStack(spacing: 14) {
                                    WideStudioTopBarView(
                                        selectedTab: $selectedTab,
                                        onCheckScript: {
                                            Task { scriptIssues = await store.checkScriptWithRules() }
                                        },
                                        onDeleteProject: {
                                            guard let project = store.currentProject else {
                                                store.showToast("请先选择项目")
                                                return
                                            }
                                            if project.isDemo {
                                                store.showToast("内置示例项目不可删除")
                                            } else if !store.isLoggedIn {
                                                store.showToast("游客模式：请先登录后删除项目")
                                            } else {
                                                showDeleteConfirm = true
                                            }
                                        },
                                        onNewProject: { showNewProject = true },
                                        onUploadScript: { showFileImporter = true }
                                    )

                                    if store.currentProject == nil {
                                        VStack(spacing: 8) {
                                            Text("暂无项目")
                                                .font(.system(size: 17, weight: .heavy))
                                                .foregroundColor(AijuTheme.text)
                                            Text("新建任务并保存后，剧本、分镜和成片会显示在这里。")
                                                .font(.system(size: 11))
                                                .foregroundColor(AijuTheme.textSecondary)
                                                .multilineTextAlignment(.center)
                                            Button("＋ 新建项目") { showNewProject = true }
                                                .buttonStyle(AijuPrimaryButtonStyle())
                                                .disabled(!store.isLoggedIn)
                                                .opacity(store.isLoggedIn ? 1 : 0.45)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 60)
                                    } else if selectedTab == 0 {
                                        HStack(alignment: .top, spacing: 14) {
                                            ConversationCardView(
                                                prompt: $prompt,
                                                selectedStyle: $selectedStyle,
                                                totalSeconds: $totalSeconds,
                                                wide: true
                                            )
                                            .frame(maxWidth: .infinity)
                                            CreationStudioCardView()
                                                .frame(width: min(420, max(300, geo.size.width * 0.31)))
                                        }
                                    } else if selectedTab == 1 {
                                        CharactersTabView()
                                    } else if selectedTab == 2 {
                                        StoryboardTabView()
                                    } else {
                                        VideoTabView()
                                    }
                                }
                                .padding(.horizontal, 32)
                                .padding(.top, 12)
                                .padding(.bottom, 28)
                            }
                        }
                        .scrollDismissesKeyboard(.interactively)
                    } else {
                        ScrollView {
                            VStack(spacing: 10) {
                                brandHeader
                                VStack(spacing: 10) {
                                    ProjectControlCardView(
                                        onCreateProject: { showNewProject = true },
                                        onManage: { activeFeature = "项目管理" },
                                        onCheckScript: {
                                            Task { scriptIssues = await store.checkScriptWithRules() }
                                        },
                                        onDeleteProject: {
                                            guard let project = store.currentProject else {
                                                store.showToast("请先选择项目")
                                                return
                                            }
                                            if project.isDemo {
                                                store.showToast("内置示例项目不可删除")
                                            } else if !store.isLoggedIn {
                                                store.showToast("游客模式：请先登录后删除项目")
                                            } else {
                                                showDeleteConfirm = true
                                            }
                                        }
                                    )

                                    if store.currentProject == nil {
                                        VStack(spacing: 8) {
                                            Text("暂无项目")
                                                .font(.system(size: 17, weight: .heavy))
                                                .foregroundColor(AijuTheme.text)
                                            Text("新建任务并保存后，剧本、分镜和成片会显示在这里。")
                                                .font(.system(size: 11))
                                                .foregroundColor(AijuTheme.textSecondary)
                                                .multilineTextAlignment(.center)
                                            Button("＋ 新建项目") { showNewProject = true }
                                                .buttonStyle(AijuPrimaryButtonStyle())
                                                .disabled(!store.isLoggedIn)
                                                .opacity(store.isLoggedIn ? 1 : 0.45)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 60)
                                    } else {
                                        StepTabsCardView(
                                            selectedTab: $selectedTab,
                                            loggedIn: store.isLoggedIn,
                                            onNewProject: { showNewProject = true },
                                            onUploadScript: { showFileImporter = true }
                                        )

                                        if selectedTab == 0 {
                                            ConversationCardView(
                                                prompt: $prompt,
                                                selectedStyle: $selectedStyle,
                                                totalSeconds: $totalSeconds
                                            )
                                            CreationStudioCardView()
                                        } else if selectedTab == 1 {
                                            CharactersTabView()
                                        } else if selectedTab == 2 {
                                            StoryboardTabView()
                                        } else {
                                            VideoTabView()
                                        }
                                    }
                                }
                                .padding(.horizontal, 12)
                            }
                            .padding(.bottom, store.homeBanner.isEmpty ? 28 : 100)
                        }
                        .scrollDismissesKeyboard(.interactively)
                    }
                }

                if let toast = store.toast {
                    VStack {
                        Spacer()
                        Text(toast)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Color.black.opacity(0.82))
                            .clipShape(Capsule())
                            .padding(.horizontal, 24)
                            .padding(.bottom, activeFeature == nil && !wide && !store.homeBanner.isEmpty ? 96 : 26)
                    }
                    .transition(.opacity)
                    .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottom) {
                if activeFeature == nil && !wide && !store.homeBanner.isEmpty {
                    HomeAdBannerView(
                        isAdmin: store.isAdmin,
                        onOpenSettings: {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                activeFeature = "APP广告"
                            }
                        }
                    )
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if activeFeature == nil {
                    HomeSyncStatusPillView(
                        loggedIn: store.isLoggedIn,
                        isStreaming: store.isStreaming
                    )
                    .padding(.trailing, 12)
                    .padding(.bottom, (!wide && !store.homeBanner.isEmpty) ? 82 : 14)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: store.toast)
            .task {
                while !Task.isCancelled {
                    await store.pollWebUpdate()
                    try? await Task.sleep(nanoseconds: 15_000_000_000)
                }
            }
            .sheet(isPresented: $showLogin) {
                LoginSheetView()
                    .environmentObject(store)
                    .presentationDetents([.medium])
            }
            .sheet(isPresented: $showNewProject) {
                NewProjectSheetView { name in
                    store.createProject(name: name)
                    selectedTab = 0
                }
                .presentationDetents([.height(260)])
            }
            .alert("我的账号", isPresented: $showAccountDialog) {
                Button("退出登录", role: .destructive) { store.logout() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("已登录爱剧AI账号，项目数据与网页端云端同步。")
            }
            .alert("删除项目", isPresented: $showDeleteConfirm) {
                Button("删除", role: .destructive) {
                    if let id = store.currentProject?.id {
                        store.deleteProject(id)
                    }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("删除「\(store.currentProject?.name ?? "当前项目")」？文稿、角色、分镜和对话会一起删除，删除后无法恢复。")
            }
            .alert("自动剧本检查", isPresented: Binding(
                get: { scriptIssues != nil || store.autoScriptCheck != nil },
                set: { if !$0 { scriptIssues = nil; store.autoScriptCheck = nil } }
            )) {
                Button("知道了", role: .cancel) { scriptIssues = nil; store.autoScriptCheck = nil }
            } message: {
                Text(scriptAlertMessage)
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.plainText],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    if let text = try? String(contentsOf: url, encoding: .utf8) {
                        store.importTxt(fileName: url.lastPathComponent, text: text)
                        selectedTab = 0
                    } else {
                        store.showToast("读取 TXT 文件失败")
                    }
                case .failure:
                    store.showToast("读取 TXT 文件失败")
                }
            }
        }
    }

}

struct BrandHeaderView: View {
    @EnvironmentObject var store: StudioStore
    let loggedIn: Bool
    let onHome: () -> Void
    let onAccount: () -> Void
    let onQuickAction: (String) -> Void

    private var versionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        return "v\(version)"
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text("爱")
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(AijuTheme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                Text("爱剧AI")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundColor(AijuTheme.text)
                Text(versionText)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color(hex: "9A4B20"))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color(hex: "FFF1E6"))
                    .overlay(Capsule().stroke(Color(hex: "FFD7BC"), lineWidth: 1))
                    .clipShape(Capsule())
                if !store.updateLabel.isEmpty {
                    Button {
                        if let url = URL(string: "https://rpgdy.aymnur.cn:8443/api/c/c7036a7c") {
                            UIApplication.shared.open(url)
                        }
                        store.acceptWebUpdate()
                    } label: {
                        Text(store.updateLabel)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(Color(hex: "B42318"))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color(hex: "FFE4E6"))
                            .overlay(Capsule().stroke(Color(hex: "FCA5A5"), lineWidth: 1))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            HStack(spacing: 2) {
                Button(action: onHome) {
                    Text("首页")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(AijuTheme.primary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(AijuTheme.primary.opacity(0.12))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                Button(action: { onQuickAction("会员充值") }) {
                    Text("会员充值")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(AijuTheme.textSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                if store.isAdmin {
                    Button(action: { onQuickAction("会员管理") }) {
                        Text("会员管理")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(AijuTheme.textSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
                Button(action: { onQuickAction("开户代理") }) {
                    Text("开户代理")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(AijuTheme.textSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                Spacer()
                Button(action: onAccount) {
                    Text(loggedIn ? "我的账号" : "登录")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(loggedIn ? AijuTheme.teal : AijuTheme.primary)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 0) {
                let navItems: [String] = store.isAdmin
                    ? ["AI翻唱工坊", "AI直播工坊", "AI视频工坊", "项目管理", "API模型配置"]
                    : ["AI翻唱工坊", "AI直播工坊", "AI视频工坊", "项目管理"]
                ForEach(navItems, id: \.self) { label in
                    Button(action: { onQuickAction(label) }) {
                        HStack(spacing: 2) {
                            Text(label == "API模型配置" ? "API 模型配置" : label)
                            if label == "AI视频工坊" {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 8, weight: .semibold))
                            }
                        }
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(AijuTheme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(AijuTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(AijuTheme.line.opacity(0.4), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.04), radius: 2, y: 1)
            .padding(.top, 1)
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(AijuTheme.bg)
    }
}

struct ProjectControlCardView: View {
    @EnvironmentObject var store: StudioStore
    let onCreateProject: () -> Void
    let onManage: () -> Void
    let onCheckScript: () -> Void
    let onDeleteProject: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 7) {
                Circle()
                    .fill(AijuTheme.primary)
                    .frame(width: 7, height: 7)
                Text("当前项目")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AijuTheme.textSecondary)
                Menu {
                    ForEach(store.projects) { project in
                        Button {
                            store.selectProject(project.id)
                        } label: {
                            Text(project.name + (project.isDemo ? "（内置示例）" : ""))
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(store.currentProject?.name ?? "未选择项目")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(AijuTheme.text)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                    .background(AijuTheme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(AijuTheme.line.opacity(0.8), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if store.currentProject != nil {
                HStack(spacing: 8) {
                    Button("保存") {
                        store.saveCurrentProject()
                    }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .opacity(store.isLoggedIn ? 1 : 0.45)
                    .disabled(!store.isLoggedIn)

                    Button("剧本检查") {
                        onCheckScript()
                    }
                    .buttonStyle(AijuOutlineButtonStyle())

                    Button(action: onDeleteProject) {
                        Text("删除")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Color(hex: "B3261E"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(AijuTheme.surface)
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(AijuTheme.line.opacity(0.8), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(10)
        .aijuCard()
    }
}

struct StepTabsCardView: View {
    @Binding var selectedTab: Int
    let loggedIn: Bool
    let onNewProject: () -> Void
    let onUploadScript: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 7) {
                ForEach(StudioTab.allCases) { tab in
                    let selected = selectedTab == tab.rawValue
                    Button {
                        selectedTab = tab.rawValue
                    } label: {
                        Text(tab.numberedTitle)
                            .font(.system(size: 13, weight: selected ? .bold : .semibold))
                            .foregroundColor(selected ? AijuTheme.primary : AijuTheme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(selected ? AijuTheme.primary.opacity(0.12) : AijuTheme.surfaceVariant.opacity(0.45))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .stroke(selected ? AijuTheme.primary.opacity(0.4) : AijuTheme.line.opacity(0.6), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 8) {
                Button {
                    onNewProject()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text("新建")
                    }
                }
                .buttonStyle(AijuPrimaryButtonStyle())
                .opacity(loggedIn ? 1 : 0.45)
                .disabled(!loggedIn)

                Button {
                    onUploadScript()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.up")
                        Text("上传剧本")
                    }
                }
                .buttonStyle(AijuOutlineButtonStyle())
                .opacity(loggedIn ? 1 : 0.45)
                .disabled(!loggedIn)
            }
        }
        .padding(10)
        .aijuCard()
    }
}

struct WideBrandHeaderView: View {
    @EnvironmentObject var store: StudioStore
    let screenWidth: CGFloat
    let loggedIn: Bool
    let onHome: () -> Void
    let onAccount: () -> Void
    let onQuickAction: (String) -> Void

    private var versionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        return "v\(version)"
    }

    private func navButton(_ title: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: active ? .bold : .medium))
                .foregroundColor(active ? AijuTheme.primary : AijuTheme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(active ? AijuTheme.primary.opacity(0.12) : Color.clear)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("爱")
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundColor(.white)
                    .frame(width: 40, height: 40)
                    .background(AijuTheme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 1) {
                    Text("爱剧AI")
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundColor(AijuTheme.text)
                    Text("DRAMA STUDIO")
                        .font(.system(size: 8.5, weight: .semibold))
                        .kerning(1.4)
                        .foregroundColor(AijuTheme.textSecondary.opacity(0.75))
                }

                Text(versionText)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color(hex: "9A4B20"))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(hex: "FFF1E6"))
                    .overlay(Capsule().stroke(Color(hex: "FFD7BC"), lineWidth: 1))
                    .clipShape(Capsule())

                if !store.updateLabel.isEmpty {
                    Button {
                        if let url = URL(string: "https://rpgdy.aymnur.cn:8443/api/c/c7036a7c") {
                            UIApplication.shared.open(url)
                        }
                        store.acceptWebUpdate()
                    } label: {
                        Text(store.updateLabel)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(Color(hex: "B42318"))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color(hex: "FFE4E6"))
                            .overlay(Capsule().stroke(Color(hex: "FCA5A5"), lineWidth: 1))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 8)

                HStack(spacing: 2) {
                    navButton("首页", active: true, action: onHome)
                    navButton("会员充值") { onQuickAction("会员充值") }
                    if store.isAdmin {
                        navButton("会员管理") { onQuickAction("会员管理") }
                    }
                    navButton("开户代理") { onQuickAction("开户代理") }

                    Button(action: onAccount) {
                        Text(loggedIn ? "我的账号" : "登录")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .background(loggedIn ? AijuTheme.teal : AijuTheme.primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 4)

                    HStack(spacing: 5) {
                        Circle()
                            .fill(AijuTheme.green)
                            .frame(width: 6, height: 6)
                        Text("服务在线 · 可用")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(Color(hex: "374151"))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.86))
                    .overlay(Capsule().stroke(Color(hex: "E5E7EB"), lineWidth: 1))
                    .clipShape(Capsule())
                    .padding(.leading, 6)
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 12)

            let availableWidth = max(0, screenWidth - 64)
            let linksWidth = min(availableWidth * 0.69, 666)
            let adWidth = min(max(0, availableWidth - linksWidth - 14), 420)
            HStack(spacing: 14) {
                Spacer(minLength: 0)
                if !store.homeBanner.isEmpty {
                    HomeAdBannerView(
                        isAdmin: store.isAdmin,
                        onOpenSettings: { onQuickAction("APP广告") },
                        wide: true
                    )
                    .frame(width: adWidth)
                }
                WideQuickLinksView(
                    isAdmin: store.isAdmin,
                    onQuickAction: onQuickAction
                )
                .frame(width: linksWidth)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 5)

            Divider().opacity(0.35)
        }
        .background(AijuTheme.bg)
    }
}

struct WideStudioTopBarView: View {
    @EnvironmentObject var store: StudioStore
    @Binding var selectedTab: Int
    let onCheckScript: () -> Void
    let onDeleteProject: () -> Void
    let onNewProject: () -> Void
    let onUploadScript: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                Circle()
                    .fill(AijuTheme.primary)
                    .frame(width: 7, height: 7)
                Text("当前项目")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AijuTheme.textSecondary)
                    .fixedSize()
                Menu {
                    ForEach(store.projects) { project in
                        Button {
                            store.selectProject(project.id)
                        } label: {
                            Text(project.name + (project.isDemo ? "（内置示例）" : ""))
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(store.currentProject?.name ?? "未选择项目")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(AijuTheme.text)
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 36)
                    .background(AijuTheme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(AijuTheme.line.opacity(0.8), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)

                if store.currentProject != nil {
                    Button("保存") {
                        store.saveCurrentProject()
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: "FF7D35"), Color(hex: "E64A10")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .buttonStyle(.plain)
                    .disabled(!store.isLoggedIn)
                    .opacity(store.isLoggedIn ? 1 : 0.45)

                    Button("剧本检查") {
                        onCheckScript()
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(AijuTheme.text)
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .background(AijuTheme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(AijuTheme.line.opacity(0.8), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .buttonStyle(.plain)

                    Button(action: onDeleteProject) {
                        Text("删除")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color(hex: "B3261E"))
                            .padding(.horizontal, 8)
                            .frame(height: 36)
                            .background(AijuTheme.surface)
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(AijuTheme.line.opacity(0.8), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 5) {
                ForEach(StudioTab.allCases) { tab in
                    let selected = selectedTab == tab.rawValue
                    Button {
                        selectedTab = tab.rawValue
                    } label: {
                        Text(tab.numberedTitle)
                            .font(.system(size: 12, weight: selected ? .bold : .semibold))
                            .foregroundColor(selected ? AijuTheme.primary : AijuTheme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .padding(.horizontal, 10)
                            .frame(height: 36)
                            .background(selected ? AijuTheme.primary.opacity(0.12) : AijuTheme.surfaceVariant.opacity(0.45))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(selected ? AijuTheme.primary.opacity(0.4) : AijuTheme.line.opacity(0.6), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 2)

                Button {
                    onNewProject()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "plus")
                        Text("新建")
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: "FF7D35"), Color(hex: "E64A10")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!store.isLoggedIn)
                .opacity(store.isLoggedIn ? 1 : 0.45)

                Button {
                    onUploadScript()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "square.and.arrow.up")
                        Text("上传剧本")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AijuTheme.text)
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .background(AijuTheme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(AijuTheme.line.opacity(0.8), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!store.isLoggedIn)
                .opacity(store.isLoggedIn ? 1 : 0.45)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .aijuCard()
    }
}

struct LoginSheetView: View {
    @EnvironmentObject var store: StudioStore
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var password = ""
    @State private var loading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("登录解锁完整功能")
                .font(.system(size: 21, weight: .bold))
            Text("使用爱剧AI账号登录（与网页端同一账号体系）。")
                .font(.system(size: 12))
                .foregroundColor(AijuTheme.textSecondary)
            AijuTextField(title: "账号", text: $username)
            AijuTextField(title: "密码", text: $password, isSecure: true)
            if let error = store.authError, !error.isEmpty {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "B42318"))
            }
            Button {
                guard !loading else { return }
                loading = true
                Task {
                    let ok = await store.login(username: username, password: password)
                    loading = false
                    if ok { dismiss() }
                }
            } label: {
                HStack(spacing: 8) {
                    if loading { ProgressView().tint(.white) }
                    Text(loading ? "正在登录…" : "登录")
                }
            }
            .buttonStyle(AijuPrimaryButtonStyle())
            .disabled(loading || username.trimmingCharacters(in: .whitespaces).isEmpty || password.trimmingCharacters(in: .whitespaces).isEmpty)
            .opacity(loading || username.trimmingCharacters(in: .whitespaces).isEmpty || password.trimmingCharacters(in: .whitespaces).isEmpty ? 0.55 : 1)
            Spacer(minLength: 0)
        }
        .padding(22)
        .background(AijuTheme.surface)
        .onAppear { store.authError = nil }
    }
}

struct NewProjectSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    let onCreate: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("新建项目")
                .font(.system(size: 21, weight: .bold))
            AijuTextField(title: "项目名称", text: $name)
            Button("创建") {
                onCreate(name)
                dismiss()
            }
            .buttonStyle(AijuPrimaryButtonStyle())
            Spacer(minLength: 0)
        }
        .padding(22)
        .background(AijuTheme.surface)
    }
}
