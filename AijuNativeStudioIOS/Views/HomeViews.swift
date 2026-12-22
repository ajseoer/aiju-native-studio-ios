import SwiftUI
import UIKit
import Combine
import AVKit
import AVFoundation

struct ConversationCardView: View {
    @EnvironmentObject var store: StudioStore
    @Binding var prompt: String
    @Binding var selectedStyle: String
    @Binding var totalSeconds: Int
    var wide: Bool = false

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 7) {
                Circle()
                    .fill(AijuTheme.green)
                    .frame(width: 8, height: 8)
                Text("创作对话")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(AijuTheme.text)
                Spacer()
            }

            if wide {
                Text("写场景、对白、镜头，直接形成短剧剧本 · AI 导演 Agent（云端模型）")
                    .font(.system(size: 10.5))
                    .foregroundColor(AijuTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            // 上：输出面板（导演 Agent + 消息区）
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("导演 Agent")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(Color(hex: "9E4D20"))
                    Spacer()
                    Button("重来") {
                        store.resetAgentConversation()
                        if !store.isStreaming { prompt = "" }
                    }
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(Color(hex: "5F4B3B"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(AijuTheme.surface)
                    .overlay(Capsule().stroke(Color(hex: "704F32").opacity(0.16), lineWidth: 1))
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
                    .disabled(store.isStreaming)
                }

                if store.isStreaming {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(AijuTheme.primary)
                    if !store.directorProgress.isEmpty {
                        Text(store.directorProgress)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Color(hex: "9E4D20"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    ForEach(store.agentMessages) { message in
                        let editAction: (() -> Void)? = (store.isLoggedIn && !store.isStreaming) ? { prompt = message.content } : nil
                        AgentBubbleView(
                            message: message,
                            onEdit: editAction
                        )
                    }
                    if let choice = store.directorChoice, !store.isStreaming {
                        DirectorChoicePanelView(choice: choice)
                            .padding(.top, 6)
                    }
                }
                .padding(.top, 6)
                .padding(.bottom, 2)
            }
            .padding(.leading, 12)
            .padding(.trailing, 12)
            .padding(.top, 10)
            .padding(.bottom, 12)
            .background(Color(hex: "FFFDF8").opacity(0.84))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: "B83B12").opacity(0.10), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: Color(hex: "3D2716").opacity(0.05), radius: 4, y: 2)

            // 下：输入面板（输入框 -> 风格/时长/发送 -> AI 灵感提示）
            VStack(spacing: 8) {
                AijuTextEditor(
                    text: $prompt,
                    placeholder: "写清：主角是谁 + 遇到什么困境 + 想要的反转。\n也可以点下方 AI 灵感提示，直接填入或修改后发送。",
                    minHeight: 88
                )
                .disabled(!store.isLoggedIn || store.isStreaming)
                .opacity(store.isLoggedIn && !store.isStreaming ? 1 : 0.65)

                HStack(spacing: 6) {
                    PickerBoxView(
                        selectedValue: selectedStyle,
                        options: PromptLibrary.styles.map { PickerOption(value: $0, label: $0) },
                        onSelect: { newStyle in
                            selectedStyle = newStyle
                            totalSeconds = PromptLibrary.autoTotalForStyle(newStyle)
                        }
                    )
                    .disabled(!store.isLoggedIn || store.isStreaming)
                    .frame(maxWidth: .infinity)

                    PickerBoxView(
                        selectedValue: String(totalSeconds),
                        options: PromptLibrary.durations.map {
                            PickerOption(value: String($0), label: PromptLibrary.durationLabel($0))
                        },
                        onSelect: { value in
                            if let seconds = Int(value) { totalSeconds = seconds }
                        }
                    )
                    .disabled(!store.isLoggedIn || store.isStreaming)
                    .frame(maxWidth: .infinity)

                    if store.isStreaming {
                        Button("停止") {
                            store.stopStreaming()
                        }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(AijuTheme.primary)
                        .frame(width: 104, height: 46)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(AijuTheme.primary.opacity(0.5), lineWidth: 1))
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !text.isEmpty else { return }
                            store.submitPrompt(prompt: text, style: selectedStyle, totalSeconds: totalSeconds)
                            prompt = ""
                        } label: {
                            Text("➤ 发送")
                                .font(.system(size: 13, weight: .heavy))
                                .foregroundColor(.white)
                                .frame(width: 104, height: 46)
                                .background(AijuTheme.primary)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(!store.isLoggedIn || store.isStreaming)
                        .opacity(store.isLoggedIn && !store.isStreaming ? 1 : 0.45)
                    }
                }

                if !store.isLoggedIn {
                    Text("游客模式：登录后可填写想法、选择风格与单集时长并使用 AI 生成。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                IdeaSuggestionsPanelView(
                    style: selectedStyle,
                    onPick: { idea in
                        if !store.isLoggedIn {
                            store.showToast("游客模式：请先登录后使用 AI 灵感提示")
                        } else if !store.isStreaming {
                            prompt = idea
                            store.showToast("已填入输入框，可以直接修改或发送")
                        }
                    }
                )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(hex: "FFFDF8").opacity(0.30))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: "B83B12").opacity(0.09), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .padding(12)
        .aijuCard(color: AijuTheme.chatBg, radius: 18, borderColor: AijuTheme.primaryDark.opacity(0.12))
    }
}

