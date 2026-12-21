import SwiftUI

struct RealAgentFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onShowLogin: () -> Void

    @State private var loading = false
    @State private var error = ""
    @State private var items: [[String: Any]] = []
    @State private var commissions: [[String: Any]] = []
    @State private var withdrawals: [[String: Any]] = []
    @State private var name = ""
    @State private var contact = ""
    @State private var phone = ""
    @State private var wechat = ""
    @State private var region = ""
    @State private var level = "普通代理"
    @State private var note = ""
    @State private var creating = false
    @State private var withdrawAgent: [String: Any]?
    @State private var withdrawAmount = ""
    @State private var withdrawMethod = "alipay"
    @State private var withdrawNote = ""
    @State private var savingWithdraw = false
    @State private var toastText = ""

    private let levels = ["普通代理", "高级代理", "区域代理"]
    private var api: AijuVoiceApi { store.voiceApi }

    private func toast(_ s: String) {
        toastText = s
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if toastText == s { toastText = "" }
        }
    }

    private func money(_ cents: Int) -> String {
        String(format: "¥%.2f", Double(cents) / 100.0)
    }

    private func load() async {
        guard store.isLoggedIn else {
            error = "登录后查看和管理代理账户"
            items = []
            return
        }
        loading = true
        error = ""
        defer { loading = false }
        do {
            let r = try await api.agentsList()
            items = (r["items"] as? [[String: Any]]) ?? []
            commissions = (r["commissions"] as? [[String: Any]]) ?? []
            withdrawals = (r["withdrawals"] as? [[String: Any]]) ?? []
        } catch {
            self.error = (error as? VoiceApiError)?.message ?? error.localizedDescription
            items = []
        }
    }

    private var totalCommission: Int {
        commissions.reduce(0) { $0 + rfInt($1, "commission_cents", "amount_cents") }
    }
    private var availableTotal: Int {
        items.reduce(0) { $0 + rfInt($1, "available_cents") }
    }
    private var pendingWithdraw: Int {
        withdrawals.filter { ["pending", "approved"].contains(rfStr($0, "status")) }.reduce(0) { $0 + rfInt($1, "amount_cents") }
    }

    private func createAgent() {
        guard store.isLoggedIn, !creating else { return }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { toast("请填写代理名称"); return }
        if contact.trimmingCharacters(in: .whitespaces).isEmpty && phone.trimmingCharacters(in: .whitespaces).isEmpty && wechat.trimmingCharacters(in: .whitespaces).isEmpty {
            toast("请至少填写联系人、手机号或微信号中的一项")
            return
        }
        creating = true
        Task { @MainActor in
            do {
                let r = try await api.agentCreate([
                    "name": cleanName,
                    "contact": contact.trimmingCharacters(in: .whitespacesAndNewlines),
                    "phone": phone.trimmingCharacters(in: .whitespacesAndNewlines),
                    "wechat": wechat.trimmingCharacters(in: .whitespacesAndNewlines),
                    "region": region.trimmingCharacters(in: .whitespacesAndNewlines),
                    "level": level,
                    "note": note.trimmingCharacters(in: .whitespacesAndNewlines)
                ])
                creating = false
                let item = (r["item"] as? [String: Any]) ?? [:]
                name = ""
                contact = ""
                phone = ""
                wechat = ""
                region = ""
                note = ""
                toast("代理开户成功：\(rfStr(item, "code", "name"))")
                await load()
            } catch {
                creating = false
                toast("开户失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
        }
    }

    private func toggleStatus(_ item: [String: Any]) {
        let id = rfStr(item, "id")
        guard !id.isEmpty else { return }
        let next = rfStr(item, "status") == "active" ? "disabled" : "active"
        Task { @MainActor in
            do {
                _ = try await api.agentUpdate(["id": id, "status": next])
                toast(next == "active" ? "代理已启用" : "代理已停用")
                await load()
            } catch {
                toast("操作失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
        }
    }

    private func deleteAgent(_ item: [String: Any]) {
        let id = rfStr(item, "id")
        guard !id.isEmpty else { return }
        Task { @MainActor in
            do {
                _ = try await api.agentDelete(id: id)
                toast("代理记录已删除")
                await load()
            } catch {
                toast("删除失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
        }
    }

    private func submitWithdraw(_ item: [String: Any]) {
        guard !savingWithdraw else { return }
        let aid = rfStr(item, "id")
        guard !aid.isEmpty else { return }
        let yuan = Double(withdrawAmount.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let cents = Int(round(yuan * 100))
        guard cents >= 100 else { toast("最低提现金额为 ¥1.00"); return }
        savingWithdraw = true
        Task { @MainActor in
            do {
                _ = try await api.agentWithdraw([
                    "agent_id": aid,
                    "amount_cents": cents,
                    "method": withdrawMethod,
                    "note": withdrawNote.trimmingCharacters(in: .whitespacesAndNewlines)
                ])
                savingWithdraw = false
                withdrawAgent = nil
                withdrawAmount = ""
                withdrawNote = ""
                toast("提现申请已提交")
                await load()
            } catch {
                savingWithdraw = false
                toast("提现失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
        }
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    RealPageHeader(title: "开户代理", subtitle: "代理开户、推广链接、佣金与提现管理", onBack: onBack)
                    if !store.isLoggedIn {
                        FeatureGuestBannerView(onShowLogin: onShowLogin)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                AgentStatChipView(label: "我的代理", value: "\(items.count)")
                                AgentStatChipView(label: "启用中", value: "\(items.filter { rfStr($0, "status") != "disabled" }.count)")
                                AgentStatChipView(label: "累计提成", value: money(totalCommission))
                                AgentStatChipView(label: "可提现", value: money(availableTotal))
                                AgentStatChipView(label: "提现中", value: money(pendingWithdraw))
                            }
                        }
                        if loading {
                            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 24)
                        } else if !error.isEmpty {
                            RealCard("代理信息读取失败") {
                                Text(error).font(.system(size: 12)).foregroundColor(Color(hex: "B42318"))
                                Button("重试") { Task { await load() } }.buttonStyle(AijuOutlineButtonStyle())
                            }
                        }

                        RealCard("新增代理开户", subtitle: "填写代理信息后提交，生成唯一代理编号和推广链接") {
                            AijuTextField(title: "代理名称（必填）", text: $name).disabled(creating)
                            AijuTextField(title: "联系人", text: $contact).disabled(creating)
                            HStack(spacing: 8) {
                                AijuTextField(title: "手机号", text: $phone).disabled(creating)
                                AijuTextField(title: "微信号", text: $wechat).disabled(creating)
                            }
                            AijuTextField(title: "地区", text: $region).disabled(creating)
                            Text("代理级别").font(.system(size: 12, weight: .semibold)).foregroundColor(AijuTheme.textSecondary)
                            HStack(spacing: 8) {
                                ForEach(levels, id: \.self) { lv in
                                    ChoiceChipView(label: lv, selected: level == lv) { if !creating { level = lv } }
                                }
                            }
                            AijuTextEditor(text: $note, placeholder: "备注（选填）", minHeight: 60).disabled(creating)
                            Button(creating ? "正在开户…" : "确认开户") { createAgent() }
                                .buttonStyle(AijuPrimaryButtonStyle())
                                .disabled(creating)
                        }

                        if items.isEmpty {
                            Text("还没有代理账户，填写上方信息即可开户。")
                                .font(.system(size: 12)).foregroundColor(AijuTheme.textSecondary)
                        } else {
                            RealCard("我的代理账户") {
                                ForEach(items.indices, id: \.self) { idx in
                                    let item = items[idx]
                                    let code = rfStr(item, "code")
                                    let status = rfStr(item, "status")
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack {
                                            Text(rfStr(item, "name")).font(.system(size: 14, weight: .bold)).foregroundColor(AijuTheme.text)
                                            Spacer()
                                            Text(status == "disabled" ? "已停用" : "启用中")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundColor(status == "disabled" ? Color(hex: "B42318") : AijuTheme.green)
                                                .padding(.horizontal, 6).padding(.vertical, 2)
                                                .background((status == "disabled" ? Color(hex: "B42318") : AijuTheme.green).opacity(0.12))
                                                .clipShape(Capsule())
                                        }
                                        Text("编号 \(code) · \(rfStr(item, "level", "普通代理"))")
                                            .font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                                        Text("可提现 \(money(rfInt(item, "available_cents"))) · 累计提成 \(money(rfInt(item, "commission_cents", "total_commission_cents")))")
                                            .font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                                        if let link = URL(string: "https://ainiseo.com/aiju/studio/?ref=agent_\(code)"), !code.isEmpty {
                                            Text("推广链接：\(link.absoluteString)")
                                                .font(.system(size: 10)).foregroundColor(AijuTheme.primary).lineLimit(1)
                                            Button("复制推广链接") {
                                                UIPasteboard.general.string = link.absoluteString
                                                toast("推广链接已复制")
                                            }.font(.system(size: 11, weight: .bold)).buttonStyle(.plain)
                                        }
                                        HStack(spacing: 8) {
                                            Button("申请提现") {
                                                withdrawAgent = item
                                                withdrawAmount = ""
                                                withdrawNote = ""
                                                withdrawMethod = "alipay"
                                            }.font(.system(size: 12, weight: .bold)).buttonStyle(AijuOutlineButtonStyle())
                                            Button(status == "disabled" ? "启用" : "停用") { toggleStatus(item) }
                                                .font(.system(size: 12, weight: .bold)).buttonStyle(AijuOutlineButtonStyle())
                                            Button("删除") { deleteAgent(item) }
                                                .font(.system(size: 12, weight: .bold)).buttonStyle(AijuOutlineButtonStyle())
                                        }
                                    }
                                    .padding(10)
                                    .background(AijuTheme.surface)
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(AijuTheme.line.opacity(0.6), lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }
                        }

                        if !withdrawals.isEmpty {
                            RealCard("提现记录") {
                                ForEach(withdrawals.prefix(20).indices, id: \.self) { idx in
                                    let w = withdrawals[idx]
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("\(rfStr(w, "agent_name")) · \(money(rfInt(w, "amount_cents")))")
                                                .font(.system(size: 12, weight: .semibold))
                                            Text("\(rfStr(w, "method") == "wechat" ? "微信" : "支付宝") · \(rfStr(w, "status"))")
                                                .font(.system(size: 10)).foregroundColor(AijuTheme.textSecondary)
                                        }
                                        Spacer()
                                    }
                                    .padding(.vertical, 4)
                                }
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
        .sheet(isPresented: Binding(get: { withdrawAgent != nil }, set: { if !$0 { withdrawAgent = nil } })) {
            if let item = withdrawAgent {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("申请提现 · \(rfStr(item, "name"))").font(.system(size: 18, weight: .heavy))
                        Text("可提现余额：\(money(rfInt(item, "available_cents")))")
                            .font(.system(size: 12)).foregroundColor(AijuTheme.textSecondary)
                        AijuTextField(title: "提现金额（元）", text: $withdrawAmount).keyboardType(.decimalPad)
                        Text("提现方式").font(.system(size: 12, weight: .semibold)).foregroundColor(AijuTheme.textSecondary)
                        HStack(spacing: 8) {
                            ChoiceChipView(label: "支付宝", selected: withdrawMethod == "alipay") { withdrawMethod = "alipay" }
                            ChoiceChipView(label: "微信", selected: withdrawMethod == "wechat") { withdrawMethod = "wechat" }
                        }
                        AijuTextField(title: "备注（选填）", text: $withdrawNote)
                        HStack(spacing: 8) {
                            Button(savingWithdraw ? "正在提交…" : "提交提现") { submitWithdraw(item) }
                                .buttonStyle(AijuPrimaryButtonStyle())
                                .disabled(savingWithdraw)
                            Button("取消") { withdrawAgent = nil }
                                .buttonStyle(AijuOutlineButtonStyle())
                        }
                        Text("请先在网页端「开户代理」的编辑/收款中填写对应收款账号，否则提现会被拒绝。")
                            .font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                    }.padding(18)
                }
            }
        }
    }
}
