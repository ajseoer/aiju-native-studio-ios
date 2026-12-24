import SwiftUI
import UIKit
import Combine
import AVKit
import AVFoundation
import UniformTypeIdentifiers
import PhotosUI

struct ConversationCardView: View {
    @EnvironmentObject var store: StudioStore
    @Binding var prompt: String
    @Binding var selectedStyle: String
    @Binding var totalSeconds: Int
    var wide: Bool = false
    @State private var selectedEpisodeNo: Int = 1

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

            if !store.directorEpisodes.isEmpty {
                DirectorEpisodeBarView(episodes: store.directorEpisodes, selectedNo: selectedEpisodeNo) { no in
                    selectedEpisodeNo = no
                    store.openDirectorEpisode(no)
                }
                .padding(.top, 2)
            }

            // 上：输出面板（任务进度 + 导演 Agent + 时间线 + 消息区 + 选择卡）
            VStack(alignment: .leading, spacing: 6) {
                if store.directorTask.visible {
                    DirectorTaskPanelView(task: store.directorTask)
                }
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

                if !store.directorTimeline.isEmpty {
                    DirectorTimelineRowView(steps: store.directorTimeline, activeIndex: store.directorActiveTimeline)
                }

                ScrollViewReader { proxy in
                    ScrollView {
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
                            Color.clear.frame(height: 1).id("aiju-agent-bottom")
                        }
                        .padding(.top, 6)
                        .padding(.bottom, 2)
                    }
                    .frame(minHeight: 240, maxHeight: wide ? 430 : 330)
                    .onAppear { proxy.scrollTo("aiju-agent-bottom", anchor: .bottom) }
                    .onChange(of: store.agentMessages.count) { _ in
                        withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("aiju-agent-bottom", anchor: .bottom) }
                    }
                    .onChange(of: store.directorChoice?.title ?? "") { _ in
                        withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("aiju-agent-bottom", anchor: .bottom) }
                    }
                    .onChange(of: store.isStreaming) { streaming in
                        if !streaming { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("aiju-agent-bottom", anchor: .bottom) } }
                    }
                }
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
                    placeholder: "写清：主角是谁 + 遇到什么困境 + 想要的反转。\n也可以点下方 AI 灵感提示，点一下直接让导演开写。",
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
                            Text("发送")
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
                        } else if store.isStreaming {
                            prompt = idea
                            store.showToast("已填入输入框，等当前生成完成后再发送")
                        } else {
                            prompt = idea
                            store.showToast("已填入，正在发送给导演…")
                            store.submitPrompt(prompt: idea, style: selectedStyle, totalSeconds: totalSeconds)
                            prompt = ""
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
        .onAppear {
            selectedEpisodeNo = store.directorEpisodes.last?.no ?? 1
            if store.isLoggedIn { store.loadIdeaSuggestions(style: selectedStyle) }
        }
        .onChange(of: selectedStyle) { newStyle in
            if store.isLoggedIn { store.loadIdeaSuggestions(style: newStyle) }
        }
        .onChange(of: store.isLoggedIn) { logged in
            if logged { store.loadIdeaSuggestions(style: selectedStyle) }
        }
        .onChange(of: store.directorEpisodes) { eps in
            selectedEpisodeNo = eps.last?.no ?? 1
        }
    }
}

struct DirectorTaskPanelView: View {
    @EnvironmentObject var store: StudioStore
    let task: DirectorTaskState

    private var isSuccess: Bool { task.status == "success" }
    private var isFail: Bool { task.status == "fail" }
    private var bgColor: Color {
        if isSuccess { return Color(hex: "F6FFFA") }
        if isFail { return Color(hex: "FFF7F4") }
        return Color(hex: "FFFAF2")
    }
    private var borderColor: Color {
        if isSuccess { return Color(hex: "2F9E6B").opacity(0.28) }
        if isFail { return Color(hex: "B83B12").opacity(0.32) }
        return Color(hex: "C4662F").opacity(0.28)
    }
    private var iconColor: Color {
        if isSuccess { return Color(hex: "2F9E6B") }
        if isFail { return Color(hex: "D24A2A") }
        return Color(hex: "B47842")
    }
    private var titleColor: Color {
        if isSuccess { return Color(hex: "1E6F49") }
        if isFail { return Color(hex: "9A2E1B") }
        return Color(hex: "8A4A20")
    }
    private var msgColor: Color {
        if isSuccess { return Color(hex: "4F6F60") }
        if isFail { return Color(hex: "8A3A2C") }
        return Color(hex: "6D5948")
    }
    private var barColor: Color {
        if isSuccess { return Color(hex: "2F9E6B") }
        if isFail { return Color(hex: "C84529") }
        return Color(hex: "B47842")
    }

    var body: some View {
        if !task.visible {
            EmptyView()
        } else if task.status == "running" {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(hex: "704F32").opacity(0.14))
                    Capsule().fill(Color(hex: "E65E24"))
                        .frame(width: max(4, geo.size.width * min(max(task.progress, 0.03), 1.0)))
                }
            }
            .frame(height: 6)
            .padding(.bottom, 8)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(isSuccess ? "✓" : (isFail ? "!" : "■"))
                        .font(.system(size: isSuccess || isFail ? 9 : 7, weight: .heavy))
                        .foregroundColor(.white)
                        .frame(width: 15, height: 15)
                        .background(iconColor)
                        .clipShape(isSuccess || isFail ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 4, style: .continuous)))
                    Text(task.title)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(titleColor)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if task.elapsedSec > 0 {
                        Text((isSuccess || isFail) ? "用时 \(task.elapsedSec) 秒" : "已等待 \(task.elapsedSec) 秒")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(Color(hex: "8A6A50"))
                    }
                }
                .padding(.bottom, 7)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(hex: "704F32").opacity(0.12))
                        Capsule().fill(barColor).frame(width: geo.size.width)
                    }
                }
                .frame(height: 6)
                if !task.message.isEmpty {
                    Text(task.message)
                        .font(.system(size: 10.5))
                        .foregroundColor(msgColor)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)
                }
                if isFail && task.canRetry {
                    Button {
                        store.retryDirectorTask()
                    } label: {
                        Text("重试")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Color(hex: "A9471D"))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Color(hex: "FFF4ED"))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: "B83B12").opacity(0.25), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 7)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(bgColor)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(borderColor, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.bottom, 8)
        }
    }
}

