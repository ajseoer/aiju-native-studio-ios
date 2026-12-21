import SwiftUI

struct RealMemberAdminFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onOpenRecharge: () -> Void
    let onShowLogin: () -> Void

    @State private var loading = false
    @State private var error = ""
    @State private var users: [[String: Any]] = []
    @State private var plans: [[String: Any]] = []
    @State private var query = ""
    @State private var editingUser: [String: Any]?
    @State private var deletingUser: [String: Any]?
    @State private var editCredits = "0"
    @State private var editDays = "0"
    @State private var editPlan = ""
    @State private var editFree = false
    @State private var saving = false
    @State private var toastText = ""

    private var api: AijuVoiceApi { store.voiceApi }

    private func toast(_ s: String) {
        toastText = s
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if toastText == s { toastText = "" }
        }
    }

    private func load() async {
        guard store.isLoggedIn, store.isAdmin else {
            error = "需要管理员账号登录后查看"
            users = []
            plans = []
            return
        }
        loading = true
        error = ""
        defer { loading = false }
        do {
            let u = try await api.adminUsers()
            let p = try await api.memberCenter()
            users = (u["users"] as? [[String: Any]] ?? []).filter { o in
                if rfBool(o, "is_guest") { return false }
                let un = rfStr(o, "username")
                if un.lowercased().hasPrefix("guest_") { return false }
                if rfStr(o, "member_plan").lowercased() == "guest" { return false }
                return true
            }
            plans = (p["plans"] as? [[String: Any]] ?? []).filter { rfInt($0, "days") > 0 }
        } catch {
            self.error = (error as? VoiceApiError)?.message ?? error.localizedDescription
            users = []
        }
    }

    private var rows: [[String: Any]] {
        let kw = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = kw.isEmpty ? users : users.filter { u in
            rfStr(u, "username").lowercased().contains(kw) || rfStr(u, "nickname").lowercased().contains(kw)
        }
        return filtered.sorted { a, b in
            let ia = rfInt(a, "id")
            let ib = rfInt(b, "id")
            let ra = rfStr(a, "role") == "admin"
            let rb = rfStr(b, "role") == "admin"
            if ra != rb { return ra }
            return ia < ib
        }
    }

    private func planLabel(_ u: [String: Any]) -> String {
        let code = rfStr(u, "member_plan")
        let expire = rfInt(u, "member_expire")
        if expire <= 0 { return "普通用户" }
        if let p = plans.first(where: { rfStr($0, "code") == code }) {
            let n = rfStr(p, "name")
            return n.isEmpty ? code : n
        }
        if code == "gift" { return "赠送会员" }
        return code.isEmpty ? "会员" : code
    }

    private func expireLabel(_ u: [String: Any]) -> String {
        let ts = rfInt(u, "member_expire")
        if ts <= 0 { return "" }
        let f = DateFormatter()
        f.dateFormat = "yyyy/MM/dd"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }

    private func openEdit(_ u: [String: Any]) {
        editingUser = u
        editCredits = String(rfInt(u, "credits"))
        editDays = "0"
        editPlan = ""
        editFree = rfBool(u, "free_use")
    }

    private func saveEdit() {
        guard let u = editingUser, !saving else { return }
        let username = rfStr(u, "username")
        guard !username.isEmpty else { return }
        saving = true
        Task { @MainActor in
            do {
                let credits = Int(editCredits.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
                let days = max(0, Int(editDays.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0)
                _ = try await api.adminUpdateMember(
                    username: username,
                    credits: credits,
                    days: days,
                    planCode: editPlan,
                    free: editFree
                )
                saving = false
                editingUser = nil
                toast("已保存会员设置：\(username)")
                await load()
            } catch {
                saving = false
                toast("保存失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
        }
    }

    private func deleteUser(_ u: [String: Any]) {
        let username = rfStr(u, "username")
        guard !username.isEmpty else { return }
        Task { @MainActor in
            do {
                _ = try await api.adminDeleteMember(username: username)
                toast("已删除用户：\(username)")
                await load()
            } catch {
                toast("删除失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
        }
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    RealPageHeader(title: "会员管理", subtitle: "给用户设置会员、调整积分与会员时长", onBack: onBack)
                    if !store.isLoggedIn {
                        FeatureGuestBannerView(onShowLogin: onShowLogin)
                    } else if !store.isAdmin {
                        RealCard("需要管理员权限", subtitle: "会员管理仅对管理员开放") {
                            Text("当前账号不是管理员。")
                                .font(.system(size: 12))
                                .foregroundColor(AijuTheme.textSecondary)
                        }
                    } else {
                        HStack(spacing: 8) {
                            AijuTextField(title: "搜索用户名 / 昵称", text: $query)
                            Button("刷新") { Task { await load() } }
                                .buttonStyle(AijuOutlineButtonStyle())
                            Button("充值页") { onOpenRecharge() }
                                .buttonStyle(AijuOutlineButtonStyle())
                        }
                        if loading {
                            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
                        } else if !error.isEmpty {
                            RealCard("会员列表读取失败") {
                                Text(error).font(.system(size: 12)).foregroundColor(Color(hex: "B42318"))
                                Button("重试") { Task { await load() } }.buttonStyle(AijuOutlineButtonStyle())
                            }
                        } else if rows.isEmpty {
                            Text("没有找到用户").font(.system(size: 12)).foregroundColor(AijuTheme.textSecondary)
                        } else {
                            Text("共 \(rows.count) 个用户")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(AijuTheme.textSecondary)
                            ForEach(rows.indices, id: \.self) { idx in
                                let u = rows[idx]
                                let username = rfStr(u, "username")
                                let nickname = rfStr(u, "nickname")
                                let credits = rfInt(u, "credits")
                                let freeUse = rfBool(u, "free_use")
                                let exp = expireLabel(u)
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(username).font(.system(size: 14, weight: .bold)).foregroundColor(AijuTheme.text)
                                        if rfStr(u, "role") == "admin" {
                                            Text("管理员").font(.system(size: 10, weight: .bold)).foregroundColor(Color(hex: "6D28D9"))
                                                .padding(.horizontal, 6).padding(.vertical, 2).background(Color(hex: "6D28D9").opacity(0.12)).clipShape(Capsule())
                                        }
                                        Spacer()
                                        if !nickname.isEmpty {
                                            Text(nickname).font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                                        }
                                    }
                                    Text("\(credits) 积分 · \(planLabel(u))" + (freeUse ? " · 免积分" : "") + (exp.isEmpty ? "" : " · 到期 \(exp)"))
                                        .font(.system(size: 11))
                                        .foregroundColor(AijuTheme.textSecondary)
                                    HStack(spacing: 8) {
                                        Button("设置会员/积分") { openEdit(u) }
                                            .font(.system(size: 12, weight: .bold))
                                            .buttonStyle(AijuOutlineButtonStyle())
                                        Button("删除") { deletingUser = u }
                                            .font(.system(size: 12, weight: .bold))
                                            .buttonStyle(AijuOutlineButtonStyle())
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .aijuCard(radius: 14)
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
        .task { await load() }
        .sheet(isPresented: Binding(get: { editingUser != nil }, set: { if !$0 { editingUser = nil } })) {
            if let u = editingUser {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("设置会员 · \(rfStr(u, "username"))").font(.system(size: 18, weight: .heavy))
                        Text("当前：\(rfInt(u, "credits")) 积分 · \(planLabel(u))")
                            .font(.system(size: 12)).foregroundColor(AijuTheme.textSecondary)
                        Text("会员套餐").font(.system(size: 12, weight: .semibold)).foregroundColor(AijuTheme.textSecondary)
                        PickerBoxView(
                            selectedValue: editPlan,
                            options: [PickerOption(value: "", label: "不改变会员")] + plans.map { p in
                                PickerOption(value: rfStr(p, "code"), label: "\(rfStr(p, "name"))（\(rfInt(p, "days")) 天）")
                            },
                            onSelect: { code in
                                editPlan = code
                                if !code.isEmpty, let p = plans.first(where: { rfStr($0, "code") == code }) {
                                    editDays = "0"
                                }
                            }
                        )
                        AijuTextField(title: "会员天数（0=按套餐）", text: $editDays).keyboardType(.numberPad)
                        AijuTextField(title: "积分余额", text: $editCredits).keyboardType(.numbersAndPunctuation)
                        Toggle("开启免积分使用", isOn: $editFree).tint(AijuTheme.primary)
                        HStack(spacing: 8) {
                            Button(saving ? "正在保存…" : "保存设置") { saveEdit() }
                                .buttonStyle(AijuPrimaryButtonStyle())
                                .disabled(saving)
                            Button("取消") { editingUser = nil }
                                .buttonStyle(AijuOutlineButtonStyle())
                        }
                        Text("留空套餐表示不改变会员；积分按输入值直接覆盖；天数仅在套餐为空或自定义时生效。")
                            .font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                    }.padding(18)
                }
            }
        }
        .alert("删除用户", isPresented: Binding(get: { deletingUser != nil }, set: { if !$0 { deletingUser = nil } })) {
            Button("确认删除", role: .destructive) {
                if let u = deletingUser {
                    deletingUser = nil
                    deleteUser(u)
                }
            }
            Button("取消", role: .cancel) { deletingUser = nil }
        } message: {
            Text("确认删除用户「\(rfStr(deletingUser, "username"))」？删除后不可恢复。")
        }
    }
}

struct RealAppAdsFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onShowLogin: () -> Void

    @State private var loading = false
    @State private var saving = false
    @State private var error = ""
    @State private var configText = ""
    @State private var savedText = ""
    @State private var toastText = ""

    private var api: AijuVoiceApi { store.voiceApi }

    private func toast(_ s: String) {
        toastText = s
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if toastText == s { toastText = "" }
        }
    }

    private func load() async {
        guard store.isLoggedIn, store.isAdmin else {
            error = "需要管理员账号登录后查看"
            return
        }
        loading = true
        error = ""
        defer { loading = false }
        do {
            let r = try await api.appAdsGet()
            let cfg = r["config"] ?? [:]
            if let d = try? JSONSerialization.data(withJSONObject: cfg, options: [.prettyPrinted, .sortedKeys]),
               let s = String(data: d, encoding: .utf8) {
                configText = s
                savedText = s
            }
        } catch {
            self.error = (error as? VoiceApiError)?.message ?? error.localizedDescription
        }
    }

    private func save() {
        guard store.isLoggedIn, store.isAdmin, !saving else { return }
        guard let d = configText.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: d) else {
            toast("配置不是有效 JSON")
            return
        }
        saving = true
        Task { @MainActor in
            do {
                _ = try await api.appAdsSave(config: obj)
                saving = false
                savedText = configText
                toast("APP 广告配置已保存")
            } catch {
                saving = false
                toast("保存失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
        }
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    RealPageHeader(title: "APP 广告代码管理", subtitle: "管理 App 广告位与各平台广告代码", onBack: onBack)
                    if !store.isLoggedIn {
                        FeatureGuestBannerView(onShowLogin: onShowLogin)
                    } else if !store.isAdmin {
                        RealCard("需要管理员权限", subtitle: "APP 广告配置仅对管理员开放") {
                            Text("当前账号不是管理员。").font(.system(size: 12)).foregroundColor(AijuTheme.textSecondary)
                        }
                    } else if loading {
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
                    } else if !error.isEmpty {
                        RealCard("APP 广告配置读取失败") {
                            Text(error).font(.system(size: 12)).foregroundColor(Color(hex: "B42318"))
                            Button("重试") { Task { await load() } }.buttonStyle(AijuOutlineButtonStyle())
                        }
                    } else {
                        RealCard("广告配置 JSON", subtitle: "与网页端 /api/admin/app-ads 配置一致；修改后点击保存发布。") {
                            TextEditor(text: $configText)
                                .font(.system(size: 11, design: .monospaced))
                                .frame(minHeight: 420)
                                .padding(6)
                                .background(AijuTheme.bg.opacity(0.5))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            HStack(spacing: 8) {
                                Button(saving ? "正在保存…" : "保存并发布") { save() }
                                    .buttonStyle(AijuPrimaryButtonStyle())
                                    .disabled(saving || configText == savedText)
                                Button("重新读取") { Task { await load() } }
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
        .task { await load() }
    }
}
