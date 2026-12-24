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
                LinearGradient(
                    colors: [Color(hex: "FFFAF3"), Color(hex: "F2EAE0")],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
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
                                        HomeEmptyStateView(loggedIn: store.isLoggedIn, onNewProject: { showNewProject = true })
                                        .frame(maxWidth: 520)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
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
                                        HomeEmptyStateView(loggedIn: store.isLoggedIn, onNewProject: { showNewProject = true })
                                        .frame(maxWidth: 520)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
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
                            .padding(.bottom, store.homeBanner.isEmpty ? 28 : 112)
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
                            .padding(.bottom, activeFeature == nil && !wide && !store.homeBanner.isEmpty ? 108 : 26)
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
            .onChange(of: store.requestedFeature) { next in
                guard let feature = next else { return }
                store.requestedFeature = nil
                withAnimation(.easeInOut(duration: 0.18)) {
                    activeFeature = feature
                }
            }
        }
    }

}

struct BrandHeaderView: View {
    @EnvironmentObject var store: StudioStore
    @ObservedObject private var uiConfig = AppUiConfigStore.shared
    let loggedIn: Bool
    let onHome: () -> Void
    let onAccount: () -> Void
    let onQuickAction: (String) -> Void

    private var versionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        return "v\(version)"
    }

    private var navItems: [String] {
        uiConfig.quickNavLabels(isAdmin: store.isAdmin)
    }

    private func heroNav(_ title: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: active ? .bold : .medium))
                .foregroundColor(active ? .white : Color.white.opacity(0.78))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(active ? Color.white.opacity(0.20) : Color.clear))
                .overlay(Capsule().stroke(active ? Color.white.opacity(0.26) : Color.clear, lineWidth: active ? 1 : 0))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "2A140D"), Color(hex: "5C2415"), Color(hex: "C94712")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Circle()
                    .fill(Color.white.opacity(0.06))
                    .frame(width: 164, height: 164)
                    .offset(x: 130, y: -72)
                Circle()
                    .fill(Color(hex: "FFC178").opacity(0.10))
                    .frame(width: 130, height: 130)
                    .offset(x: -150, y: 92)

                VStack(spacing: 0) {
                    HStack(spacing: 11) {
                        Text("爱")
                            .font(.system(size: 22, weight: .heavy))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.white.opacity(0.16))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Color.white.opacity(0.26), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(uiConfig.brandName)
                                .font(.system(size: 21, weight: .heavy))
                                .foregroundColor(.white)
                            Text("AI 短剧导演工作台")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(Color.white.opacity(0.72))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 6)
                        Button(action: onAccount) {
                            Text(loggedIn ? "我的账号" : "登录")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Color.white.opacity(0.15))
                                .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 1))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.bottom, 11)

                    HStack(spacing: 7) {
                        Text(versionText)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(Color.white.opacity(0.90))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.white.opacity(0.13))
                            .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
                            .clipShape(Capsule())
                        HStack(spacing: 4) {
                            Circle()
                                .fill(loggedIn ? Color(hex: "7CE3B0") : Color(hex: "E6C9A8"))
                                .frame(width: 6, height: 6)
                            Text(loggedIn ? "云端已同步" : "游客模式")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(Color.white.opacity(0.86))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.12))
                        .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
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
                                    .foregroundColor(Color(hex: "622307"))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 3)
                                    .background(Color(hex: "FFD9A8"))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer(minLength: 4)
                        Text("DIRECTOR")
                            .font(.system(size: 8, weight: .bold))
                            .kerning(1.7)
                            .foregroundColor(Color.white.opacity(0.36))
                    }
                    .padding(.bottom, 10)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            heroNav("首页", active: true, action: onHome)
                            heroNav("会员充值") { onQuickAction("会员充值") }
                            if store.isAdmin {
                                heroNav("会员管理") { onQuickAction("会员管理") }
                            }
                            heroNav("开户代理") { onQuickAction("开户代理") }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 15)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Text("创作工作台")
                        .font(.system(size: 12.5, weight: .heavy))
                        .foregroundColor(Color(hex: "2A1C13"))
                    Text("一站式 AI 短剧工具")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(Color(hex: "8A7564"))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text("左右滑动 →")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Color(hex: "B48E73"))
                        .lineLimit(1)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(navItems, id: \.self) { label in
                            HomeFeatureTileView(label: label) {
                                onQuickAction(label)
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(Color(hex: "FFFDF9"))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color(hex: "E8D9CA"), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: Color(hex: "3D2716").opacity(0.05), radius: 6, y: 2)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
}