struct DirectorTimelineRowView: View {
    @EnvironmentObject var store: StudioStore
    let steps: [DirectorTimelineStep]
    let activeIndex: Int

    private func bg(_ step: DirectorTimelineStep) -> Color {
        if step.done { return Color(hex: "EFF7F0") }
        if step.running { return Color(hex: "FFF3E8") }
        return Color.white.opacity(0.5)
    }
    private func fg(_ step: DirectorTimelineStep) -> Color {
        if step.done { return Color(hex: "2E7D32") }
        if step.running { return Color(hex: "C4662F") }
        return Color(hex: "8F7D6D")
    }
    private func border(_ step: DirectorTimelineStep, _ idx: Int) -> Color {
        if idx == activeIndex { return Color(hex: "C4662F").opacity(0.55) }
        if step.done { return Color(hex: "5D7560").opacity(0.22) }
        if step.running { return Color(hex: "C4662F").opacity(0.30) }
        return Color(hex: "E7D6BB")
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { idx, step in
                    Button {
                        store.revealDirectorTimelineStep(idx)
                    } label: {
                        HStack(spacing: 4) {
                            Text("\(idx + 1) \(step.label)")
                                .font(.system(size: 9.5, weight: (idx == activeIndex || step.running) ? .bold : .medium))
                                .foregroundColor(fg(step))
                                .lineLimit(1)
                            Text(step.done ? "完成" : (step.running ? "进行中" : "待开始"))
                                .font(.system(size: 8))
                                .foregroundColor((step.done || step.running) ? fg(step) : Color(hex: "B09A86"))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(bg(step))
                        .overlay(Capsule().stroke(border(step, idx), lineWidth: idx == activeIndex ? 1.5 : 1))
                        .clipShape(Capsule())
                        .opacity(step.done || step.running ? 1 : 0.72)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 1)
        }
        .padding(.top, 8)
    }
}

struct DirectorEpisodeBarView: View {
    let episodes: [DirectorEpisode]
    let selectedNo: Int
    let onOpen: (Int) -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text("共 \(episodes.count) 集")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(hex: "8A5A34"))
                .lineLimit(1)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(episodes) { ep in
                        let on = ep.no == selectedNo
                        Button {
                            onOpen(ep.no)
                        } label: {
                            Text("第\(ep.no)集")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(on ? .white : Color(hex: "5B4A39"))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(on ? Color(hex: "E85D2A") : Color(hex: "FFFDF9"))
                                .overlay(Capsule().stroke(on ? Color(hex: "E85D2A") : Color(hex: "E6DAC9"), lineWidth: 1))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 1)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "FFFDF8").opacity(0.95))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color(hex: "704F32").opacity(0.18), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

struct DirectorChoicePanelView: View {
    @EnvironmentObject var store: StudioStore
    let choice: DirectorChoiceState
    private let badges = ["①", "②", "③", "④", "⑤"]
    @State private var genreInput: String = ""
    @State private var showRewriteConfirm = false

    private func badgeText(_ idx: Int) -> String {
        idx < badges.count ? badges[idx] : "\(idx + 1)."
    }

    private var keyLabel: String {
        if ["genre", "market", "audience", "lead"].contains(choice.stage) { return choice.stage }
        return choice.stage.uppercased()
    }

    var body: some View {
        if choice.stage == "write_confirm" {
            writeConfirmView
        } else if choice.stage == "episode_next" {
            nextEpisodeView
        } else {
            choiceView
        }
    }

