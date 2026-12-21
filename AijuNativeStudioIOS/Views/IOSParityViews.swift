import SwiftUI

struct AdminModelsFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    @State private var groups: [String: Any] = [:]
    @State private var loading = false
    @State private var error = ""

    private let meta: [(String, String, String)] = [
        ("llm", "文案 / 剧情 LLM", "✍️"),
        ("vision", "视觉模型", "👁"),
        ("image", "图片模型", "🖼"),
        ("tts", "配音 TTS", "🔊"),
        ("asr", "语音识别 ASR", "🎙"),
        ("happywan", "HappyWan 官方视频（480P）", "🎬"),
        ("aimasker", "AiMasker 视频", "🎬"),
        ("mediakit", "视频剪辑（AI MediaKit）", "✂️"),
        ("videorepair", "视频修复（AI 画质增强 / 超分）", "🛠"),
        ("tecmz", "翻唱模型（TecMZ SeedVC）", "🎤")
    ]

    private func s(_ o: [String: Any], _ k: String) -> String {
        if let v = o[k] as? String { return v.trimmingCharacters(in: .whitespacesAndNewlines) }
        return ""
    }
    private func load() async {
        guard store.isLoggedIn, store.isAdmin else {
            error = "需要管理员账号登录后查看"
            groups = [:]
            return
        }
        loading = true
        error = ""
        defer { loading = false }
        do {
            let r = try await store.voiceApi.adminModels()
            groups = (r["groups"] as? [String: Any]) ?? [:]
        } catch {
            self.error = (error as? VoiceApiError)?.message ?? error.localizedDescription
            groups = [:]
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("API 模型配置").font(.system(size: 20, weight: .heavy))
                        Text("当前服务器使用的模型接口；API Key 只显示是否已配置。")
                            .font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                    }
                    Spacer()
                    Button("刷新") { Task { await load() } }
                        .font(.system(size: 11, weight: .bold)).buttonStyle(.plain)
                }
                if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
                } else if !error.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("模型配置读取失败").font(.system(size: 14, weight: .bold))
                        Text(error).font(.system(size: 12)).foregroundColor(Color(hex: "B42318"))
                        if store.isAdmin { Button("重试") { Task { await load() } }.buttonStyle(AijuOutlineButtonStyle()) }
                    }.padding(14).frame(maxWidth: .infinity, alignment: .leading).aijuCard()
                } else {
                    ForEach(meta, id: \.0) { item in
                        let g = (groups[item.0] as? [String: Any]) ?? [:]
                        let provider = s(g, "provider")
                        let baseUrl = s(g, "base_url")
                        let model = s(g, "model")
                        let timeout = s(g, "timeout")
                        let voice = s(g, "voice")
                        let workflow = s(g, "workflow_id")
                        let keySet = (g["api_key_set"] as? Bool) ?? false
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(item.2).font(.system(size: 17))
                                Text(item.1).font(.system(size: 14, weight: .bold)).foregroundColor(AijuTheme.text)
                                Spacer()
                                Text(keySet ? "Key 已配置" : "Key 未配置")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(keySet ? Color(hex: "15803D") : AijuTheme.textSecondary)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background((keySet ? Color(hex: "15803D") : Color.gray).opacity(0.12)).clipShape(Capsule())
                            }
                            modelRow("模型", model.isEmpty ? "未配置" : model)
                            modelRow("接口地址", baseUrl.isEmpty ? "—" : baseUrl)
                            modelRow("超时", timeout.isEmpty ? "—" : "\(timeout) 秒")
                            if !voice.isEmpty { modelRow("默认音色", voice) }
                            if !workflow.isEmpty { modelRow("工作流 ID", workflow) }
                            if !provider.isEmpty { modelRow("API 商家", provider) }
                        }
                        .padding(13).frame(maxWidth: .infinity, alignment: .leading).aijuCard(radius: 16)
                    }
                }
            }
            .padding(12)
        }
        .background(AijuTheme.bg)
        .task { await load() }
    }

    private func modelRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary).frame(width: 70, alignment: .leading)
            Text(value).font(.system(size: 12)).foregroundColor(AijuTheme.text).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.vertical, 3)
        .overlay(Rectangle().fill(AijuTheme.line.opacity(0.35)).frame(height: 0.5), alignment: .bottom)
    }
}