struct DirectorChoicePanelView: View {
    @EnvironmentObject var store: StudioStore
    let choice: DirectorChoiceState
    private let badges = ["①", "②", "③", "④", "⑤"]

    private func badgeText(_ idx: Int) -> String {
        idx < badges.count ? badges[idx] : "\(idx + 1)."
    }

    var body: some View {
        if choice.stage == "write_confirm" {
            writeConfirmView
        } else {
            choiceView
        }
    }

    private var writeConfirmView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(choice.title)
                .font(.system(size: 14, weight: .heavy))
                .foregroundColor(Color(hex: "2F231A"))
            Text(choice.question)
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: "5A4636"))
                .fixedSize(horizontal: false, vertical: true)
            Button {
                store.confirmWriteDirectorEpisode()
            } label: {
                Text("按大纲写第 1 集")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(AijuTheme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "FFFDF9"))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: "704F32").opacity(0.16), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var choiceView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(choice.stage.uppercased())
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(Color(hex: "B4531B"))
                Text(choice.title)
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(Color(hex: "2F231A"))
                    .lineLimit(1)
            }
            if !choice.question.isEmpty {
                Text(choice.question)
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: "5A4636"))
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(choice.options) { opt in
                Button {
                    store.chooseDirectorOption(opt.index)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(badgeText(opt.index))
                                .font(.system(size: 15, weight: .heavy))
                                .foregroundColor(Color(hex: "C25A1E"))
                            Text(opt.title)
                                .font(.system(size: 13, weight: .heavy))
                                .foregroundColor(Color(hex: "2F231A"))
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            if opt.index == choice.recommended {
                                Text("推荐")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(Color(hex: "1F7A4B"))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color(hex: "DFF3E5"))
                                    .clipShape(Capsule())
                            }
                        }
                        if choice.stage == "outline" {
                            if !opt.outline.isEmpty {
                                Text(opt.outline)
                                    .font(.system(size: 11))
                                    .foregroundColor(Color(hex: "3A2C20"))
                                    .lineSpacing(3)
                                    .lineLimit(10)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.top, 2)
                            }
                        } else {
                            ForEach(Array(opt.fields.enumerated()), id: \.offset) { _, f in
                                if f.count >= 2 && f[0] != "方向名" {
                                    HStack(alignment: .top, spacing: 2) {
                                        Text("\(f[0])：")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(Color(hex: "B4531B"))
                                        Text(f[1])
                                            .font(.system(size: 11))
                                            .foregroundColor(Color(hex: "3A2C20"))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    .padding(.top, 1)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(opt.index == choice.recommended ? Color(hex: "FFF8ED") : Color(hex: "FFFEFB"))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(opt.index == choice.recommended ? Color(hex: "E09B55") : Color(hex: "704F32").opacity(0.18), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            if !choice.reason.isEmpty {
                Text("导演推荐理由：\(choice.reason)")
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: "7A5A42"))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("请选择一个方向后继续；不会自动替你选择。需要新方向可点「换一批」。")
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: "7A5A42"))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                if choice.stage == "genre" {
                    miniButton("①+②混搭") { store.mixDirectorGenre() }
                    miniButton("你来定") { store.decideDirectorGenre() }
                } else {
                    Button {
                        store.useRecommendedDirectorOption()
                    } label: {
                        Text("使用推荐项并继续")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(AijuTheme.primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                miniButton("↻ 换一批") { store.refreshDirectorChoice() }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "FFFDF9"))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: "704F32").opacity(0.16), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func miniButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(hex: "5F4B3B"))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color(hex: "FFFDF9"))
                .overlay(Capsule().stroke(Color(hex: "704F32").opacity(0.22), lineWidth: 1))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct AgentFileBubbleView: View {
    @EnvironmentObject var store: StudioStore
    let message: AgentMessage
    let title: String
    @State private var expanded: Bool

    init(message: AgentMessage, title: String) {
        self.message = message
        self.title = title
        _expanded = State(initialValue: message.fileOpen)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Button {
                expanded.toggle()
            } label: {
                HStack(spacing: 5) {
                    Text(expanded ? "▾" : "▸")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Color(hex: "9E4D20"))
                    Text(title)
                        .font(.system(size: 12.5, weight: .heavy))
                        .foregroundColor(Color(hex: "2F231A"))
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    Text(message.fileMeta ?? "已更新")
                        .font(.system(size: 10.5))
                        .foregroundColor(Color(hex: "7A5A42"))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if expanded {
                Text(message.content)
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "2F231A"))
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Button("复制") {
                        UIPasteboard.general.string = message.content
                        store.showToast("已复制")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color(hex: "5A4636"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.85))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: "704F32").opacity(0.22), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "FFFDF9"))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: "704F32").opacity(0.16), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct AgentBubbleView: View {
    @EnvironmentObject var store: StudioStore
    let message: AgentMessage
    var onEdit: (() -> Void)? = nil

    var body: some View {
        if let title = message.fileTitle, !title.isEmpty {
            AgentFileBubbleView(message: message, title: title)
        } else if message.role == "user" {
            HStack {
                Spacer(minLength: 36)
                Text(message.content)
                    .font(.system(size: 12.5))
                    .foregroundColor(Color(hex: "7A2308"))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 9)
                    .background(AijuTheme.primarySoft)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        } else {
            VStack(alignment: .leading, spacing: 5) {
                Text("导演")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color(hex: "7A2308"))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(AijuTheme.primarySoft.opacity(0.85))
                    .clipShape(Capsule())
                if message.streaming {
                    HStack(spacing: 5) {
                        ProgressView().scaleEffect(0.55)
                        Text("Agent 正在生成…")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(AijuTheme.primary)
                    }
                }
                Text(message.content)
                    .font(.system(size: 12.5))
                    .foregroundColor(Color(hex: "2F231A"))
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 7) {
                    Spacer()
                    Button("复制") {
                        UIPasteboard.general.string = message.content
                        store.showToast("已复制")
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(Color(hex: "5A4636"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.85))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: "704F32").opacity(0.22), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .buttonStyle(.plain)
                    if let onEdit = onEdit {
                        Button("编辑") { onEdit() }
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(Color(hex: "5A4636"))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.85))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: "704F32").opacity(0.22), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .buttonStyle(.plain)
                    }
                }
                .padding(.top, 3)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: "FFFDF9"))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: "704F32").opacity(0.12), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: Color(hex: "3D2716").opacity(0.05), radius: 4, y: 2)
        }
    }
}