    private var writeConfirmView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(choice.title)
                .font(.system(size: 13.5, weight: .heavy))
                .foregroundColor(Color(hex: "2F231A"))
            Text(choice.question)
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: "6D5948"))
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

    private var nextEpisodeView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(choice.title)
                .font(.system(size: 13.5, weight: .heavy))
                .foregroundColor(Color(hex: "2F231A"))
            Text(choice.question)
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: "6D5948"))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                if choice.episodeNo >= 1 {
                    miniButton("重写第1集") { showRewriteConfirm = true }
                }
                Button {
                    store.continueNextDirectorEpisode()
                } label: {
                    Text("继续写第 \(choice.episodeNo + 1) 集")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(AijuTheme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "FFFDF9"))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: "704F32").opacity(0.16), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .alert("重写第1集", isPresented: $showRewriteConfirm) {
            Button("取消", role: .cancel) {}
            Button("继续重写", role: .destructive) { store.rewriteDirectorEpisode(1) }
        } message: {
            Text("重写第1集会按当前核心设定和分集大纲重新生成，覆盖当前第1集正文。继续？")
        }
    }

    private var choiceView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(keyLabel)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(Color(hex: "B4531B"))
                Text(choice.title)
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(Color(hex: "2F231A"))
            }
            ForEach(choice.options) { opt in
                Button {
                    store.chooseDirectorOption(opt.index)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(badgeText(opt.index))
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Color(hex: "B45309"))
                                .frame(width: 21, height: 21)
                                .background(Color(hex: "FFF1DD"))
                                .clipShape(Circle())
                            Text(opt.title)
                                .font(.system(size: 13, weight: .heavy))
                                .foregroundColor(Color(hex: "2F231A"))
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            if opt.index == choice.recommended {
                                Text("推荐")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(Color(hex: "2E7D32"))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color(hex: "E8F5E9"))
                                    .clipShape(Capsule())
                            }
                        }
                        if choice.stage == "outline" {
                            if !opt.outline.isEmpty {
                                ScrollView {
                                    Text(opt.outline)
                                        .font(.system(size: 11.5))
                                        .foregroundColor(Color(hex: "5B4630"))
                                        .lineSpacing(3)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .frame(maxHeight: 240)
                                .padding(.top, 2)
                            }
                        } else if choice.stage == "genre" {
                            ForEach(Array(opt.fields.enumerated()), id: \.offset) { _, f in
                                if f.count >= 2 && f[0] != "方向名" {
                                    HStack(alignment: .top, spacing: 2) {
                                        Text("\(f[0])：")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(Color(hex: "B4531B"))
                                        Text(f[1])
                                            .font(.system(size: 11))
                                            .foregroundColor(Color(hex: "5B4630"))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    .padding(.top, 1)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(opt.index == choice.recommended ? Color(hex: "FFF7EA") : Color(hex: "FFFDF8"))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(opt.index == choice.recommended ? Color(hex: "D97706") : Color(hex: "E7D6BB"), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            if choice.stage == "genre" {
                TextField("自己写方向，或输入「①+②混搭」后回车", text: $genreInput)
                    .font(.system(size: 12))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(Color(hex: "FFFDF9"))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color(hex: "704F32").opacity(0.22), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .onSubmit {
                        let v = genreInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !v.isEmpty {
                            store.submitDirectorGenreText(v)
                            genreInput = ""
                        }
                    }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        miniButton("← 上一步") {
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        }
                        miniButton("你来定") { store.decideDirectorGenre() }
                        miniButton("①+②混搭") { store.mixDirectorGenre() }
                        miniButton("↻ 换一批") { store.refreshDirectorChoice() }
                    }
                }
            } else {
                HStack(spacing: 6) {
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
                    Spacer()
                    miniButton("↻ 换一批") { store.refreshDirectorChoice() }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "FFFDF9"))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: "704F32").opacity(0.20), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: Color(hex: "3D2716").opacity(0.06), radius: 6, y: 2)
    }

    private func miniButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(hex: "5F4B3B"))
                .lineLimit(1)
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

    private func shareTxt() {
        let name = ((message.fileTitle ?? "剧本") as NSString).lastPathComponent.replacingOccurrences(of: ".md", with: ".txt")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name.isEmpty ? "剧本.txt" : name)
        do {
            try message.content.write(to: url, atomically: true, encoding: .utf8)
            guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
            var top = root
            while let p = top.presentedViewController { top = p }
            let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            if let pop = vc.popoverPresentationController {
                pop.sourceView = top.view
                pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
            }
            top.present(vc, animated: true)
            store.showToast("已生成 .txt，可保存到文件")
        } catch {
            store.showToast("导出失败")
        }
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
                ScrollView {
                    Text(message.content)
                        .font(.system(size: 12))
                        .foregroundColor(Color(hex: "2F231A"))
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 260)
                if message.fileActions {
                    HStack(spacing: 6) {
                        Spacer()
                        Button("复制") {
                            UIPasteboard.general.string = message.content
                            store.showToast("已复制剧本")
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Color(hex: "5A4636"))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.85))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: "704F32").opacity(0.22), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .buttonStyle(.plain)
                        Button("下载 .txt") {
                            shareTxt()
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
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "FFFDF9"))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: "704F32").opacity(0.20), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: Color(hex: "3D2716").opacity(0.05), radius: 4, y: 2)
        .onChange(of: message.fileOpen) { open in
            if open { expanded = true }
        }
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
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("你")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color(hex: "B85A2B"))
                            .clipShape(Capsule())
                        Spacer()
                    }
                    Text(message.content)
                        .font(.system(size: 12.5))
                        .foregroundColor(Color(hex: "7A2308"))
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 7) {
                        Spacer()
                        Button("复制") {
                            UIPasteboard.general.string = message.content
                            store.showToast("已复制")
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Color(hex: "7D3F1C"))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.6))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: "9E4D20").opacity(0.22), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(AijuTheme.primarySoft)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        } else {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("导演")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Color(hex: "7A2308"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(AijuTheme.primarySoft.opacity(0.85))
                        .clipShape(Capsule())
                    Spacer()
                }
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
    @EnvironmentObject var store: StudioStore
    let style: String
    let onPick: (String) -> Void

    private var state: DirectorIdeaPromptsState { store.directorIdeaPrompts }

    var body: some View {
        if !store.isLoggedIn {
            EmptyView()
        } else {
            VStack(spacing: 4) {
                HStack(spacing: 5) {
                    Text("AI 灵感提示 · 点击让导演开写")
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
                    Button("换一批") {
                        store.refreshIdeaSuggestions(style: style)
                    }
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(Color(hex: "5F4B3B"))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color(hex: "FFFDF9"))
                    .overlay(Capsule().stroke(Color(hex: "704F32").opacity(state.loading ? 0.10 : 0.2), lineWidth: 1))
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
                    .disabled(state.loading)
                }

                if state.prompts.isEmpty {
                    HStack {
                        Text(state.notice.isEmpty ? (state.loading ? "AI 正在生成灵感提示…" : "") : state.notice)
                            .font(.system(size: 11))
                            .foregroundColor(Color(hex: "6D5948"))
                            .lineLimit(2)
                        Spacer()
                    }
                    .frame(height: 50)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(state.prompts.enumerated()), id: \.offset) { _, text in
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
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .frame(height: 50)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.clear)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: "C4662F").opacity(0.16), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .onChange(of: style) { newStyle in
                if store.isLoggedIn { store.loadIdeaSuggestions(style: newStyle) }
            }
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

struct HomeFeatureTileView: View {
    let label: String
    let action: () -> Void

    private var badge: String {
        switch label {
        case "AI翻唱工坊": return "唱"
        case "AI直播工坊": return "播"
        case "AI视频工坊": return "影"
        case "项目管理": return "项"
        case "API模型配置": return "模"
        default: return "创"
        }
    }

    private var subtitle: String {
        switch label {
        case "AI翻唱工坊": return "AI 翻唱"
        case "AI直播工坊": return "数字人直播"
        case "AI视频工坊": return "视频生成"
        case "项目管理": return "云端同步"
        case "API模型配置": return "模型配置"
        default: return "创作工具"
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(badge)
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundColor(Color(hex: "D2521C"))
                    .frame(width: 30, height: 30)
                    .background(Color(hex: "FFEAD9"))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.system(size: 10.5, weight: .heavy))
                        .foregroundColor(Color(hex: "2D1F15"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                    Text(subtitle)
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundColor(Color(hex: "9A8370"))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .frame(width: 108, height: 58, alignment: .leading)
            .background(Color(hex: "FFF8F1"))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Color(hex: "F0DFCF"), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct HomeStatTileView: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 13.5, weight: .heavy))
                .foregroundColor(Color(hex: "3A2416"))
                .lineLimit(1)
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundColor(Color(hex: "9A8370"))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color(hex: "FFF9F3"))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: "F0E1D2"), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct HomeEmptyStateView: View {
    let loggedIn: Bool
    let onNewProject: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "FFE1C8"), Color(hex: "FFF1E5")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Text("＋")
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundColor(Color(hex: "D2521C"))
            }
            .frame(width: 62, height: 62)

            Text("开始你的第一部 AI 短剧")
                .font(.system(size: 17, weight: .heavy))
                .foregroundColor(Color(hex: "2A1B12"))
                .padding(.top, 14)
            Text("新建项目后，导演 Agent 会陪你完成核心设定、分集大纲和第 1 集剧本，角色与分镜自动生成。")
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: "7D6A5B"))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.top, 6)
                .padding(.horizontal, 8)

            Button(action: onNewProject) {
                Text("＋ 新建短剧项目")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundColor(.white)
                    .padding(.horizontal, 26)
                    .padding(.vertical, 12)
                    .background(
                        LinearGradient(
                            colors: loggedIn
                                ? [Color(hex: "F26A2A"), Color(hex: "D64A12")]
                                : [Color(hex: "D9C8B8"), Color(hex: "CBB8A6")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!loggedIn)
            .padding(.top, 18)

            if !loggedIn {
                Text("登录后即可创建项目并云端同步")
                    .font(.system(size: 10))
                    .foregroundColor(Color(hex: "9A8370"))
                    .padding(.top, 8)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 30)
        .frame(maxWidth: .infinity)
        .background(Color(hex: "FFFDF9"))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color(hex: "E9DACB"), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color(hex: "3D2716").opacity(0.06), radius: 6, y: 2)
    }
}