struct ProjectControlCardView: View {
    @EnvironmentObject var store: StudioStore
    let onCreateProject: () -> Void
    let onManage: () -> Void
    let onCheckScript: () -> Void
    let onDeleteProject: () -> Void

    private var projectChars: Int {
        store.documentPlainText(for: store.currentProject).count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("片")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundColor(Color(hex: "D2521C"))
                    .frame(width: 36, height: 36)
                    .background(Color(hex: "FFEFE3"))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("当前项目")
                            .font(.system(size: 10.5, weight: .bold))
                            .kerning(1)
                            .foregroundColor(Color(hex: "8B7563"))
                        Spacer(minLength: 4)
                        Button(action: onManage) {
                            Text("项目管理 ›")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(Color(hex: "B45309"))
                        }
                        .buttonStyle(.plain)
                    }
                    Menu {
                        ForEach(store.projects) { project in
                            Button {
                                store.selectProject(project.id)
                            } label: {
                                Text(project.name + (project.isDemo ? "（内置示例）" : ""))
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(store.currentProject?.name ?? "未选择项目")
                                .font(.system(size: 16, weight: .heavy))
                                .foregroundColor(Color(hex: "2A1B12"))
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text("切换 ▾")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(Color(hex: "C4531C"))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color(hex: "FFF3E8"))
                                .overlay(Capsule().stroke(Color(hex: "F2D6BF"), lineWidth: 1))
                                .clipShape(Capsule())
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            if store.currentProject != nil {
                HStack(spacing: 8) {
                    HomeStatTileView(label: "文稿字数", value: "\(projectChars)")
                    HomeStatTileView(label: "角色", value: "\(store.currentProject?.characters.count ?? 0)")
                    HomeStatTileView(label: "分镜", value: "\(store.currentProject?.shots.count ?? 0)")
                }
                .padding(.top, 12)

                HStack(spacing: 8) {
                    Button {
                        store.saveCurrentProject()
                    } label: {
                        Text("保存")
                            .font(.system(size: 13, weight: .heavy))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                LinearGradient(
                                    colors: [Color(hex: "F26A2A"), Color(hex: "D64A12")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.isLoggedIn)
                    .opacity(store.isLoggedIn ? 1 : 0.45)

                    Button(action: onCheckScript) {
                        Text("剧本检查")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(Color(hex: "3A281C"))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(Color(hex: "FFFDF9"))
                            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color(hex: "DCC9B7"), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button(action: onDeleteProject) {
                        Text("删除")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(Color(hex: "B3261E"))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(Color(hex: "FFF5F2"))
                            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color(hex: "F3CEC3"), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: 86)
                }
                .padding(.top, 11)
            }
        }
        .padding(14)
        .background(Color(hex: "FFFDF9"))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color(hex: "E9DACB"), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Color(hex: "3D2716").opacity(0.06), radius: 6, y: 2)
    }
}

struct StepTabsCardView: View {
    @Binding var selectedTab: Int
    let loggedIn: Bool
    let onNewProject: () -> Void
    let onUploadScript: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Text("创作流程")
                    .font(.system(size: 12.5, weight: .heavy))
                    .foregroundColor(Color(hex: "2A1C13"))
                Text("从想法到成片")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(Color(hex: "907B69"))
                Spacer()
                Text("4 个步骤")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Color(hex: "B88E6D"))
            }

            HStack(spacing: 7) {
                ForEach(StudioTab.allCases) { tab in
                    let selected = selectedTab == tab.rawValue
                    Button {
                        selectedTab = tab.rawValue
                    } label: {
                        VStack(spacing: 4) {
                            Text("\(tab.rawValue + 1)")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundColor(selected ? .white : Color(hex: "7C6857"))
                                .frame(width: 24, height: 24)
                                .background(selected ? Color(hex: "E85D2A") : Color(hex: "EDE2D6"))
                                .clipShape(Circle())
                            Text(tab.title)
                                .font(.system(size: 11.5, weight: selected ? .heavy : .semibold))
                                .foregroundColor(selected ? Color(hex: "B84312") : Color(hex: "6C5A4A"))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(selected ? Color(hex: "FFF2E6") : Color(hex: "F9F4ED"))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(selected ? Color(hex: "E9A36E") : Color(hex: "EADFD4"), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 8) {
                Button {
                    onNewProject()
                } label: {
                    HStack(spacing: 4) {
                        Text("＋")
                            .font(.system(size: 15, weight: .heavy))
                        Text("新建项目")
                            .font(.system(size: 13, weight: .heavy))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: "F26A2A"), Color(hex: "D64A12")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!loggedIn)
                .opacity(loggedIn ? 1 : 0.45)

                Button {
                    onUploadScript()
                } label: {
                    Text("上传剧本")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(loggedIn ? Color(hex: "3A281C") : Color(hex: "9B8878"))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Color(hex: "FFFDF9"))
                        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color(hex: "DCC9B7"), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!loggedIn)
            }
        }
        .padding(12)
        .background(Color(hex: "FFFDF9"))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color(hex: "E9DACB"), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Color(hex: "3D2716").opacity(0.06), radius: 6, y: 2)
    }
}