struct IdeaSuggestionsPanelView: View {
    let style: String
    let onPick: (String) -> Void

    @State private var batchIndex = 0
    @State private var currentIndex = 0
    private let timer = Timer.publish(every: 4.5, on: .main, in: .common).autoconnect()

    private var prompts: [String] {
        PromptLibrary.batch(style, index: batchIndex)
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 5) {
                Text("✦ AI 灵感提示 · 点击填入")
                    .font(.system(size: 11.5, weight: .heavy))
                    .foregroundColor(Color(hex: "9A481C"))
                    .lineLimit(1)
                Text(style)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(Color(hex: "79563D"))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.75))
                    .overlay(Capsule().stroke(Color(hex: "C4662F").opacity(0.2), lineWidth: 1))
                    .clipShape(Capsule())
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button("↻ 换一批") {
                    let count = PromptLibrary.batchCount(style)
                    batchIndex = count > 0 ? (batchIndex + 1) % count : 0
                    currentIndex = 0
                }
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(Color(hex: "5F4B3B"))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Color(hex: "FFFDF9"))
                .overlay(Capsule().stroke(Color(hex: "704F32").opacity(0.2), lineWidth: 1))
                .clipShape(Capsule())
                .buttonStyle(.plain)
            }

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(prompts.enumerated()), id: \.offset) { entry in
                            let index = entry.offset
                            let text = entry.element
                            Button {
                                onPick(text)
                            } label: {
                                HStack(spacing: 6) {
                                    Text(text)
                                        .font(.system(size: 10.5))
                                        .foregroundColor(Color(hex: "33261C"))
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 2)
                                    ZStack {
                                        Circle()
                                            .fill(AijuTheme.primarySoft)
                                            .frame(width: 26, height: 26)
                                        Text("↗")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundColor(Color(hex: "7A2308"))
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .frame(width: 285, height: 46, alignment: .leading)
                                .background(Color(hex: "FFFEFB"))
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color(hex: "704F32").opacity(0.18), lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .shadow(color: Color(hex: "3D2716").opacity(0.04), radius: 2, y: 1)
                            }
                            .buttonStyle(.plain)
                            .id(index)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(height: 50)
                .onReceive(timer) { _ in
                    guard prompts.count > 1 else { return }
                    currentIndex = (currentIndex + 1) % prompts.count
                    withAnimation(.easeInOut(duration: 0.3)) {
                        proxy.scrollTo(currentIndex, anchor: .leading)
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.clear)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: "C4662F").opacity(0.16), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onChange(of: style) { _ in
            batchIndex = 0
            currentIndex = 0
        }
        .onChange(of: batchIndex) { _ in
            currentIndex = 0
        }
    }
}