struct CreationStudioCardView: View {
    @EnvironmentObject var store: StudioStore
    @State private var rightTab = 0
    @State private var docExpanded = true
    @State private var settingsOpen = false
    @State private var showSplitConfirm = false
    @State private var showClearConfirm = false
    @State private var showRename = false
    @State private var renameText = ""
    @State private var showDocImporter = false
    @State private var showReplaceImportConfirm = false
    @State private var pendingImportText = ""
    @State private var pendingImportName = ""

    private var project: StudioProject? { store.currentProject }
    private var documentText: String { store.documentPlainText(for: project) }
    private var chars: Int { documentText.count }
    private var episodes: [ScriptEpisode] {
        (store.currentProject?.episodes ?? []).sorted(by: { $0.no < $1.no })
    }
    private var currentEpisode: ScriptEpisode? {
        let curId = store.currentProject?.currentEpisodeId ?? ""
        return episodes.first(where: { $0.id == curId }) ?? episodes.first
    }
    private var shotCount: Int { store.currentProject?.shots.count ?? 0 }
    private var sb: EpisodeSettings { store.currentProject?.sbOptions ?? EpisodeSettings() }
    private var densityLabel: String {
        switch sb.density {
        case "compact": return "紧凑"
        case "relaxed": return "舒缓"
        default: return "标准"
        }
    }
    private var settingsSummary: String {
        var parts = [sb.genre, sb.ratio, densityLabel, "\(sb.minSeconds)秒"]
        if sb.keepDialogue { parts.append("保留台词") }
        return parts.joined(separator: " · ")
    }
    private var liveScriptIssues: Int? {
        guard !documentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let p = store.currentProject
        return ScriptCheckEngine.check(
            script: documentText,
            characterNames: (p?.characters ?? []).map { $0.name },
            totalSeconds: p?.total ?? PromptLibrary.defaultTotalSeconds
        ).all.count
    }
    private var liveStoryboardIssues: Int? {
        guard let shots = store.currentProject?.shots, !shots.isEmpty else { return nil }
        return StoryboardCheckEngine.check(shots).count
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            if rightTab == 0 {
                planTab
            } else {
                documentTab
            }
        }
        .padding(12)
        .aijuCard(color: .white, radius: 16, borderColor: Color(hex: "18140E").opacity(0.06))
        .onAppear {
            store.ensureCurrentProjectEpisodes()
        }
        .alert("按集拆分", isPresented: $showSplitConfirm) {
            Button("取消", role: .cancel) {}
            Button("继续拆分") { store.splitEpisodesFromCurrentDocument() }
        } message: {
            Text("检测到多集标题，写入会用拆分后的分集替换当前项目的分集，继续？")
        }
        .alert("清空本集", isPresented: $showClearConfirm) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) { store.clearCurrentEpisode() }
        } message: {
            Text("清空\(currentEpisode?.title ?? "当前集")？其他集、短剧方案和创作对话会保留。")
        }
        .alert("重命名本集", isPresented: $showRename) {
            TextField("剧集名称", text: $renameText)
            Button("取消", role: .cancel) {}
            Button("保存") {
                if let id = currentEpisode?.id {
                    store.renameEpisode(id, title: renameText)
                }
            }
        }
        .alert("替换当前集", isPresented: $showReplaceImportConfirm) {
            Button("取消", role: .cancel) {
                pendingImportText = ""
                pendingImportName = ""
            }
            Button("替换", role: .destructive) {
                let text = pendingImportText
                let name = pendingImportName
                pendingImportText = ""
                pendingImportName = ""
                store.importDocumentIntoCurrent(text: text, fileName: name)
            }
        } message: {
            Text("当前集已有内容，导入会替换当前集，继续？")
        }
        .fileImporter(
            isPresented: $showDocImporter,
            allowedContentTypes: [.plainText],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                    store.showToast("读取文档失败")
                    return
                }
                let hasContent = !documentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if hasContent {
                    pendingImportText = text
                    pendingImportName = url.lastPathComponent
                    showReplaceImportConfirm = true
                } else {
                    store.importDocumentIntoCurrent(text: text, fileName: url.lastPathComponent)
                }
            case .failure:
                store.showToast("读取文档失败")
            }
        }
    }

    private var header: some View {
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
                Text(rightTab == 0 ? "方案与分镜 · 文稿 \(chars) 字" : "剧本文稿")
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
    }

    private var planTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let n = liveScriptIssues {
                AijuCheckProgressBar(
                    kind: "script",
                    issueCount: n,
                    passedMessage: n == 0 ? "剧本检查通过 · 0 条问题" : ""
                )
            }
            if let n = liveStoryboardIssues {
                AijuCheckProgressBar(
                    kind: "storyboard",
                    issueCount: n,
                    passedMessage: n == 0 ? "分镜检查通过 · 0 条问题" : ""
                )
            }
            AijuCharacterCardView()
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
            Button {
                store.openLongVideoFromCurrentProject()
            } label: {
                Text("导出视频")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(AijuTheme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!store.isLoggedIn)
            .opacity(store.isLoggedIn ? 1 : 0.45)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "FFFDFB"))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(AijuTheme.line.opacity(0.65), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var documentTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !store.isLoggedIn {
                GuestBannerView()
            }
            documentHeader
            episodeBar
            documentEditor
            settingsFold
            docActionStrip
            Button {
                store.regenerateStoryboard()
            } label: {
                Text(store.isStreaming ? "正在拆成 45 秒分镜…" : "拆成 45 秒分镜")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(AijuTheme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!store.isLoggedIn || store.isStreaming)
            .opacity(store.isLoggedIn && !store.isStreaming ? 1 : 0.45)
            galleryCard
        }
    }

    private var documentHeader: some View {
        HStack(spacing: 6) {
            Text("小说/剧本文稿")
                .font(.system(size: 16, weight: .heavy))
                .foregroundColor(Color(hex: "2B211B"))
                .lineLimit(1)
            Text("\(chars) 字")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(hex: "7A5A42"))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color(hex: "F3EEE5"))
                .clipShape(Capsule())
            Text("上限3万字")
                .font(.system(size: 11))
                .foregroundColor(Color(hex: "9A8B7C"))
                .lineLimit(1)
            Spacer(minLength: 4)
            Button(docExpanded ? "收起" : "展开编辑") {
                docExpanded.toggle()
                if !docExpanded { store.saveProjects() }
            }
            .font(.system(size: 12, weight: .bold))
            .foregroundColor(docExpanded ? Color(hex: "5F4B3B") : .white)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(docExpanded ? Color.white : AijuTheme.primary)
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color(hex: "E4D4C4"), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .buttonStyle(.plain)
        }
    }

    private var episodeBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("分集")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Color(hex: "8A7563"))
                    .lineLimit(1)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(episodes) { ep in
                            let selected = ep.id == (currentEpisode?.id ?? "")
                            let label = ep.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "第\(ep.no)集" : ep.title
                            Button {
                                store.switchEpisode(ep.id)
                            } label: {
                                Text(label)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(selected ? .white : Color(hex: "6B5B4E"))
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .background(selected ? Color(hex: "F1642B") : Color.white)
                                    .overlay(Capsule().stroke(selected ? Color(hex: "F1642B") : Color(hex: "E4D4C4"), lineWidth: 1))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(!store.isLoggedIn)
                            .opacity(store.isLoggedIn ? 1 : 0.55)
                        }
                    }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        store.addEpisode()
                        docExpanded = true
                    } label: {
                        Text("+ 新建一集")
                            .font(.system(size: 12.5, weight: .heavy))
                            .foregroundColor(.white)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 9)
                            .background(Color(hex: "F1642B"))
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.isLoggedIn)
                    .opacity(store.isLoggedIn ? 1 : 0.45)

                    flatDocButton("按集拆分") {
                        if episodes.contains(where: { !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                            showSplitConfirm = true
                        } else {
                            store.splitEpisodesFromCurrentDocument()
                        }
                    }
                    flatDocButton("重命名本集") {
                        renameText = currentEpisode?.title ?? "第1集"
                        showRename = true
                    }
                    flatDocButton("删除本集", danger: true) {
                        store.deleteCurrentEpisode()
                    }
                }
            }
        }
        .padding(10)
        .background(Color(hex: "FFF7EF"))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color(hex: "ECDDCD"), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private func flatDocButton(_ title: String, danger: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundColor(danger ? Color(hex: "B42318") : Color(hex: "5F4B3B"))
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .background(Color.white)
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(danger ? Color(hex: "FFD5CC") : Color(hex: "E4D4C4"), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!store.isLoggedIn)
        .opacity(store.isLoggedIn ? 1 : 0.45)
    }

    private var documentEditor: some View {
        ZStack(alignment: .topLeading) {
            if documentText.isEmpty {
                Text("粘贴小说/剧本，或上传 TXT / PDF / DOCX…")
                    .font(.system(size: 13))
                    .foregroundColor(Color(hex: "9A8B7C"))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 8)
                    .allowsHitTesting(false)
            }
            TextEditor(text: Binding(
                get: { store.currentDocument },
                set: { store.updateCurrentDocument($0) }
            ))
            .font(.system(size: 13))
            .foregroundColor(Color(hex: "2B211B"))
            .padding(.horizontal, 3)
            .padding(.vertical, 2)
            .frame(minHeight: docExpanded ? 200 : 66, maxHeight: docExpanded ? 260 : 66)
            .scrollContentBackground(.hidden)
            .background(Color.clear)
            .disabled(!store.isLoggedIn || !docExpanded)
            .opacity(store.isLoggedIn ? 1 : 0.72)
            if store.isLoggedIn && !docExpanded {
                Color.clear.contentShape(Rectangle()).onTapGesture { docExpanded = true }
            }
        }
        .background(Color(hex: "FFFDFB"))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: "E4D4C4"), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var settingsFold: some View {
        VStack(spacing: 0) {
            Button {
                settingsOpen.toggle()
            } label: {
                HStack(spacing: 8) {
                    Text("镜头设置")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(Color(hex: "2B211B"))
                    Text(settingsSummary)
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: "7A6A5A"))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: settingsOpen ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Color(hex: "8A7563"))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if settingsOpen {
                settingsPanel
                    .padding(.horizontal, 11)
                    .padding(.bottom, 11)
            }
        }
        .background(Color.white)
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color(hex: "E4D4C4"), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private var settingsPanel: some View {
        VStack(alignment: .leading, spacing: 9) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], alignment: .leading, spacing: 9) {
                settingsPicker("题材", selection: Binding(
                    get: { sb.genre },
                    set: { v in var s = sb; s.genre = v; store.updateEpisodeSettings(s) }
                ), options: [("都市短剧", "都市短剧"), ("古装", "古装"), ("甜宠", "甜宠"), ("悬疑", "悬疑"), ("逆袭", "逆袭"), ("喜剧", "喜剧"), ("自定义", "自定义")])

                settingsPicker("画幅", selection: Binding(
                    get: { sb.ratio },
                    set: { v in var s = sb; s.ratio = v; store.updateEpisodeSettings(s) }
                ), options: [("9:16", "9:16"), ("16:9", "16:9"), ("1:1", "1:1"), ("4:3", "4:3")])

                settingsPicker("镜头密度", selection: Binding(
                    get: { sb.density },
                    set: { v in var s = sb; s.density = v; store.updateEpisodeSettings(s) }
                ), options: [("compact", "紧凑（镜头多）"), ("standard", "标准"), ("relaxed", "舒缓（镜头少）")])

                settingsPicker("单镜头最短", selection: Binding(
                    get: { String(sb.minSeconds) },
                    set: { v in var s = sb; s.minSeconds = Int(v) ?? 2; store.updateEpisodeSettings(s) }
                ), options: [("1", "1 秒"), ("2", "2 秒"), ("3", "3 秒")])
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("保留台词")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(hex: "7A6A5A"))
                Button {
                    var s = sb
                    s.keepDialogue.toggle()
                    store.updateEpisodeSettings(s)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: sb.keepDialogue ? "checkmark.square.fill" : "square")
                            .foregroundColor(sb.keepDialogue ? Color(hex: "D2521C") : Color(hex: "8A7563"))
                        Text("保留角色台词")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(Color(hex: "2B211B"))
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color(hex: "FFFDF9"))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color(hex: "E4D4C4"), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!store.isLoggedIn)
            }
        }
        .padding(.top, 2)
    }

    private func settingsPicker(_ label: String, selection: Binding<String>, options: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(hex: "7A6A5A"))
            Picker(label, selection: selection) {
                ForEach(Array(options.enumerated()), id: \.offset) { _, item in
                    Text(item.1).tag(item.0)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color(hex: "FFFDF9"))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color(hex: "E4D4C4"), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .disabled(!store.isLoggedIn)
        }
    }

    private var docActionStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                flatDocButton("上传文档") { showDocImporter = true }
                flatDocButton("本地文件") { showDocImporter = true }
                flatDocButton("清空本集", danger: true) { showClearConfirm = true }
                flatDocButton("保存本集") {
                    store.saveCurrentEpisode()
                }
            }
            .padding(.vertical, 1)
        }
    }

    private var galleryCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("本集图片")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundColor(Color(hex: "2B211B"))
                    Text("\(currentEpisode?.title ?? "第1集") · 分镜图和人物图会显示在这里")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: "9A8B7C"))
                        .lineLimit(1)
                }
                Spacer()
                Text("0 张")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(hex: "7A5A42"))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color(hex: "F3EEE5"))
                    .clipShape(Capsule())
            }
            Text("本集还没有图片：先点「拆成 45 秒分镜」，再到「方案」生成人物图或分镜图。")
                .font(.system(size: 12.5))
                .foregroundColor(Color(hex: "2B211B"))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: "ECDDCD"), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct AijuCheckProgressBar: View {
    let kind: String
    let issueCount: Int?
    let passedMessage: String
    var autoFixing: Bool = false

    private var label: String { kind == "storyboard" ? "分镜" : "剧本" }
    private var passed: Bool { !passedMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var hasWarn: Bool { !passed && !autoFixing && (issueCount ?? 0) > 0 }
    private var idle: Bool { !passed && !autoFixing && !hasWarn }
    private var passFinal: Bool { passed || (idle && issueCount == 0) }

    private var bg: Color {
        if passFinal { return Color(hex: "F0FDF4") }
        if autoFixing { return Color(hex: "FFF7ED") }
        return Color(hex: "FFFBEB")
    }
    private var borderColor: Color {
        if passFinal { return Color(hex: "16A34A").opacity(0.28) }
        if autoFixing { return Color(hex: "EA580C").opacity(0.28) }
        return Color(hex: "CA8A04").opacity(0.26)
    }
    private var fg: Color {
        if passFinal { return Color(hex: "166534") }
        if autoFixing { return Color(hex: "9A3412") }
        return Color(hex: "92400E")
    }
    private var dotColor: Color {
        if passFinal { return Color(hex: "22C55E") }
        if autoFixing { return Color(hex: "F97316") }
        return Color(hex: "F59E0B")
    }
    private var dotHalo: Color {
        if passFinal { return Color(hex: "22C55E").opacity(0.15) }
        if autoFixing { return Color(hex: "F97316").opacity(0.16) }
        return Color.clear
    }
    private var badgeBg: Color {
        if passFinal { return Color(hex: "DCFCE7") }
        if autoFixing { return Color(hex: "FFEDD5") }
        return Color(hex: "FEF3C7")
    }
    private var fillStart: Color {
        if passFinal { return Color(hex: "16A34A") }
        if autoFixing { return Color(hex: "F97316") }
        return Color(hex: "F59E0B")
    }
    private var fillEnd: Color {
        if passFinal { return Color(hex: "22C55E") }
        if autoFixing { return Color(hex: "FB923C") }
        return Color(hex: "FBBF24")
    }
    private var title: String {
        if passFinal { return "\(label)检查通过 · 0 条问题" }
        if autoFixing { return "\(label)检查修复中…" }
        if hasWarn { return "\(label)检查：\(issueCount ?? 0) 条问题待修复" }
        return "\(label)检查：待检查"
    }
    private var badge: String {
        if passFinal { return "已通过" }
        if autoFixing { return "修复中" }
        if hasWarn { return "待修复" }
        return "待检查"
    }
    private var fraction: CGFloat {
        if passFinal { return 1 }
        if autoFixing { return 0.55 }
        if hasWarn { return 0.35 }
        return 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                ZStack {
                    Circle().fill(dotHalo).frame(width: 14, height: 14)
                    Circle().fill(dotColor).frame(width: 8, height: 8)
                }
                Text(title)
                    .font(.system(size: 12.5, weight: .black))
                    .foregroundColor(fg)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(badge)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(fg)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(badgeBg)
                    .clipShape(Capsule())
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(hex: "78716C").opacity(0.14))
                    if fraction > 0 {
                        Capsule()
                            .fill(LinearGradient(colors: [fillStart, fillEnd], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(0, geo.size.width * fraction))
                    }
                }
            }
            .frame(height: 6)
            .padding(.top, 8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(bg)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(borderColor, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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
            if !store.isLoggedIn {
                GuestBannerView()
            }
            AijuCharacterCardView()
            if store.isLoggedIn {
                Button("+ 添加人物") { store.addCharacter() }
                    .buttonStyle(AijuOutlineButtonStyle())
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
    private var storyboardIssueCount: Int? {
        guard !shots.isEmpty else { return nil }
        return StoryboardCheckEngine.check(shots).count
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
                Button {
                    store.openLongVideoFromCurrentProject()
                } label: {
                    Text("导出视频")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(AijuTheme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .disabled(!store.isLoggedIn || shots.isEmpty)
                .opacity(store.isLoggedIn && !shots.isEmpty ? 1 : 0.45)
            }
            if !store.isLoggedIn {
                GuestBannerView()
            }
            if let n = storyboardIssueCount {
                AijuCheckProgressBar(
                    kind: "storyboard",
                    issueCount: n,
                    passedMessage: n == 0 ? "分镜检查通过 · 0 条问题" : ""
                )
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
                store.openLongVideoFromCurrentProject()
            } label: {
                Text("导出视频（进入剧情视频生成）")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(AijuTheme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!store.isLoggedIn)
            .opacity(store.isLoggedIn ? 1 : 0.45)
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

struct AijuCharacterCardView: View {
    @EnvironmentObject var store: StudioStore
    @State private var pendingUploadID: UUID?
    @State private var pickedItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var pendingRegen: CharacterProfile?

    private var characters: [CharacterProfile] {
        store.currentProject?.characters ?? []
    }
    private var missingPortrait: Bool {
        characters.contains { $0.imageUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
    private var headerButtonText: String {
        if store.characterImageBusy { return "生成中…" }
        if characters.isEmpty { return "识别并生成人物图" }
        if missingPortrait { return "生成人物图" }
        return "重新生成人物图"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("人物")
                    .font(.system(size: 19, weight: .heavy))
                    .foregroundColor(Color(hex: "1D1D22"))
                Spacer(minLength: 4)
                Text("\(characters.count) 人")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(Color(hex: "7C6F60"))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Color(hex: "F7F2EA"))
                    .overlay(Capsule().stroke(Color(hex: "E6DCCD"), lineWidth: 1))
                    .clipShape(Capsule())
                Button {
                    store.generateCharacterImages(regenerateAll: true)
                } label: {
                    Text(headerButtonText)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color(hex: "3F3931"))
                        .padding(.horizontal, 14)
                        .frame(height: 40)
                        .background(Color(hex: "FFFDF9"))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: "E5DCCB"), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!store.isLoggedIn || store.characterImageBusy)
                .opacity(store.isLoggedIn && !store.characterImageBusy ? 1 : 0.55)
            }
            Text("点右上角「生成人物图」会按剧本里的每个人物各出一张；也可以点人物右侧「上传真人图」直接换成你的真人照片，导入长视频后直接使用。")
                .font(.system(size: 13))
                .lineSpacing(5)
                .foregroundColor(Color(hex: "5F554A"))
                .padding(.top, 10)
                .padding(.bottom, 4)
            if store.characterImageBusy && !store.characterImageStatus.isEmpty {
                HStack(spacing: 6) {
                    ProgressView().scaleEffect(0.65)
                    Text(store.characterImageStatus)
                        .font(.system(size: 12))
                        .foregroundColor(Color(hex: "5F554A"))
                        .lineLimit(2)
                }
                .padding(.top, 4)
            }
            if characters.isEmpty {
                Text(store.isLoggedIn ? "还没有识别到人物：可点右上角「识别并生成人物图」，或点下方「+ 添加人物」。" : "游客模式：登录后可识别并生成人物图。")
                    .font(.system(size: 13))
                    .foregroundColor(Color(hex: "5F554A"))
                    .padding(.top, 10)
            } else {
                VStack(spacing: 8) {
                    ForEach(characters) { c in
                        characterRow(c)
                    }
                }
                .padding(.top, 8)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(hex: "E5E7EB"), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .photosPicker(isPresented: $showPhotoPicker, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) { item in
            guard let item = item else { return }
            let targetID = pendingUploadID
            pickedItem = nil
            pendingUploadID = nil
            Task { @MainActor in
                guard let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty else {
                    store.showToast("读取图片失败")
                    return
                }
                guard let target = store.currentProject?.characters.first(where: { $0.id == targetID }) else { return }
                let types = item.supportedContentTypes
                let mime = types.first?.preferredMIMEType ?? "image/jpeg"
                let ext = types.first?.preferredFilenameExtension ?? "jpg"
                let safe = (target.name.isEmpty ? "char" : target.name).replacingOccurrences(of: "/", with: "_")
                store.uploadCharacterImage(target, data: data, fileName: "\(safe)_\(rfMs()).\(ext)", mime: mime)
            }
        }
        .alert("重新生成人物图", isPresented: Binding(
            get: { pendingRegen != nil },
            set: { if !$0 { pendingRegen = nil } }
        )) {
            Button("取消", role: .cancel) { pendingRegen = nil }
            Button("继续重新生成") {
                let target = pendingRegen
                pendingRegen = nil
                if let target = target { store.regenerateCharacterImage(target) }
            }
        } message: {
            Text("「\((pendingRegen?.name ?? "").isEmpty ? "人物" : pendingRegen?.name ?? "")」已固定，重新生成会替换当前图片但继续保持固定，继续？")
        }
    }

    @ViewBuilder
    private func avatarView(_ c: CharacterProfile) -> some View {
        let urlStr = c.imageUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !urlStr.isEmpty, let url = URL(string: rfResolve(urlStr)) {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    Text(String(c.name.prefix(1)))
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(Color(hex: "A1988B"))
                }
            }
        } else {
            Text(String(c.name.prefix(1)))
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(Color(hex: "A1988B"))
        }
    }

    private func characterRow(_ c: CharacterProfile) -> some View {
        HStack(alignment: .top, spacing: 10) {
            avatarView(c)
                .frame(width: 60, height: 60)
                .background(Color(hex: "F3EEE5"))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .lastTextBaseline, spacing: 0) {
                    Text(c.name.isEmpty ? "人物" : c.name)
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundColor(Color(hex: "1D1D22"))
                    if !c.persona.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(" · " + c.persona)
                            .font(.system(size: 13.5))
                            .foregroundColor(Color(hex: "4B4136"))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                if !c.appearance.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(c.appearance)
                        .font(.system(size: 13.5))
                        .lineSpacing(4)
                        .foregroundColor(Color(hex: "4B4136"))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
                HStack(spacing: 7) {
                    actionButton(c.imageUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "上传真人图" : "替换真人图",
                                 enabled: store.isLoggedIn && !store.characterImageBusy) {
                        pendingUploadID = c.id
                        showPhotoPicker = true
                    }
                    actionButton(c.fixed ? "已固定" : "固定",
                                 enabled: store.isLoggedIn && !store.characterImageBusy && !c.imageUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                        store.toggleCharacterFixed(c)
                    }
                    actionButton("重新生成", enabled: store.isLoggedIn && !store.characterImageBusy) {
                        if c.fixed && !c.imageUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            pendingRegen = c
                        } else {
                            store.regenerateCharacterImage(c)
                        }
                    }
                }
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 6)
    }

    private func actionButton(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(Color(hex: "3F3931"))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(Color(hex: "FFFDF9"))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: "E5DCCB"), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.55)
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
