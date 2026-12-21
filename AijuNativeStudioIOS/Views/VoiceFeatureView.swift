import SwiftUI
import AVFoundation
import UniformTypeIdentifiers
import Combine
import UIKit

final class VoiceAudioPlayer: ObservableObject {
    @Published var playingKey: String = ""
    private var player: AVPlayer?
    private var endObserver: NSObjectProtocol?

    func toggle(key: String, urlString: String) {
        if playingKey == key {
            stop()
            return
        }
        stop()
        guard let url = URL(string: urlString), !urlString.isEmpty else { return }
        let p = AVPlayer(url: url)
        player = p
        playingKey = key
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: p.currentItem, queue: .main) { [weak self] _ in
            self?.stop()
        }
        p.play()
    }

    func stop() {
        player?.pause()
        player = nil
        playingKey = ""
        if let o = endObserver {
            NotificationCenter.default.removeObserver(o)
            endObserver = nil
        }
    }
}

struct VoiceFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void

    private let api = AijuVoiceApi.shared
    private let defaults = UserDefaults.standard
    private let songsKey = "aiju_cover_songs_local"
    private let stateKey = "aiju_cover_state_local"
    private let historyKey = "aiju_cover_history_local"
    private let jobKey = "aiju_cover_job_local"
    private let maxRecordSeconds = 30

    @StateObject private var player = VoiceAudioPlayer()

    @State private var ref: VoiceRef?
    @State private var songs: [VoiceSong] = []
    @State private var selectedId = ""
    @State private var mode = "sing"
    @State private var query = ""
    @State private var showLink = false
    @State private var linkUrl = ""
    @State private var linkTitle = ""
    @State private var linkArtist = ""
    @State private var importingLink = false
    @State private var uploadBusy = false
    @State private var generating = false
    @State private var stopping = false
    @State private var progress = 0
    @State private var statusMsg = ""
    @State private var providerStatus = ""
    @State private var jobId = ""
    @State private var jobStartedAt: Double = Date().timeIntervalSince1970
    @State private var nowSec: Double = Date().timeIntervalSince1970
    @State private var result: VoiceResult?
    @State private var recording = false
    @State private var recSeconds = 0
    @State private var recStart = Date()
    @State private var recorder: AVAudioRecorder?
    @State private var recURL: URL?
    @State private var showRefPicker = false
    @State private var showSongPicker = false
    @State private var yycQuery = ""
    @State private var yycLoading = false
    @State private var yycSearched = false
    @State private var yycList: [YycSong] = []
    @State private var yycImportId = ""
    @State private var pollTask: Task<Void, Never>?
    @State private var initialized = false

    private var selectedSong: VoiceSong? {
        songs.first(where: { $0.id == selectedId })
    }

    private var filteredSongs: [VoiceSong] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return songs }
        return songs.filter { ($0.title + " " + $0.artist).lowercased().contains(q) }
    }

    private var step: Int {
        if let r = result, !r.url.isEmpty { return 3 }
        if generating || selectedSong != nil { return 2 }
        if ref != nil { return 1 }
        return 0
    }

    private var headerStatus: String {
        if let r = result, !r.url.isEmpty { return "已合成" }
        if generating { return "合成中…" }
        if ref == nil { return "待录制音色" }
        if selectedSong == nil { return "待选择歌曲" }
        return "准备合成"
    }

    private var providerLabel: String {
        switch providerStatus.uppercased() {
        case "SUBMIT": return "第三方：提交中"
        case "QUEUE": return "第三方：排队中"
        case "PROCESS": return "第三方：处理中"
        case "SUCCESS": return "第三方：已完成"
        case "FAIL": return "第三方：失败"
        default: return "第三方：等待提交"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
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

                refCard
                songLibraryCard
                synthCard

                if let res = result, !res.url.isEmpty {
                    resultCard(res)
                }
            }
            .padding(12)
        }
        .background(AijuTheme.bg)
        .fileImporter(isPresented: $showRefPicker, allowedContentTypes: [.audio]) { result in
            switch result {
            case .success(let url):
                Task { @MainActor in await handleRefFile(url) }
            case .failure(let err):
                store.showToast("选择音色文件失败：\(err.localizedDescription)")
            }
        }
        .fileImporter(isPresented: $showSongPicker, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls):
                Task { @MainActor in
                    for url in urls { await handleSongFile(url) }
                }
            case .failure(let err):
                store.showToast("选择音频文件失败：\(err.localizedDescription)")
            }
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            if generating { nowSec = Date().timeIntervalSince1970 }
        }
        .onReceive(Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()) { _ in
            guard recording else { return }
            recSeconds = max(0, Int(Date().timeIntervalSince(recStart)))
            statusMsg = "录音中 \(recSeconds) 秒（建议 10-30 秒）"
            if recSeconds >= maxRecordSeconds { finishRecording() }
        }
        .task(id: store.isLoggedIn) {
            await loadAll()
        }
        .onDisappear {
            pollTask?.cancel()
            pollTask = nil
            recorder?.stop()
            recorder = nil
            recording = false
            player.stop()
        }
    }

    // MARK: - Cards

    private var refCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("① 录制音色样本")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(AijuTheme.text)
                Spacer()
                Text(ref != nil ? "音色已就绪" : "未录制")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(ref != nil ? AijuTheme.green : AijuTheme.textSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(ref != nil ? AijuTheme.greenSoft : AijuTheme.surfaceVariant.opacity(0.6))
                    .clipShape(Capsule())
            }
            Text("想翻唱歌曲，建议录 10–30 秒你唱歌的声音（带感情、安静环境、无伴奏）；AI 会学习你的音色和唱法，比说话样本更自然、不容易平淡。")
                .font(.system(size: 11))
                .foregroundColor(AijuTheme.textSecondary)
            HStack(spacing: 8) {
                Button(recording ? "■ 停止录音（\(recSeconds)s）" : "● 录制音色") {
                    if requireLogin("登录后才能录制音色样本") {
                        toggleRecording()
                    }
                }
                .buttonStyle(AijuOutlineButtonStyle())
                .disabled(uploadBusy)

                Button(uploadBusy ? "上传中…" : "上传音色样本") {
                    if requireLogin("登录后才能上传音色样本") {
                        showRefPicker = true
                    }
                }
                .buttonStyle(AijuOutlineButtonStyle())
                .disabled(uploadBusy || recording)
            }

            if let r = ref {
                HStack(alignment: .top, spacing: 8) {
                    VoiceMiniButton(title: player.playingKey == "ref" ? "■ 停止试听" : "▶ 试听音色") {
                        togglePlay(key: "ref", url: r.url)
                    }
                    Text("音色样本已准备好；录音越干净、越接近你平时唱歌的声音，翻唱效果越好。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("当前音色：\(r.name)")
                    .font(.system(size: 10))
                    .foregroundColor(AijuTheme.muted)
                    .lineLimit(1)
            } else {
                Text("还没有音色样本。录一段 10-30 秒自己的声音，AI 用它学习你的音色。")
                    .font(.system(size: 11))
                    .foregroundColor(AijuTheme.textSecondary)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aijuCard(radius: 16)
    }

    private var songLibraryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("② 从曲库选择原唱歌曲")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(AijuTheme.text)
            Text("点一首原唱，AI 会用你的音色合成演唱；曲库没有合适的，上传原唱或把文件拖进来。")
                .font(.system(size: 11))
                .foregroundColor(AijuTheme.textSecondary)

            AijuTextField(title: "搜索我的曲库", text: $query)

            HStack(spacing: 8) {
                Button("🔗 从链接添加") { showLink.toggle() }
                    .buttonStyle(AijuOutlineButtonStyle())
                    .disabled(uploadBusy)
                Button(uploadBusy ? "上传中…" : "上传原唱") {
                    if requireLogin("登录后才能上传原唱歌曲") {
                        showSongPicker = true
                    }
                }
                .buttonStyle(AijuOutlineButtonStyle())
                .disabled(uploadBusy || recording)
            }

            if showLink {
                VStack(alignment: .leading, spacing: 6) {
                    AijuTextField(title: "歌曲直链（MP3 / M4A / WAV / AAC）", text: $linkUrl)
                    HStack(spacing: 7) {
                        AijuTextField(title: "歌曲名（可留空）", text: $linkTitle)
                        AijuTextField(title: "歌手（可留空）", text: $linkArtist)
                    }
                    Button(importingLink ? "导入中…" : "导入到曲库") {
                        Task { @MainActor in await importFromLink() }
                    }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(importingLink || uploadBusy || linkUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .opacity(!importingLink && !uploadBusy && !linkUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 1 : 0.55)
                }
            }

            thirdPartyLinks

            VStack(alignment: .leading, spacing: 6) {
                Text("在线搜歌并导入：")
                    .font(.system(size: 11))
                    .foregroundColor(AijuTheme.textSecondary)
                HStack(spacing: 7) {
                    AijuTextField(title: "搜音乐查曲库（歌名/歌手）", text: $yycQuery)
                    Button(yycLoading ? "搜索中…" : "音乐查搜歌") {
                        Task { @MainActor in await runYycSearch() }
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AijuTheme.text)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 10)
                    .background(AijuTheme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(AijuTheme.line.opacity(0.8), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .buttonStyle(.plain)
                    .disabled(yycLoading || yycQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            if yycLoading || yycSearched {
                yycResultsView
            }

            if songs.isEmpty {
                VStack(spacing: 5) {
                    Text("♪").font(.system(size: 26)).foregroundColor(AijuTheme.textSecondary)
                    Text("曲库还没有歌").font(.system(size: 13, weight: .bold)).foregroundColor(AijuTheme.text)
                    Text("上传一首原唱（MP3 / WAV / M4A），或从链接添加、用音乐查搜歌导入。上传后点歌曲卡片即可选用。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                        .multilineTextAlignment(.center)
                    Button("上传原唱") {
                        if requireLogin("登录后才能上传原唱歌曲") {
                            showSongPicker = true
                        }
                    }
                    .buttonStyle(AijuOutlineButtonStyle())
                    .disabled(uploadBusy)
                    .frame(maxWidth: 180)
                }
                .padding(16)
                .frame(maxWidth: .infinity)
                .background(AijuTheme.surfaceVariant.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else if filteredSongs.isEmpty {
                VStack(spacing: 5) {
                    Text("🔎").font(.system(size: 22))
                    Text("没有找到匹配的歌曲").font(.system(size: 13, weight: .bold)).foregroundColor(AijuTheme.text)
                    Text("换个关键词，或上传 / 从链接添加这首歌。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                    Button("清除搜索") { query = "" }
                        .buttonStyle(AijuOutlineButtonStyle())
                        .frame(maxWidth: 140)
                }
                .padding(16)
                .frame(maxWidth: .infinity)
                .background(AijuTheme.surfaceVariant.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                VStack(spacing: 6) {
                    ForEach(filteredSongs) { s in
                        songRow(s)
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
    }

    private var thirdPartyLinks: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("去第三方找歌：")
                    .font(.system(size: 11))
                    .foregroundColor(AijuTheme.textSecondary)
                Button("网易云音乐") { openThirdParty("netease") }
                Button("QQ音乐") { openThirdParty("qq") }
                Button("酷狗") { openThirdParty("kugou") }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(Color(hex: "4F46E5"))
            Text("输入歌名后点酷狗，会直接打开酷狗搜索结果；合成仍需上传授权音频。")
                .font(.system(size: 10))
                .foregroundColor(AijuTheme.textSecondary)
        }
    }

    private var yycResultsView: some View {
        VStack(alignment: .leading, spacing: 4) {
            if yycLoading {
                Text("正在搜索音乐查…")
                    .font(.system(size: 11))
                    .foregroundColor(AijuTheme.textSecondary)
            } else if yycList.isEmpty {
                Text("没有搜到，换个关键词试试。")
                    .font(.system(size: 11))
                    .foregroundColor(AijuTheme.textSecondary)
            } else {
                ForEach(yycList) { item in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(AijuTheme.text)
                            .lineLimit(1)
                        Text((item.artist.isEmpty ? "未知歌手" : item.artist) + (item.duration.isEmpty ? "" : " · \(item.duration)"))
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.textSecondary)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            VoiceMiniButton(title: "打开") {
                                openExternal("https://www.yyc.cx/m/\(item.id).html")
                            }
                            VoiceMiniButton(title: "下载") {
                                openExternal("https://www.yyc.cx/plug/down.php?ac=music&lk=mp3&id=\(item.id)")
                            }
                            VoiceMiniButton(title: yycImportId == item.id ? "入库中…" : "入库", primary: true) {
                                Task { @MainActor in await importYyc(item) }
                            }
                            .disabled(!yycImportId.isEmpty || uploadBusy)
                        }
                    }
                    .padding(.vertical, 5)
                    Divider().background(AijuTheme.line.opacity(0.5))
                }
            }
        }
    }

    private func songRow(_ s: VoiceSong) -> some View {
        let on = selectedId == s.id
        return HStack(spacing: 7) {
            Text("♪").font(.system(size: 14)).foregroundColor(AijuTheme.textSecondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(s.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(AijuTheme.text)
                    .lineLimit(2)
                Text(s.artist.isEmpty ? "我的曲库" : s.artist)
                    .font(.system(size: 11))
                    .foregroundColor(AijuTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            VoiceMiniButton(title: player.playingKey == "song_\(s.id)" ? "■" : "▶") {
                togglePlay(key: "song_\(s.id)", url: s.url)
            }
            VoiceMiniButton(title: on ? "已选" : "选这首", primary: on) {
                selectSong(s)
            }
            VoiceMiniButton(title: "删除", danger: true) {
                removeSong(s)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(on ? AijuTheme.primarySoft.opacity(0.45) : AijuTheme.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(on ? AijuTheme.primary.opacity(0.45) : AijuTheme.line.opacity(0.55), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { selectSong(s) }
    }

    private var synthCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("③ 合成翻唱")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(AijuTheme.text)
                Spacer()
                Text(store.isLoggedIn ? "云端同步已开启" : "登录后自动同步云端")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(store.isLoggedIn ? AijuTheme.green : AijuTheme.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(store.isLoggedIn ? AijuTheme.greenSoft : AijuTheme.surfaceVariant.opacity(0.6))
                    .clipShape(Capsule())
            }

            VStack(alignment: .leading, spacing: 7) {
                if let s = selectedSong {
                    Text(s.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(AijuTheme.text)
                        .lineLimit(2)
                    Text(s.artist.isEmpty ? "我的曲库" : s.artist)
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                    HStack(spacing: 8) {
                        VoiceMiniButton(title: player.playingKey == "sel" ? "■ 停止试听" : "试听") {
                            togglePlay(key: "sel", url: s.url)
                        }
                        VoiceMiniButton(title: "换一首") {
                            player.stop()
                            selectedId = ""
                            saveState()
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        Text("还没有选歌。")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.primary)
                        Text("先从上面曲库点一首原唱。")
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.textSecondary)
                    }
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AijuTheme.surfaceVariant.opacity(0.28))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(AijuTheme.line.opacity(0.4), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack(spacing: 8) {
                Text("类型")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AijuTheme.textSecondary)
                PickerBoxView(
                    selectedValue: mode,
                    options: [
                        PickerOption(value: "speech", label: "说话 / 对白"),
                        PickerOption(value: "acapella", label: "唱歌 / 音乐（清唱）"),
                        PickerOption(value: "sing", label: "唱歌 / 音乐（保留音高）")
                    ],
                    onSelect: { value in
                        mode = value
                        saveState()
                    }
                )
                .disabled(generating)
            }

            HStack(spacing: 6) {
                Text("执行方式")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AijuTheme.textSecondary)
                Text("云端 GPU · TecMZ")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(AijuTheme.green)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(AijuTheme.greenSoft)
                    .clipShape(Capsule())
                Text(providerLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(providerColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(AijuTheme.surfaceVariant.opacity(0.6))
                    .clipShape(Capsule())
            }

            if generating {
                Button("正在合成…") {}
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(true)
                    .opacity(0.75)
                Button(stopping ? "停止中…" : "停止合成") {
                    Task { @MainActor in await cancelGenerate() }
                }
                .buttonStyle(AijuOutlineButtonStyle())
                .disabled(stopping)
            } else {
                Button("生成 AI 翻唱") {
                    Task { @MainActor in await startGenerate() }
                }
                .buttonStyle(AijuPrimaryButtonStyle())
                .disabled(!canGenerate)
                .opacity(canGenerate ? 1 : 0.5)
            }

            if generating || (progress > 0 && progress < 100) {
                ProgressView(value: Double(max(0, min(100, progress))), total: 100)
                    .tint(AijuTheme.primary)
                Text(statusMsg + (generating ? " · 已等待 \(max(0, Int(nowSec - jobStartedAt))) 秒" : ""))
                    .font(.system(size: 11))
                    .foregroundColor(AijuTheme.textSecondary)
            } else if !statusMsg.isEmpty {
                Text(statusMsg)
                    .font(.system(size: 11))
                    .foregroundColor(AijuTheme.textSecondary)
            }

            Text("积分消耗：8 积分/次（云端 GPU 成本价，失败自动退）。")
                .font(.system(size: 11))
                .foregroundColor(AijuTheme.textSecondary)

            if !store.isLoggedIn {
                Button("登录后生成翻唱") { onShowLogin() }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AijuTheme.primary)
                    .buttonStyle(.plain)
            } else if ref == nil || selectedSong == nil {
                Text("请先完成音色样本并选择一首原唱歌曲。")
                    .font(.system(size: 11))
                    .foregroundColor(AijuTheme.textSecondary)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aijuCard(radius: 16)
    }

    private var canGenerate: Bool {
        ref != nil && selectedSong != nil && !generating && !uploadBusy
    }

    private var providerColor: Color {
        if providerStatus.uppercased() == "FAIL" { return Color(hex: "B42318") }
        if providerStatus.uppercased() == "SUCCESS" { return AijuTheme.green }
        return AijuTheme.textSecondary
    }

    private func resultCard(_ res: VoiceResult) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI 翻唱完成")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(AijuTheme.text)
                    Text("\(res.title.isEmpty ? "我的翻唱" : res.title) · 用你的音色合成演唱")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Text("已完成")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(AijuTheme.green)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(AijuTheme.greenSoft)
                    .clipShape(Capsule())
            }

            if res.video {
                DemoVideoPlayerView(urlString: api.resolveUrl(res.url))
                    .frame(height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Button {
                    togglePlay(key: "result", url: res.url)
                } label: {
                    Text(player.playingKey == "result" ? "■ 停止播放" : "▶ 播放翻唱")
                }
                .buttonStyle(AijuPrimaryButtonStyle())
            }

            HStack(spacing: 8) {
                Button("下载成品") {
                    openExternal(api.resolveUrl(res.url))
                }
                .buttonStyle(AijuOutlineButtonStyle())

                Button("再翻一首") {
                    player.stop()
                    result = nil
                    statusMsg = ""
                    progress = 0
                    providerStatus = ""
                    saveState()
                }
                .buttonStyle(AijuOutlineButtonStyle())
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aijuCard(radius: 16)
    }

    // MARK: - Persistence / cloud

    private func loadAll() async {
        let d = UserDefaults.standard
        if let data = d.data(forKey: songsKey), let arr = try? JSONDecoder().decode([VoiceSong].self, from: data) {
            songs = arr
        }
        var state: VoiceState?
        if let data = d.data(forKey: stateKey), let decoded = try? JSONDecoder().decode(VoiceState.self, from: data) {
            state = decoded
        }

        if store.isLoggedIn && api.hasToken {
            let cloudSongs = await api.cloudSongs()
            if !cloudSongs.isEmpty {
                var byId: [String: VoiceSong] = [:]
                songs.forEach { byId[$0.id] = $0 }
                cloudSongs.forEach { byId[$0.id] = $0 }
                songs = byId.values.sorted { $0.created > $1.created }
                saveSongsLocal()
            } else if !songs.isEmpty {
                await api.saveCloudSongs(Array(songs.prefix(100)))
            }
            if let cloudState = await api.cloudState() {
                if let local = state {
                    if cloudState.updated > local.updated { state = cloudState }
                } else {
                    state = cloudState
                }
            }
        }

        if let st = state {
            applyState(st)
        }
        if !selectedId.isEmpty && !songs.contains(where: { $0.id == selectedId }) {
            selectedId = ""
        }
        if !jobId.isEmpty && !generating && result == nil {
            startPoll(jobId)
        }
        initialized = true
    }

    private func applyState(_ st: VoiceState) {
        if let r = st.ref, !r.name.isEmpty, !r.url.isEmpty {
            ref = r
        }
        if ["speech", "sing", "acapella"].contains(st.mode) {
            mode = st.mode
        }
        if !st.selectedId.isEmpty {
            selectedId = st.selectedId
        }
        if let res = st.result, !res.url.isEmpty {
            result = res
        }
        if !st.jobId.isEmpty && result == nil && !generating {
            jobId = st.jobId
        }
    }

    private func saveState() {
        let st = VoiceState(
            ref: ref,
            selectedId: selectedId,
            mode: mode,
            jobId: generating ? jobId : "",
            result: result,
            updated: Int64(Date().timeIntervalSince1970 * 1000)
        )
        if let data = try? JSONEncoder().encode(st) {
            defaults.set(data, forKey: stateKey)
        }
        if store.isLoggedIn && api.hasToken {
            Task { await api.saveCloudState(st) }
        }
    }

    private func saveCoverHistory(_ res: VoiceResult, mode: String) {
        guard !res.url.isEmpty else { return }
        var list: [VoiceCoverHistoryItem] = []
        if let data = defaults.data(forKey: historyKey),
           let decoded = try? JSONDecoder().decode([VoiceCoverHistoryItem].self, from: data) {
            list = decoded
        }
        list.removeAll(where: { $0.url == res.url })
        let item = VoiceCoverHistoryItem(
            id: "cover_\(Int(Date().timeIntervalSince1970 * 1000))_\(Int.random(in: 100...999))",
            url: res.url,
            video: res.video,
            title: res.title.isEmpty ? "AI翻唱" : res.title,
            mode: ["speech", "acapella", "sing"].contains(mode) ? mode : "sing",
            updated: Int64(Date().timeIntervalSince1970 * 1000)
        )
        list.insert(item, at: 0)
        if let data = try? JSONEncoder().encode(Array(list.prefix(60))) {
            defaults.set(data, forKey: historyKey)
        }
    }

    private func saveSongsLocal() {
        if let data = try? JSONEncoder().encode(Array(songs.prefix(100))) {
            defaults.set(data, forKey: songsKey)
        }
    }

    private func persistSongs() {
        saveSongsLocal()
        if store.isLoggedIn && api.hasToken {
            let copy = Array(songs.prefix(100))
            Task { await api.saveCloudSongs(copy) }
        }
    }

    // MARK: - Actions

    private func toast(_ msg: String) { store.showToast(msg) }

    private func requireLogin(_ message: String = "请先登录爱剧AI账号") -> Bool {
        if store.isLoggedIn && api.hasToken { return true }
        toast(message)
        onShowLogin()
        return false
    }

    private func handleAuthError(_ error: Error) -> Bool {
        if let e = error as? VoiceApiError, e.status == 401 || e.status == 403 {
            store.logout()
            toast("登录已过期，请重新登录爱剧AI账号")
            onShowLogin()
            return true
        }
        return false
    }

    private func togglePlay(key: String, url: String) {
        player.toggle(key: key, urlString: api.resolveUrl(url))
    }

    private func openExternal(_ urlString: String) {
        guard let u = URL(string: urlString) else { return }
        UIApplication.shared.open(u)
    }

    private func openThirdParty(_ kind: String) {
        let kw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let encoded = kw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let url: String
        if kind == "netease" {
            url = kw.isEmpty ? "https://music.163.com/#/search/" : "https://music.163.com/#/search/m/?s=\(encoded)&type=1"
        } else if kind == "qq" {
            url = kw.isEmpty ? "https://y.qq.com/n/ryqq/search" : "https://y.qq.com/n/ryqq/search?w=\(encoded)"
        } else {
            url = kw.isEmpty ? "https://www.kugou.com/yy/html/search.html" : "https://www.kugou.com/yy/html/search.html#searchType=song&searchKeyWord=\(encoded)"
        }
        openExternal(url)
    }

    private func selectSong(_ s: VoiceSong) {
        selectedId = s.id
        player.stop()
        saveState()
    }

    private func removeSong(_ s: VoiceSong) {
        if player.playingKey == "song_\(s.id)" { player.stop() }
        songs.removeAll { $0.id == s.id }
        if selectedId == s.id {
            selectedId = ""
        }
        persistSongs()
        saveState()
        toast("已从曲库移除")
    }

    private func needsAudioPrepare(_ url: String) -> Bool {
        let resolved = api.resolveUrl(url)
        guard let comps = URLComponents(string: resolved), comps.path.hasPrefix("/mj/files/") else { return false }
        let ext = (comps.path as NSString).pathExtension.lowercased()
        return ["m4a", "aac", "webm", "ogg", "opus", "flac"].contains(ext)
    }

    private func fileNameFromUrl(_ url: String) -> String {
        let path = URLComponents(string: url)?.path ?? url
        let seg = (path as NSString).lastPathComponent
        return seg.removingPercentEncoding ?? seg
    }

    private func cleanFileName(_ s: String) -> String {
        let bad = CharacterSet(charactersIn: "\\/:*?\"<>|\r\n")
        let cleaned = s.components(separatedBy: bad).joined(separator: " ")
        return String(cleaned.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").prefix(80))
    }

    private func deriveTitleArtist(_ fileName: String) -> (String, String) {
        var title = (fileName as NSString).deletingPathExtension.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty { title = "未命名原唱" }
        var artist = "我的曲库"
        let parts = title.components(separatedBy: CharacterSet(charactersIn: "-–—")).map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count >= 2, let first = parts.first, !first.isEmpty {
            let rest = parts.dropFirst().joined(separator: " - ").trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty {
                artist = first
                title = rest
            }
        }
        return (title, artist)
    }

    private func resolvePlayable(_ url: String, name: String?) async -> (String, String) {
        let original = api.resolveUrl(url)
        let fallbackName = name?.isEmpty == false ? name! : fileNameFromUrl(original)
        guard needsAudioPrepare(original) else { return (original, fallbackName) }
        let n = fileNameFromUrl(original)
        do {
            let prepared = try await api.audioPrepare(name: n)
            if !prepared.isEmpty {
                let full = api.resolveUrl(prepared)
                return (full, fileNameFromUrl(full))
            }
        } catch {}
        return (original, fallbackName)
    }

    private func makeSong(title: String, artist: String, name: String, url: String) -> VoiceSong {
        VoiceSong(id: "song_" + String(Int(Date().timeIntervalSince1970 * 1000), radix: 36) + String(UUID().uuidString.prefix(3)).lowercased(),
                  title: title.isEmpty ? "未命名原唱" : title,
                  artist: artist.isEmpty ? "我的曲库" : artist,
                  name: name, url: url, seconds: 0, created: Int64(Date().timeIntervalSince1970 * 1000))
    }

    private func addSongAndSelect(_ song: VoiceSong, message: String) {
        songs.removeAll { $0.id == song.id }
        songs.insert(song, at: 0)
        persistSongs()
        selectedId = song.id
        saveState()
        toast(message)
    }

    private func handleRefFile(_ url: URL) async {
        guard requireLogin("登录后才能上传音色样本") else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let ext = url.pathExtension.isEmpty ? "m4a" : url.pathExtension.lowercased()
            let name = "voice_sample_\(Int(Date().timeIntervalSince1970)).\(ext)"
            await uploadRef(data: data, name: name, mime: "audio/*")
        } catch {
            toast("读取音色样本失败：\(error.localizedDescription)")
        }
    }

    private func handleSongFile(_ url: URL) async {
        guard requireLogin("登录后才能上传原唱歌曲") else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let name = url.lastPathComponent.isEmpty ? "原唱_\(Int(Date().timeIntervalSince1970)).mp3" : url.lastPathComponent
            await uploadSong(data: data, fileName: name)
        } catch {
            statusMsg = ""
            toast("读取音频文件失败：\(error.localizedDescription)")
        }
    }

    private func uploadRef(data: Data, name: String, mime: String) async {
        guard requireLogin("登录后才能上传音色样本") else { return }
        if uploadBusy { toast("正在上传，请稍候"); return }
        uploadBusy = true
        statusMsg = "上传音色样本…"
        defer { uploadBusy = false; statusMsg = "" }
        do {
            let up = try await api.uploadMedia(data: data, name: name, mime: mime, onProgress: { p in
                Task { @MainActor in statusMsg = "上传音色 \(p)%" }
            })
            var refName = up.name
            var refUrl = up.url
            if let prep = try? await api.refPrepare(name: refName) {
                refName = prep.name
                refUrl = prep.url
            }
            ref = VoiceRef(name: refName, url: refUrl)
            saveState()
            toast("音色样本已准备好")
        } catch {
            if !handleAuthError(error) {
                toast("音色上传失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
        }
    }

    private func uploadSong(data: Data, fileName: String) async {
        guard requireLogin("登录后才能上传原唱歌曲") else { return }
        if uploadBusy { toast("正在上传，请稍候"); return }
        uploadBusy = true
        statusMsg = "上传原唱…"
        do {
            let up = try await api.uploadMedia(data: data, name: fileName, mime: "audio/*", onProgress: { p in
                Task { @MainActor in statusMsg = "上传原唱 \(p)%" }
            })
            statusMsg = "正在转换通用 MP3 播放格式…"
            let (title, artist) = deriveTitleArtist(fileName)
            let (playUrl, playName) = await resolvePlayable(up.url, name: up.name)
            let song = makeSong(title: title, artist: artist, name: playName, url: playUrl)
            addSongAndSelect(song, message: "已加入曲库：\(song.title)")
        } catch {
            if !handleAuthError(error) {
                toast("上传失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
        }
        uploadBusy = false
        statusMsg = ""
    }

    private func importFromLink() async {
        let url = linkUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty else { toast("请粘贴歌曲直链"); return }
        guard requireLogin("登录后才能从链接导入歌曲") else { return }
        if uploadBusy || importingLink { return }
        importingLink = true
        statusMsg = "正在从链接导入歌曲…"
        defer { importingLink = false; statusMsg = "" }
        do {
            let r = try await api.importCover(url: url, title: linkTitle.trimmingCharacters(in: .whitespacesAndNewlines), artist: linkArtist.trimmingCharacters(in: .whitespacesAndNewlines))
            statusMsg = "正在转换通用 MP3 播放格式…"
            let (playUrl, playName) = await resolvePlayable(r.url, name: r.name.isEmpty ? nil : r.name)
            let song = makeSong(title: r.title, artist: r.artist, name: playName, url: playUrl)
            addSongAndSelect(song, message: "已导入曲库：\(song.title)")
            showLink = false
            linkUrl = ""
            linkTitle = ""
            linkArtist = ""
        } catch {
            if !handleAuthError(error) {
                toast("导入失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
        }
    }

    private func runYycSearch() async {
        let wd = yycQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wd.isEmpty else { toast("请输入歌名或歌手"); return }
        if yycLoading { return }
        yycLoading = true
        yycSearched = false
        defer { yycLoading = false }
        do {
            let found = try await api.yycSearch(wd)
            yycList = Array(found.prefix(20))
            yycSearched = true
        } catch {
            yycList = []
            yycSearched = true
            toast("搜索失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
        }
    }

    private func importYyc(_ item: YycSong) async {
        guard requireLogin("登录后才能从音乐查入库歌曲") else { return }
        if !yycImportId.isEmpty || uploadBusy { return }
        yycImportId = item.id
        statusMsg = "正在从音乐查导入到曲库…"
        do {
            let data = try await api.yycDownload(item.id)
            let base = cleanFileName((item.artist.isEmpty ? "" : item.artist + " - ") + item.title)
            let name = (base.isEmpty ? "音乐查歌曲" : base) + ".m4a"
            let up = try await api.uploadMedia(data: data, name: name, mime: "audio/mp4", onProgress: { p in
                Task { @MainActor in statusMsg = "上传原唱 \(p)%" }
            })
            statusMsg = "正在转换通用 MP3 播放格式…"
            let (playUrl, playName) = await resolvePlayable(up.url, name: up.name)
            let song = makeSong(title: item.title.isEmpty ? "导入歌曲" : item.title,
                                 artist: item.artist.isEmpty ? "我的曲库" : item.artist,
                                 name: playName, url: playUrl)
            addSongAndSelect(song, message: "已加入曲库：\(song.title)")
            yycList = []
            yycSearched = false
            yycQuery = ""
        } catch {
            if !handleAuthError(error) {
                toast("入库失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
            }
        }
        yycImportId = ""
        statusMsg = ""
    }

    private func toggleRecording() {
        if recording {
            finishRecording()
            return
        }
        guard requireLogin("登录后才能录制音色样本") else { return }
        if uploadBusy { toast("正在上传，请稍候"); return }
        Task { @MainActor in
            let granted = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
                AVAudioSession.sharedInstance().requestRecordPermission { ok in
                    cont.resume(returning: ok)
                }
            }
            if granted {
                beginRecording()
            } else {
                toast("麦克风权限被拒绝，请允许权限或上传音色样本")
            }
        }
    }

    private func beginRecording() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("voice_sample_\(Int(Date().timeIntervalSince1970)).m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]
            let r = try AVAudioRecorder(url: url, settings: settings)
            r.prepareToRecord()
            r.record()
            recorder = r
            recURL = url
            recStart = Date()
            recSeconds = 0
            recording = true
            statusMsg = "录音中 0 秒（建议 10-30 秒）"
        } catch {
            recording = false
            toast("无法开始录音：\(error.localizedDescription)")
        }
    }

    private func finishRecording() {
        guard recording || recorder != nil else { return }
        recording = false
        recorder?.stop()
        recorder = nil
        guard let url = recURL else { statusMsg = ""; return }
        recURL = nil
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? NSNumber)?.intValue ?? 0
        if size < 1000 {
            try? FileManager.default.removeItem(at: url)
            statusMsg = ""
            toast("录音太短，请重录（建议 10-30 秒）")
            return
        }
        do {
            let data = try Data(contentsOf: url)
            try? FileManager.default.removeItem(at: url)
            let name = "voice_sample_\(Int(Date().timeIntervalSince1970)).m4a"
            Task { @MainActor in await uploadRef(data: data, name: name, mime: "audio/mp4") }
        } catch {
            statusMsg = ""
            toast("读取录音失败：\(error.localizedDescription)")
        }
    }

    private func startGenerate() async {
        guard requireLogin("登录后才能生成 AI 翻唱") else { return }
        guard let r = ref else { toast("先录制或上传音色样本"); return }
        guard let song = selectedSong else { toast("先从曲库点一首原唱"); return }
        if generating { return }
        generating = true
        stopping = false
        progress = 0
        providerStatus = ""
        statusMsg = "创建翻唱任务…"
        jobStartedAt = Date().timeIntervalSince1970
        result = nil
        player.stop()
        saveState()
        do {
            let jid = try await api.startConvert(ref: r.name, target: song.name, mode: mode)
            jobId = jid
            progress = 3
            statusMsg = "已提交，等待云端处理…"
            saveState()
            startPoll(jid)
        } catch {
            generating = false
            stopping = false
            jobId = ""
            statusMsg = ""
            let msg = (error as? VoiceApiError)?.message ?? error.localizedDescription
            if !handleAuthError(error) {
                if msg.contains("超过 5 分钟") {
                    statusMsg = "原唱超过 5 分钟，当前最长支持 5 分钟。"
                    toast("原唱超过 5 分钟，当前最长支持 5 分钟")
                } else {
                    toast("创建翻唱失败：\(msg)")
                }
            }
            saveState()
        }
    }

    private func startPoll(_ jid: String) {
        pollTask?.cancel()
        generating = true
        stopping = false
        pollTask = Task { @MainActor in
            var misses = 0
            while !Task.isCancelled {
                do {
                    let job = try await api.convertStatus(jobId: jid)
                    misses = 0
                    if job.progress > 0 { progress = job.progress }
                    if !job.providerStatus.isEmpty { providerStatus = job.providerStatus }
                    if !job.message.isEmpty { statusMsg = job.message }
                    if job.status == "done" && !job.url.isEmpty {
                        let full = api.resolveUrl(job.url)
                        let title = selectedSong?.title ?? "我的翻唱"
                        result = VoiceResult(url: full, video: job.video, title: title)
                        generating = false
                        stopping = false
                        jobId = ""
                        progress = 100
                        providerStatus = "SUCCESS"
                        statusMsg = "翻唱完成，请点击「播放翻唱」试听。"
                        saveState()
                        saveCoverHistory(VoiceResult(url: full, video: job.video, title: title), mode: mode)
                        toast("AI 翻唱完成")
                        return
                    }
                    if job.status == "failed" {
                        let err = job.error.isEmpty ? "未知错误" : job.error
                        generating = false
                        stopping = false
                        jobId = ""
                        providerStatus = "FAIL"
                        statusMsg = "翻唱失败：\(err)"
                        saveState()
                        toast("翻唱失败：\(err)")
                        return
                    }
                } catch {
                    let e = error as? VoiceApiError
                    if let code = e?.status, code == 401 || code == 403 || code == 404 {
                        generating = false
                        stopping = false
                        jobId = ""
                        statusMsg = "查询任务失败：\(e?.message ?? "请稍后重试")"
                        saveState()
                        return
                    }
                    misses += 1
                    if misses >= 30 {
                        generating = false
                        stopping = false
                        statusMsg = "网络异常，任务状态查询已暂停，可稍后重新进入页面恢复"
                        return
                    }
                }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
        }
    }

    private func cancelGenerate() async {
        let jid = jobId
        guard !jid.isEmpty, !stopping else { return }
        stopping = true
        statusMsg = "正在停止任务…"
        await api.cancelConvert(jobId: jid)
        pollTask?.cancel()
        pollTask = nil
        generating = false
        stopping = false
        jobId = ""
        providerStatus = ""
        progress = 0
        statusMsg = "任务已停止"
        player.stop()
        saveState()
        toast("已停止 AI 翻唱")
    }
}

private struct VoiceMiniButton: View {
    let title: String
    var primary: Bool = false
    var danger: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(danger ? Color(hex: "B42318") : (primary ? .white : AijuTheme.text))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(primary ? AijuTheme.primary : AijuTheme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(primary ? Color.clear : (danger ? Color(hex: "EF4444").opacity(0.45) : AijuTheme.line.opacity(0.75)), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