struct HomeAdBannerView: View {
    @EnvironmentObject var store: StudioStore
    let isAdmin: Bool
    let onOpenSettings: () -> Void
    var wide: Bool = false
    @Environment(\.openURL) private var openURL

    private func bannerText(_ key: String, _ fallback: String) -> String {
        let v = (store.homeBanner[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return v.isEmpty ? fallback : v
    }

    var body: some View {
        let title = bannerText("title", "爱剧-APP下载")
        let cta = bannerText("cta", "立即下载")
        let link = bannerText("link", "https://ainiseo.com/aiju/studio/app")
        if wide {
            ZStack(alignment: .top) {
                Button {
                    if let url = URL(string: link) { openURL(url) }
                } label: {
                    HStack(spacing: 8) {
                        Text("爱")
                            .font(.system(size: 18, weight: .heavy))
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .background(Color(hex: "E8661C"))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(title)
                                .font(.system(size: 13, weight: .heavy))
                                .foregroundColor(AijuTheme.text)
                                .lineLimit(1)
                            Text("解锁全部 AI 工坊、4K 导出与无限次生成")
                                .font(.system(size: 9.5))
                                .foregroundColor(AijuTheme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        Text(cta)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color(hex: "E8661C"))
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 56)
                    .background(Color(hex: "FFFDF9"))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: "B83B12").opacity(0.14), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .shadow(color: Color(hex: "50371C").opacity(0.14), radius: 5, y: 2)
                }
                .buttonStyle(.plain)
                HStack {
                    Text("广告")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color(hex: "2A2521"))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Spacer()
                    if isAdmin {
                        Button(action: onOpenSettings) {
                            Text("设置")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(Color(hex: "5F4B3B"))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Color(hex: "F1EDE5"))
                                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Color(hex: "B83B12").opacity(0.12), lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .offset(y: -7)
            }
        } else {
            ZStack(alignment: .top) {
                Button {
                    if let url = URL(string: link) { openURL(url) }
                } label: {
                    HStack(spacing: 9) {
                        Text("爱")
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundColor(.white)
                            .frame(width: 40, height: 40)
                            .background(Color(hex: "E8661C"))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Text(title)
                            .font(.system(size: 13.5, weight: .heavy))
                            .foregroundColor(AijuTheme.text)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(cta)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(Color(hex: "E8661C"))
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 58, maxHeight: 58)
                    .background(Color(hex: "FFFDF9"))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: "B83B12").opacity(0.14), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: Color(hex: "50371C").opacity(0.18), radius: 8, y: 4)
                }
                .buttonStyle(.plain)
                HStack {
                    Text("广告")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color(hex: "2A2521"))
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    Spacer()
                    if isAdmin {
                        Button(action: onOpenSettings) {
                            Text("设置")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(Color(hex: "5F4B3B"))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color(hex: "F1EDE5"))
                                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color(hex: "B83B12").opacity(0.12), lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .offset(y: -8)
            }
        }
    }
}

struct WideQuickLinksView: View {
    let isAdmin: Bool
    let onQuickAction: (String) -> Void