struct WideBrandHeaderView: View {
    @EnvironmentObject var store: StudioStore
    @ObservedObject private var uiConfig = AppUiConfigStore.shared
    let screenWidth: CGFloat
    let loggedIn: Bool
    let onHome: () -> Void
    let onAccount: () -> Void
    let onQuickAction: (String) -> Void

    private var versionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        return "v\(version)"
    }

    private var navItems: [String] {
        uiConfig.quickNavLabels(isAdmin: store.isAdmin)
    }

    private func heroNav(_ title: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: active ? .bold : .medium))
                .foregroundColor(active ? .white : Color.white.opacity(0.78))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(active ? Color.white.opacity(0.20) : Color.clear))
                .overlay(Capsule().stroke(active ? Color.white.opacity(0.26) : Color.clear, lineWidth: active ? 1 : 0))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "2A140D"), Color(hex: "5C2415"), Color(hex: "C94712")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Circle()
                    .fill(Color.white.opacity(0.06))
                    .frame(width: 240, height: 240)
                    .offset(x: 420, y: -110)
                Circle()
                    .fill(Color(hex: "FFC178").opacity(0.10))
                    .frame(width: 180, height: 180)
                    .offset(x: -520, y: 95)

                VStack(spacing: 0) {
                    HStack(spacing: 11) {
                        Text("爱")
                            .font(.system(size: 22, weight: .heavy))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.white.opacity(0.16))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Color.white.opacity(0.26), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(uiConfig.brandName)
                                .font(.system(size: 20, weight: .heavy))
                                .foregroundColor(.white)
                            Text("AI DRAMA STUDIO · 一站式短剧导演工作台")
                                .font(.system(size: 9, weight: .semibold))
                                .kerning(1.1)
                                .foregroundColor(Color.white.opacity(0.64))
                                .lineLimit(1)
                        }
                        Text(versionText)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(Color.white.opacity(0.90))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.white.opacity(0.13))
                            .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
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
                                    .foregroundColor(Color(hex: "622307"))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 3)
                                    .background(Color(hex: "FFD9A8"))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer(minLength: 8)
                        HStack(spacing: 4) {
                            heroNav("首页", active: true, action: onHome)
                            heroNav("会员充值") { onQuickAction("会员充值") }
                            if store.isAdmin {
                                heroNav("会员管理") { onQuickAction("会员管理") }
                            }
                            heroNav("开户代理") { onQuickAction("开户代理") }
                            Button(action: onAccount) {
                                Text(loggedIn ? "我的账号" : "登录")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 7)
                                    .background(Color.white.opacity(0.18))
                                    .overlay(Capsule().stroke(Color.white.opacity(0.26), lineWidth: 1))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .padding(.leading, 2)
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(loggedIn ? Color(hex: "7CE3B0") : Color(hex: "E6C9A8"))
                                    .frame(width: 6, height: 6)
                                Text(loggedIn ? "云端已同步" : "游客模式")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundColor(Color.white.opacity(0.86))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.12))
                            .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
                            .clipShape(Capsule())
                        }
                    }
                    .padding(.bottom, 13)

                    HStack(spacing: 10) {
                        Text("快捷功能")
                            .font(.system(size: 10.5, weight: .bold))
                            .kerning(1.2)
                            .foregroundColor(Color.white.opacity(0.58))
                            .lineLimit(1)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(navItems, id: \.self) { label in
                                    Button {
                                        onQuickAction(label)
                                    } label: {
                                        HStack(spacing: 3) {
                                            Text(label == "API模型配置" ? "API 模型配置" : label)
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundColor(Color.white.opacity(0.92))
                                                .lineLimit(1)
                                            if label == "AI视频工坊" {
                                                Text("▾")
                                                    .font(.system(size: 10))
                                                    .foregroundColor(Color.white.opacity(0.68))
                                            }
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(Color.white.opacity(0.12))
                                        .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
                                        .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 4)

            if !store.homeBanner.isEmpty {
                HStack {
                    Spacer(minLength: 0)
                    HomeAdBannerView(
                        isAdmin: store.isAdmin,
                        onOpenSettings: { onQuickAction("APP广告") },
                        wide: true
                    )
                    .frame(width: min(420, max(0, screenWidth - 64)))
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 2)
            }
        }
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