    var body: some View {
        let items: [String] = isAdmin
            ? ["AI翻唱工坊", "AI直播工坊", "AI视频工坊", "项目管理", "API 模型配置"]
            : ["AI翻唱工坊", "AI直播工坊", "AI视频工坊", "项目管理"]

        HStack(spacing: 2) {
            Text("快捷功能")
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(AijuTheme.textSecondary)
                .fixedSize()
            Rectangle()
                .fill(AijuTheme.line.opacity(0.5))
                .frame(width: 1, height: 18)
                .padding(.horizontal, 4)
            ForEach(items, id: \.self) { display in
                Button {
                    onQuickAction(display == "API 模型配置" ? "API模型配置" : display)
                } label: {
                    HStack(spacing: 2) {
                        Text(display)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(AijuTheme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        if display == "AI视频工坊" {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundColor(AijuTheme.textSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .background(AijuTheme.surface)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(AijuTheme.line.opacity(0.4), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: Color.black.opacity(0.04), radius: 2, y: 1)
    }
}

struct HomeSyncStatusPillView: View {
    let loggedIn: Bool
    let isStreaming: Bool

    var body: some View {
        let label = isStreaming ? "生成中…" : (loggedIn ? "云端已同步" : "游客模式")
        HStack(spacing: 5) {
            Circle()
                .fill(loggedIn || isStreaming ? AijuTheme.green : AijuTheme.textSecondary)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Color(hex: "374151"))
        }
        .frame(height: 30)
        .padding(.horizontal, 11)
        .background(Color.white.opacity(0.94))
        .overlay(Capsule().stroke(Color(hex: "E5E7EB"), lineWidth: 1))
        .clipShape(Capsule())
        .shadow(color: Color(hex: "101828").opacity(0.10), radius: 4, y: 2)
    }
}

struct CreationStudioCardView: View {
    @EnvironmentObject var store: StudioStore
    @State private var rightTab = 0

    private var segments: [ScriptSegment] {
        (store.currentProject?.segments ?? []).sorted(by: { $0.startSec < $1.startSec })
    }

    private var chars: Int {
        segments.reduce(0) { $0 + $1.content.count }
    }

    private var shotCount: Int {
        store.currentProject?.shots.count ?? 0
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(AijuTheme.green)
                            .frame(width: 8, height: 8)
                        Text("创作台")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(AijuTheme.text)
                    }
                    Text("方案与分镜 · 文稿 \(chars) 字")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                HStack(spacing: 2) {
                    Button {
                        rightTab = 0
                    } label: {
                        Text("▤ 方案")
                            .font(.system(size: 12, weight: rightTab == 0 ? .bold : .medium))
                            .foregroundColor(rightTab == 0 ? AijuTheme.primary : AijuTheme.textSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(rightTab == 0 ? AijuTheme.surface : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    Button {
                        rightTab = 1
                    } label: {
                        Text("▥ 文稿")
                            .font(.system(size: 12, weight: rightTab == 1 ? .bold : .medium))
                            .foregroundColor(rightTab == 1 ? AijuTheme.primary : AijuTheme.textSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(rightTab == 1 ? AijuTheme.surface : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(3)
                .background(AijuTheme.surfaceVariant.opacity(0.8))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if rightTab == 0 {
                VStack(alignment: .leading, spacing: 8) {
                    Text("从文稿生成分镜")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(AijuTheme.text)
                    Text("文稿写好后，用专业分镜接口拆成 12 字段镜头，再合成 45 秒视频分镜；不改写台词。")
                        .font(.system(size: 13))
                        .foregroundColor(AijuTheme.textSecondary)
                    Text("当前文稿 \(chars) 字")
                        .font(.system(size: 14))
                        .foregroundColor(AijuTheme.text)
                        .padding(.top, 4)
                    Button {
                        store.regenerateStoryboard()
                    } label: {
                        Text("拆成 45 秒分镜")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 11)
                            .background(AijuTheme.primary)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.isLoggedIn || store.isStreaming)
                    .opacity(store.isLoggedIn && !store.isStreaming ? 1 : 0.45)
                    Text("专业分镜按量扣积分，失败自动退；不可用时自动用本地拆分。" + (shotCount > 0 ? " 当前已有 \(shotCount) 条分镜。" : ""))
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(hex: "FFFDFB"))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(AijuTheme.line.opacity(0.65), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("剧本文稿")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(AijuTheme.text)
                        Spacer()
                        Button("+ 片段") { store.addSegment() }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.primary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(AijuTheme.line.opacity(0.8), lineWidth: 1))
                            .buttonStyle(.plain)
                            .disabled(!store.isLoggedIn)
                            .opacity(store.isLoggedIn ? 1 : 0.45)
                        ShareLink(item: store.exportScriptText()) {
                            Text("导出TXT")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(AijuTheme.primary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(AijuTheme.line.opacity(0.8), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(!store.isLoggedIn)
                        .opacity(store.isLoggedIn ? 1 : 0.45)
                    }
                    if !store.isLoggedIn {
                        GuestBannerView()
                    }
                    if segments.isEmpty {
                        EmptyHintView(text: "还没有剧本内容。可以在上方填写想法或点击 AI 灵感提示，让 Agent 生成 45 秒分段剧本。")
                    } else {
                        ForEach(segments.indices, id: \.self) { index in
                            let segment = segments[index]
                            SegmentEditorCard(index: index, segmentID: segment.id, canEdit: store.isLoggedIn)
                        }
                    }
                }
            }
        }
        .padding(12)
        .aijuCard(color: .white, radius: 16, borderColor: Color(hex: "18140E").opacity(0.06))
    }
}

struct SegmentEditorCard: View {
    @EnvironmentObject var store: StudioStore
    let index: Int
    let segmentID: UUID
    let canEdit: Bool

    private var segment: ScriptSegment? {
        store.currentProject?.segments.first(where: { $0.id == segmentID })
    }

    var body: some View {
        if let segment = segment {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("第\(index + 1)段")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(AijuTheme.text)
                    Spacer()
                    Text("\(segment.startSec)–\(segment.endSec)秒")
                        .font(.system(size: 12))
                        .foregroundColor(AijuTheme.textSecondary)
                    if canEdit {
                        Button {
                            store.deleteSegment(segment)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 13))
                                .foregroundColor(AijuTheme.textSecondary)
                                .frame(width: 30, height: 30)
                        }
                        .buttonStyle(.plain)
                    }
                }
                AijuTextEditor(
                    text: Binding(
                        get: { segment.content },
                        set: { newValue in
                            var updated = segment
                            updated.content = newValue
                            store.updateSegment(updated)
                        }
                    ),
                    placeholder: "剧本文本",
                    minHeight: 96
                )
                .disabled(!canEdit)
                .opacity(canEdit ? 1 : 0.75)
            }
            .padding(12)
            .background(AijuTheme.surface)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(AijuTheme.line.opacity(0.55), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

struct GuestBannerView: View {
    var body: some View {
        Text("游客只读模式：示例内容不可编辑；登录后解锁新建、编辑、AI 完整生成、保存与导出。")
            .font(.system(size: 12))
            .foregroundColor(Color(hex: "7A2308"))
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AijuTheme.primarySoft)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct EmptyHintView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundColor(AijuTheme.textSecondary)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AijuTheme.surfaceVariant.opacity(0.5))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct CharactersTabView: View {
    @EnvironmentObject var store: StudioStore

    private var characters: [CharacterProfile] {
        store.currentProject?.characters ?? []
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Button("从剧本提取角色") { store.regenerateCharacters() }
                    .buttonStyle(AijuOutlineButtonStyle())
                    .disabled(!store.isLoggedIn || (store.currentProject?.segments.isEmpty ?? true))
                    .opacity(store.isLoggedIn && !(store.currentProject?.segments.isEmpty ?? true) ? 1 : 0.45)
                Button("+ 角色") { store.addCharacter() }
                    .buttonStyle(AijuOutlineButtonStyle())
                    .disabled(!store.isLoggedIn)
                    .opacity(store.isLoggedIn ? 1 : 0.45)
            }
            if !store.isLoggedIn {
                GuestBannerView()
            }
            if characters.isEmpty {
                EmptyHintView(text: "还没有角色。生成剧本后会自动提取，也可以手动添加角色。")
            } else {
                ForEach(characters.indices, id: \.self) { index in
                    let character = characters[index]
                    CharacterEditorCard(index: index, characterID: character.id, canEdit: store.isLoggedIn)
                }
            }
        }
    }
}

struct CharacterEditorCard: View {
    @EnvironmentObject var store: StudioStore
    let index: Int
    let characterID: UUID
    let canEdit: Bool

    private var character: CharacterProfile? {
        store.currentProject?.characters.first(where: { $0.id == characterID })
    }

    var body: some View {
        if let character = character {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("角色 \(index + 1)")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(AijuTheme.text)
                    Spacer()
                    if canEdit {
                        Button {
                            store.deleteCharacter(character)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 13))
                                .foregroundColor(AijuTheme.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                AijuTextField(title: "角色名", text: Binding(
                    get: { character.name },
                    set: { var c = character; c.name = $0; store.updateCharacter(c) }
                ))
                .disabled(!canEdit)
                AijuTextEditor(text: Binding(
                    get: { character.persona },
                    set: { var c = character; c.persona = $0; store.updateCharacter(c) }
                ), placeholder: "人设描述", minHeight: 60)
                .disabled(!canEdit)
                AijuTextEditor(text: Binding(
                    get: { character.appearance },
                    set: { var c = character; c.appearance = $0; store.updateCharacter(c) }
                ), placeholder: "外貌 / 形象描述", minHeight: 60)
                .disabled(!canEdit)
            }
            .padding(12)
            .aijuCard(radius: 14)
        }
    }
}

struct StoryboardTabView: View {
    @EnvironmentObject var store: StudioStore
    @State private var checkLines: [String]?

    private var shots: [StoryboardShot] {
        store.currentProject?.shots ?? []
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Button("从剧本生成分镜") { store.regenerateStoryboard() }
                    .buttonStyle(AijuOutlineButtonStyle())
                    .disabled(!store.isLoggedIn || (store.currentProject?.segments.isEmpty ?? true))
                    .opacity(store.isLoggedIn && !(store.currentProject?.segments.isEmpty ?? true) ? 1 : 0.45)
                Button("分镜检查") {
                    Task { checkLines = await store.checkStoryboardWithRules() }
                }
                .buttonStyle(AijuOutlineButtonStyle())
                .disabled(!store.isLoggedIn || shots.isEmpty)
                .opacity(store.isLoggedIn && !shots.isEmpty ? 1 : 0.45)
                Button("+ 分镜") { store.addShot() }
                    .buttonStyle(AijuOutlineButtonStyle())
                    .disabled(!store.isLoggedIn)
                    .opacity(store.isLoggedIn ? 1 : 0.45)
                ShareLink(item: store.exportStoryboardText()) {
                    Text("导出TXT")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(AijuTheme.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AijuTheme.primary.opacity(0.45), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(!store.isLoggedIn)
                .opacity(store.isLoggedIn ? 1 : 0.45)
            }
            if !store.isLoggedIn {
                GuestBannerView()
            }
            if shots.isEmpty {
                EmptyHintView(text: "还没有分镜。可以点击「从剧本生成分镜」或手动添加。")
            } else {
                ForEach(shots.indices, id: \.self) { index in
                    let shot = shots[index]
                    ShotEditorCard(index: index, shotID: shot.id, canEdit: store.isLoggedIn)
                }
            }
        }
        .alert("分镜检查", isPresented: Binding(get: { checkLines != nil }, set: { if !$0 { checkLines = nil } })) {
            Button("知道了", role: .cancel) { checkLines = nil }
        } message: {
            Text((checkLines ?? []).joined(separator: "\n"))
        }
    }
}

struct ShotEditorCard: View {
    @EnvironmentObject var store: StudioStore
    let index: Int
    let shotID: UUID
    let canEdit: Bool

    private var shot: StoryboardShot? {
        store.currentProject?.shots.first(where: { $0.id == shotID })
    }

    var body: some View {
        if let shot = shot {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("镜头 \(index + 1)")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(AijuTheme.text)
                    Spacer()
                    Stepper(value: Binding(
                        get: { shot.durationSec },
                        set: { var s = shot; s.durationSec = $0; store.updateShot(s) }
                    ), in: 5...120, step: 5) {
                        Text("\(shot.durationSec) 秒")
                            .font(.system(size: 12))
                            .foregroundColor(AijuTheme.textSecondary)
                    }
                    .disabled(!canEdit)
                    if canEdit {
                        Button {
                            store.deleteShot(shot)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 13))
                                .foregroundColor(AijuTheme.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                AijuTextField(title: "场景描述", text: Binding(
                    get: { shot.sceneDescription },
                    set: { var s = shot; s.sceneDescription = $0; store.updateShot(s) }
                ))
                .disabled(!canEdit)
                AijuTextEditor(text: Binding(
                    get: { shot.visualDescription },
                    set: { var s = shot; s.visualDescription = $0; store.updateShot(s) }
                ), placeholder: "镜头画面描述", minHeight: 72)
                .disabled(!canEdit)
            }
            .padding(12)
            .aijuCard(radius: 14)
        }
    }
}

struct VideoTabView: View {
    @EnvironmentObject var store: StudioStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("视频生成")
                .font(.system(size: 16, weight: .bold))
            Text("当前项目：\(store.currentProject?.name ?? "未选择") · \(store.currentProject?.shots.count ?? 0) 条分镜")
                .font(.system(size: 12))
                .foregroundColor(AijuTheme.textSecondary)
            Button {
                store.generateVideo()
            } label: {
                HStack(spacing: 6) {
                    if store.isVideoGenerating {
                        ProgressView().scaleEffect(0.7)
                    }
                    Text(store.isVideoGenerating ? "正在生成视频…" : "生成视频")
                }
            }
            .buttonStyle(AijuPrimaryButtonStyle())
            .disabled(!store.isLoggedIn || store.isVideoGenerating)
            .opacity(store.isLoggedIn && !store.isVideoGenerating ? 1 : 0.45)
            if !store.isLoggedIn {
                GuestBannerView()
            }
            if !store.videoStatus.isEmpty {
                Text(store.videoStatus)
                    .font(.system(size: 12))
                    .foregroundColor(AijuTheme.textSecondary)
            }
            if let url = store.videoURL {
                DemoVideoPlayerView(urlString: url)
                    .frame(height: 210)
                Text("当前为本地占位预览视频，接入真实视频服务后可替换为真实生成结果。")
                    .font(.system(size: 11))
                    .foregroundColor(AijuTheme.textSecondary)
            } else {
                Text("视频预览")
                    .font(.system(size: 15, weight: .bold))
                ZStack {
                    Color.black.opacity(0.88)
                    VStack(spacing: 6) {
                        Image(systemName: "play.circle")
                            .font(.system(size: 38))
                            .foregroundColor(.white)
                        Text("还没有生成视频")
                            .font(.system(size: 13))
                            .foregroundColor(.white.opacity(0.9))
                    }
                }
                .frame(height: 190)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aijuCard(color: .white, radius: 16)
    }
}

struct DemoVideoPlayerView: View {
    let urlString: String
    @State private var player: AVPlayer?
    @State private var aspect: CGFloat = 16.0 / 9.0

    private func loadAspect(_ url: URL) {
        Task {
            let asset = AVURLAsset(url: url)
            if let track = try? await asset.loadTracks(withMediaType: .video).first,
               let size = try? await track.load(.naturalSize),
               let transform = try? await track.load(.preferredTransform) {
                let t = size.applying(transform)
                let w = abs(t.width), h = abs(t.height)
                if w > 0 && h > 0 {
                    await MainActor.run { aspect = max(0.45, min(2.4, w / h)) }
                }
            }
        }
    }

    var body: some View {
        Group {
            if let player = player {
                VideoPlayer(player: player)
                    .aspectRatio(aspect, contentMode: .fit)
            } else {
                ZStack {
                    Color.black
                    Text("视频地址无效")
                        .foregroundColor(.white.opacity(0.8))
                        .font(.system(size: 12))
                }
                .aspectRatio(aspect, contentMode: .fit)
            }
        }
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onAppear {
            if player == nil, let url = URL(string: urlString) {
                player = AVPlayer(url: url)
                loadAspect(url)
            }
        }
        .onChange(of: urlString) { newValue in
            if let url = URL(string: newValue) {
                player = AVPlayer(url: url)
                loadAspect(url)
            }
        }
    }
}
