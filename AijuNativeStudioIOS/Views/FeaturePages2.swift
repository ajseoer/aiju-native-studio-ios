import SwiftUI
import UniformTypeIdentifiers

struct ImageToVideoFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void

    @State private var step = 0
    @State private var imageLabel = "未选择图片"
    @State private var prompt = ""
    @State private var style = "自动识别（按提示词）"
    @State private var videoModel = "AiMasker HappyWan 满血（480P·4–45秒）"
    @State private var duration = "45 秒"
    @State private var aspect = "9:16 竖屏"
    @State private var generating = false
    @State private var generated = false

    private var hasImage: Bool { imageLabel != "未选择图片" }

    private func startGenerate() {
        guard store.isLoggedIn, !generating else { return }
        if prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            prompt = "镜头缓慢推进，主体自然呼吸，光影轻微流动"
        }
        step = 2
        generating = true
        generated = false
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            generating = false
            generated = true
            step = 3
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                StudioFlowHeaderView(
                    steps: ["图片节点", "文本节点", "视频节点", "成片"],
                    activeStep: step,
                    statusText: "⚡ 全部生成",
                    onNewProject: onNewProject,
                    onStatusClick: { startGenerate() },
                    onStepClick: { step = $0 }
                )

                HStack(spacing: 6) {
                    ForEach(["适应画布", "恢复初始", "历史", "清空"], id: \.self) { label in
                        Button(label) {
                            switch label {
                            case "清空":
                                imageLabel = "未选择图片"
                                prompt = ""
                                generated = false
                                step = 0
                            case "恢复初始":
                                prompt = ""
                                style = "自动识别（按提示词）"
                                videoModel = "AiMasker HappyWan 满血（480P·4–45秒）"
                                duration = "45 秒"
                                aspect = "9:16 竖屏"
                            case "历史":
                                step = generated ? 3 : 0
                            default:
                                break
                            }
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(AijuTheme.text)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(AijuTheme.surface)
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(AijuTheme.line.opacity(0.7), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .buttonStyle(.plain)
                    }
                }
                .padding(7)
                .aijuCard(radius: 14)

                if !store.isLoggedIn {
                    FeatureGuestBannerView(onShowLogin: onShowLogin)
                }

                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        Circle().fill(AijuTheme.blue).frame(width: 7, height: 7)
                        Text("图片节点")
                            .font(.system(size: 14, weight: .bold))
                        Spacer()
                        Text("×")
                            .font(.system(size: 14))
                            .foregroundColor(AijuTheme.textSecondary)
                    }
                    Button {
                        imageLabel = "示例图片.jpg"
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "photo")
                                .font(.system(size: 30))
                                .foregroundColor(AijuTheme.textSecondary)
                            Text("点击上传，或把图片拖进来")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(AijuTheme.text)
                            Text("支持 JPG / PNG / WEBP，主体清晰、画面完整；会作为视频节点的首帧 / 参考图。")
                                .font(.system(size: 11))
                                .foregroundColor(AijuTheme.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.vertical, 22)
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity)
                        .background(AijuTheme.bg.opacity(0.55))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(AijuTheme.line.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    HStack {
                        Text(imageLabel)
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.textSecondary)
                        Spacer()
                        Text(hasImage ? "已上传" : "待上传")
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.textSecondary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 16)

                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        Circle().fill(AijuTheme.teal).frame(width: 7, height: 7)
                        Text("镜头 1")
                            .font(.system(size: 14, weight: .bold))
                        Spacer()
                        Text(generated ? "已生成" : (generating ? "生成中" : "未生成"))
                            .font(.system(size: 11))
                            .foregroundColor(generated ? AijuTheme.green : AijuTheme.textSecondary)
                        Text("×")
                            .font(.system(size: 14))
                            .foregroundColor(AijuTheme.textSecondary)
                    }
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("已连接 \(hasImage ? "1" : "0")/9 张图片")
                                .font(.system(size: 11, weight: .semibold))
                            Text(hasImage ? "还有 8 张未上传" : "还有 9 张未上传")
                                .font(.system(size: 11))
                                .foregroundColor(AijuTheme.textSecondary)
                        }
                        Spacer()
                        Button("＋ 连线") { imageLabel = "示例图片.jpg" }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(AijuTheme.text)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(AijuTheme.surface)
                            .overlay(Capsule().stroke(AijuTheme.line.opacity(0.7), lineWidth: 1))
                            .clipShape(Capsule())
                            .buttonStyle(.plain)
                    }
                    .padding(10)
                    .background(AijuTheme.surfaceVariant.opacity(0.5))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    if hasImage {
                        VStack(spacing: 3) {
                            Text("×")
                                .font(.system(size: 10))
                                .foregroundColor(AijuTheme.textSecondary)
                            Text("图1")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .frame(width: 54, height: 48)
                        .background(AijuTheme.surface)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AijuTheme.line.opacity(0.7), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    Text("提示词（动作 / 运镜描述，选填）")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    AijuTextEditor(text: $prompt, placeholder: "描述主体动作、表情和镜头运动…", minHeight: 78)
                        .disabled(generating)

                    HStack(spacing: 8) {
                        Button("＋ 文本连线") { imageLabel = "示例图片.jpg" }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(AijuTheme.text)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(AijuTheme.surface)
                            .overlay(Capsule().stroke(AijuTheme.line.opacity(0.7), lineWidth: 1))
                            .clipShape(Capsule())
                            .buttonStyle(.plain)
                        Button("示例描述") {
                            prompt = "镜头缓慢推进，主体自然呼吸，光影轻微流动，背景保持稳定"
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(AijuTheme.primary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(AijuTheme.surface)
                        .overlay(Capsule().stroke(AijuTheme.line.opacity(0.7), lineWidth: 1))
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                    }

                    Text("选择风格")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    PickerBoxView(
                        selectedValue: style,
                        options: ["自动识别（按提示词）", "通用", "人物表演", "产品展示", "风景氛围", "剧情短剧", "宠物萌娃", "舞蹈卡点", "美食", "写真变装"].map { PickerOption(value: $0, label: $0) },
                        onSelect: { style = $0 }
                    )
                    .disabled(generating)

                    Text("视频模型")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    PickerBoxView(
                        selectedValue: videoModel,
                        options: [
                            "AiMasker HappyWan 满血（480P·4–45秒）",
                            "AiMasker HappyWan 特惠（480P·按条 4–45秒）",
                            "AiMasker HappyWan 标准（480P·4–45秒）"
                        ].map { PickerOption(value: $0, label: $0) },
                        onSelect: { videoModel = $0 }
                    )
                    .disabled(generating)

                    Text("时长（每段45秒）")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    PickerBoxView(
                        selectedValue: duration,
                        options: ["45 秒", "90 秒"].map { PickerOption(value: $0, label: $0) },
                        onSelect: { duration = $0 }
                    )
                    .disabled(generating)

                    Text("画面比例")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    PickerBoxView(
                        selectedValue: aspect,
                        options: ["9:16 竖屏", "3:4 竖版", "1:1 方形", "4:3 横版", "16:9 横屏"].map { PickerOption(value: $0, label: $0) },
                        onSelect: { aspect = $0 }
                    )
                    .disabled(generating)

                    Button(generating ? "正在生成视频…" : "生成视频") {
                        startGenerate()
                    }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(!store.isLoggedIn || generating)
                    .opacity(store.isLoggedIn && !generating ? 1 : 0.45)
                    Text("预计 65 积分 · 失败自动退（本地演示不扣积分）")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 16)

                HStack(spacing: 12) {
                    Text("图").font(.system(size: 11, weight: .bold))
                    Text("文").font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                    Text("−  104%  ＋").font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(AijuTheme.surface)
                .overlay(Capsule().stroke(AijuTheme.line.opacity(0.6), lineWidth: 1))
                .clipShape(Capsule())
                .frame(maxWidth: .infinity)

                if generated {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("成片 · 生成完成（本地演示）")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(AijuTheme.green)
                        Text("图片：\(imageLabel) · 风格：\(style)\n模型：\(videoModel)\n时长：\(duration) · 比例：\(aspect)\n提示词：\(prompt.isEmpty ? "未填写" : prompt)")
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.textSecondary)
                        DemoVideoPlayerView(urlString: StudioStore.sampleVideoURL)
                            .frame(height: 180)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .aijuCard(radius: 16)
                }
            }
            .padding(12)
        }
        .background(AijuTheme.bg)
    }
}

struct MerchantVideoFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void
    let onOpenTab: (Int) -> Void

    @State private var step = 0
    @State private var productImageCount = 0
    @State private var personImage = ""
    @State private var product = ""
    @State private var category = "自动识别（AI 根据商品图判断）"
    @State private var sellingInput = ""
    @State private var duration = "45 秒 · 1 段"
    @State private var platform = "抖音"
    @State private var scriptStyle = "自动匹配（不预设）"
    @State private var mode = "小白模式"
    @State private var points: [String] = []
    @State private var hooks: [String] = []
    @State private var selectedHook = "未选择"
    @State private var recognizing = false
    @State private var generating = false
    @State private var script: String? = nil
    @State private var saved = false
    @State private var videoGenerating = false
    @State private var videoReady = false

    private let productCategories = [
        "自动识别（AI 根据商品图判断）", "餐饮美食", "美妆个护", "服饰鞋包",
        "家居百货", "数码3C", "母婴宠物", "本地生活"
    ]

    private func recognizeProduct() {
        guard store.isLoggedIn, !recognizing, !generating else { return }
        recognizing = true
        let name = product.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "商品" : product
        points = [
            "\(name) 外观质感出色，第一眼就能抓住注意力",
            "使用场景直观，适合短视频快速展示效果",
            "今天下单更划算，适合直播间限时转化"
        ]
        hooks = [
            "别再乱买了，\(name)这一招直接封神",
            "同事追着我要链接的\(name)，到底有多好用",
            "只花 3 秒，看懂\(name)为什么值得买"
        ]
        selectedHook = "未选择"
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 900_000_000)
            recognizing = false
        }
    }

    private func refreshHooks() {
        let name = product.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "商品" : product
        hooks = [
            "别再乱买了，\(name)这一招直接封神",
            "同事追着我要链接的\(name)，到底有多好用",
            "只花 3 秒，看懂\(name)为什么值得买"
        ]
        selectedHook = "未选择"
    }

    private func generateScript() {
        guard store.isLoggedIn, !generating, !recognizing else { return }
        generating = true
        script = nil
        let name = product.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "爆款好物" : product
        let pointsText = (points.isEmpty ? [sellingInput.isEmpty ? "好用到超出预期，今天直播间价格更划算" : sellingInput] : points).joined(separator: "；")
        let second = duration.hasPrefix("90") ? "\n\n【第2段｜45秒】\n\(name)限时福利继续。镜头切换到使用场景与价格牌。\n主播：今天下单立减，错过恢复原价。\n顾客：我已经下单了，给我也留一份。" : ""
        let generatedScript = "【第1段｜45秒】\n\(name)带货短视频开场。\(platform) · \(scriptStyle) · \(duration)。\n主播：\(pointsText)\n主播：\(selectedHook == "未选择" ? "今天直播间下单，还有专属赠品。" : selectedHook)\n顾客：看起来不错，怎么买？\(second)"
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            generating = false
            script = generatedScript
            step = 1
            saved = false
            videoReady = false
        }
    }

    private func startVideoGenerate() {
        guard store.isLoggedIn, !videoGenerating else { return }
        videoGenerating = true
        videoReady = false
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            videoGenerating = false
            videoReady = true
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                StudioFlowHeaderView(
                    steps: ["商品与脚本", "卖点分镜", "生成视频", "成片"],
                    activeStep: step,
                    statusText: step == 3 ? "已成片" : (step == 2 ? "生成视频" : (script != nil ? "卖点分镜" : "准备素材")),
                    onNewProject: onNewProject,
                    onStepClick: { step = $0 }
                )

                if !store.isLoggedIn {
                    FeatureGuestBannerView(onShowLogin: onShowLogin)
                }

                if step == 0 {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Text("1")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(AijuTheme.primary)
                                .frame(width: 24, height: 24)
                                .background(AijuTheme.primarySoft)
                                .clipShape(Circle())
                            Text("商品素材")
                                .font(.system(size: 15, weight: .bold))
                        }
                        Text("上传一张商品主图即可开始；图片会锁定商品外观，AI 结合商品图识别并提炼卖点。")
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.textSecondary)
                        Button {
                            if productImageCount < 6 { productImageCount += 1 }
                        } label: {
                            VStack(spacing: 4) {
                                Text("＋ 上传商品图（建议 1–4 张）")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(AijuTheme.text)
                                Text(productImageCount == 0 ? "第一张自动作为主图并锁定外观；支持点击选择，最多 6 张" : "已选 \(productImageCount) 张：商品图\(productImageCount).jpg")
                                    .font(.system(size: 11))
                                    .foregroundColor(AijuTheme.textSecondary)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity)
                            .background(AijuTheme.surfaceVariant.opacity(0.35))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(AijuTheme.line.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        HStack(alignment: .top, spacing: 6) {
                            Text("🔒")
                            Text("上传商品图后自动开启「商品原图锁定」：每段视频都会参考图1主图，保持商品不变形。")
                                .font(.system(size: 11))
                                .foregroundColor(AijuTheme.green)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AijuTheme.greenSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                        HStack {
                            Text("真人图（出镜人物参考）")
                                .font(.system(size: 14, weight: .bold))
                            Spacer()
                            Text("选填 · 固定同一位真人出镜")
                                .font(.system(size: 10))
                                .foregroundColor(AijuTheme.textSecondary)
                        }
                        Button {
                            personImage = personImage.isEmpty ? "真人参考图.jpg" : ""
                        } label: {
                            VStack(spacing: 3) {
                                Text("＋ 上传真人图（固定出镜真人，选填）")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(AijuTheme.text)
                                Text(personImage.isEmpty ? "上传 1 张真人照片作为出镜人物参考：生成的每一段视频都会固定同一位真人出镜，保持五官、发型一致、不换脸" : "已选真人图：\(personImage)")
                                    .font(.system(size: 11))
                                    .foregroundColor(AijuTheme.textSecondary)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity)
                            .background(AijuTheme.surfaceVariant.opacity(0.35))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(AijuTheme.line.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        AijuTextField(title: "商品名称", text: $product).disabled(generating || recognizing)
                        Text("商品种类")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                        PickerBoxView(
                            selectedValue: category,
                            options: productCategories.map { PickerOption(value: $0, label: $0) },
                            onSelect: { category = $0 }
                        )
                        .disabled(generating)
                        AijuTextEditor(text: $sellingInput, placeholder: "商品卖点（选填）", minHeight: 74).disabled(generating)

                        Text("成片时长")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                        Text("9:16 竖屏 · 45 秒 1 段 / 90 秒 2 段")
                            .font(.system(size: 10))
                            .foregroundColor(AijuTheme.textSecondary)
                        HStack(spacing: 8) {
                            ChoiceChipView(label: "45 秒 · 1 段", selected: duration == "45 秒 · 1 段") { duration = "45 秒 · 1 段" }
                            ChoiceChipView(label: "90 秒 · 2 段", selected: duration == "90 秒 · 2 段") { duration = "90 秒 · 2 段" }
                        }

                        Text("发布平台")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                        Text("自动适配平台合规与节奏")
                            .font(.system(size: 10))
                            .foregroundColor(AijuTheme.textSecondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(["抖音", "TikTok Shop", "快手", "小红书", "视频号"], id: \.self) { item in
                                    ChoiceChipView(label: item, selected: platform == item) { platform = item }
                                }
                            }
                        }

                        Text("脚本风格（ClipForge）")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                        Text("未选择时由 AI 根据商品图和商品种类自动匹配")
                            .font(.system(size: 10))
                            .foregroundColor(AijuTheme.textSecondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(["自动匹配（不预设）", "情景短剧", "反转剧场", "街头采访", "剧情故事", "开箱测评", "物品拟人", "对比测评", "口播讲解", "达人讲解", "痛点推荐", "场景安利", "自定义风格"], id: \.self) { item in
                                    ChoiceChipView(label: item, selected: scriptStyle == item) { scriptStyle = item }
                                }
                            }
                        }
                    }
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .aijuCard(radius: 16)

                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 8) {
                            Text("2")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(AijuTheme.primary)
                                .frame(width: 24, height: 24)
                                .background(AijuTheme.primarySoft)
                                .clipShape(Circle())
                            Text("ClipForge AI 创作")
                                .font(.system(size: 15, weight: .bold))
                        }
                        HStack(spacing: 8) {
                            ChoiceChipView(label: "小白模式", selected: mode == "小白模式") { mode = "小白模式" }
                            ChoiceChipView(label: "导演模式", selected: mode == "导演模式") { mode = "导演模式" }
                        }
                        Text("Step 1 · 商品识别与核心卖点")
                            .font(.system(size: 13, weight: .bold))
                        HStack(spacing: 8) {
                            Button(recognizing ? "识别中…" : "AI 识别商品 · 提炼卖点") {
                                recognizeProduct()
                            }
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(AijuTheme.primary)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .buttonStyle(.plain)
                            .disabled(!store.isLoggedIn || recognizing || generating)
                            .opacity(store.isLoggedIn && !recognizing && !generating ? 1 : 0.45)

                            Button("换一批3秒钩子") {
                                refreshHooks()
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(AijuTheme.primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 9)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(AijuTheme.primary.opacity(0.45), lineWidth: 1))
                            .buttonStyle(.plain)
                            .disabled(!store.isLoggedIn || recognizing)
                            .opacity(store.isLoggedIn && !recognizing ? 1 : 0.45)
                        }
                        Text("核心卖点（可编辑，3–5 条）")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                        if points.isEmpty {
                            Text("点击「AI 识别商品」，AI 会结合商品图自动提炼 3–5 条卖点。")
                                .font(.system(size: 11))
                                .foregroundColor(AijuTheme.textSecondary)
                        } else {
                            ForEach(points.indices, id: \.self) { index in
                                TextField("卖点 \(index + 1)", text: Binding(
                                    get: { index < points.count ? points[index] : "" },
                                    set: { newValue in
                                        if index < points.count { points[index] = newValue }
                                    }
                                ))
                                .font(.system(size: 13))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 9)
                                .background(AijuTheme.surface)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(AijuTheme.line.opacity(0.8), lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .disabled(generating)
                            }
                        }
                        Text("3 秒开场钩子（点击选择）")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AijuTheme.textSecondary)
                        if hooks.isEmpty {
                            Text("未选择（先点「换一批3秒钩子」生成可选钩子）")
                                .font(.system(size: 11))
                                .foregroundColor(AijuTheme.textSecondary)
                        } else {
                            ForEach(hooks, id: \.self) { hook in
                                let selected = selectedHook == hook
                                Button {
                                    selectedHook = hook
                                } label: {
                                    Text(hook)
                                        .font(.system(size: 12))
                                        .foregroundColor(selected ? AijuTheme.primary : AijuTheme.text)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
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
                        Button(generating ? "正在生成带货脚本…" : "生成带货脚本（本地演示）") {
                            generateScript()
                        }
                        .buttonStyle(AijuPrimaryButtonStyle())
                        .disabled(!store.isLoggedIn || generating || recognizing)
                        .opacity(store.isLoggedIn && !generating && !recognizing ? 1 : 0.45)
                    }
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .aijuCard(radius: 16)
                } else if step == 1 {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("卖点分镜")
                            .font(.system(size: 15, weight: .bold))
                        if let script = script {
                            Text(script)
                                .font(.system(size: 12))
                                .foregroundColor(AijuTheme.text)
                            HStack(spacing: 8) {
                                Button(saved ? "已保存到项目" : "保存为项目") {
                                    let name = product.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "带货短视频" : product
                                    store.createProjectWithScript(name: "\(name)-带货视频", script: script)
                                    saved = true
                                }
                                .buttonStyle(AijuPrimaryButtonStyle())
                                .disabled(saved)
                                .opacity(saved ? 0.5 : 1)

                                Button("去生成视频") { step = 2 }
                                    .buttonStyle(AijuOutlineButtonStyle())
                            }
                            if saved {
                                Button("去剧本页查看已保存项目 →") { onOpenTab(0) }
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(AijuTheme.primary)
                                    .buttonStyle(.plain)
                            }
                        } else {
                            Text("还没有生成带货脚本，请先回到「商品与脚本」完成商品识别并生成脚本。")
                                .font(.system(size: 12))
                                .foregroundColor(AijuTheme.textSecondary)
                            Button("返回商品与脚本") { step = 0 }
                                .buttonStyle(AijuOutlineButtonStyle())
                        }
                    }
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .aijuCard(radius: 16)
                } else if step == 2 {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("生成视频")
                            .font(.system(size: 15, weight: .bold))
                        Text("商品：\(product.isEmpty ? "未填写" : product) · \(platform) · \(duration) · \(scriptStyle)")
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.textSecondary)
                        if script == nil {
                            Text("请先在「商品与脚本」生成带货脚本。")
                                .font(.system(size: 12))
                                .foregroundColor(AijuTheme.textSecondary)
                            Button("返回商品与脚本") { step = 0 }
                                .buttonStyle(AijuOutlineButtonStyle())
                        } else {
                            Button(videoGenerating ? "正在生成带货视频…" : "开始生成带货视频（本地演示）") {
                                startVideoGenerate()
                            }
                            .buttonStyle(AijuPrimaryButtonStyle())
                            .disabled(!store.isLoggedIn || videoGenerating)
                            .opacity(store.isLoggedIn && !videoGenerating ? 1 : 0.45)
                            if videoReady {
                                HStack {
                                    Text("✓ 带货视频已生成（本地演示）")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(AijuTheme.green)
                                    Spacer()
                                    Button("看片") { step = 3 }
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(AijuTheme.primary)
                                        .buttonStyle(.plain)
                                }
                                .padding(10)
                                .background(AijuTheme.greenSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                    }
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .aijuCard(radius: 16)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("成片")
                            .font(.system(size: 15, weight: .bold))
                        if !videoReady {
                            Text("还没有生成成片，请先在「生成视频」步骤生成视频。")
                                .font(.system(size: 12))
                                .foregroundColor(AijuTheme.textSecondary)
                            Button("去生成视频") { step = 2 }
                                .buttonStyle(AijuOutlineButtonStyle())
                        } else {
                            Text("规格：\(duration) · \(platform) · 9:16 竖屏")
                                .font(.system(size: 11))
                                .foregroundColor(AijuTheme.textSecondary)
                            DemoVideoPlayerView(urlString: StudioStore.sampleVideoURL)
                                .frame(height: 200)
                            Text("成片已生成并保存在当前页面（本地演示占位视频）。")
                                .font(.system(size: 11))
                                .foregroundColor(AijuTheme.textSecondary)
                        }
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

struct MotionCloneFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void

    @State private var step = 0
    @State private var videoLabel = ""
    @State private var roleImages = 0
    @State private var linkText = ""
    @State private var notes = ""
    @State private var generating = false
    @State private var result: [String]? = nil

    private func generate() {
        guard store.isLoggedIn, !generating, !videoLabel.isEmpty, roleImages > 0 else { return }
        generating = true
        result = nil
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            let capturedNotes = notes
            result = [
                "0.0s - 1.2s  起势：复刻参考动作起始姿态，镜头跟随主体",
                "1.2s - 2.8s  主动作：核心动作与节奏对齐参考视频",
                "2.8s - 4.0s  定格：动作收尾与神情特写" + (capturedNotes.isEmpty ? "" : "\n复刻要求：\(capturedNotes)")
            ]
            generating = false
            step = 1
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                StudioFlowHeaderView(
                    steps: ["参考视频", "视频分镜", "生成视频", "成片"],
                    activeStep: step,
                    statusText: videoLabel.isEmpty ? "待上传参考视频" : "已上传参考视频",
                    onNewProject: onNewProject,
                    onStepClick: { step = $0 }
                )

                if !store.isLoggedIn {
                    FeatureGuestBannerView(onShowLogin: onShowLogin)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("① 参考视频")
                        .font(.system(size: 15, weight: .bold))
                    Text("只提取动作与节奏，不复制原人物")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                    Button {
                        videoLabel = "参考视频（本地演示）.mp4"
                    } label: {
                        VStack(spacing: 5) {
                            Text(videoLabel.isEmpty ? "还没有参考视频" : videoLabel)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(2)
                            Text("点击选择本地视频")
                                .font(.system(size: 12))
                                .foregroundColor(Color(hex: "BDB6B0"))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 160)
                        .background(Color(hex: "1C1A19"))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button("选择本地视频") {
                        videoLabel = "参考视频（本地演示）.mp4"
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AijuTheme.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(AijuTheme.surfaceVariant.opacity(0.7))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .buttonStyle(.plain)

                    HStack(spacing: 7) {
                        TextField("或粘贴抖音链接 / 分享文案", text: $linkText)
                            .font(.system(size: 12))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 10)
                            .background(AijuTheme.surface)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(AijuTheme.line.opacity(0.8), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        Button("粘贴") {
                            linkText = "https://v.douyin.com/demo-link/ 复制此链接"
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.text)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 10)
                        .background(AijuTheme.surfaceVariant.opacity(0.7))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .buttonStyle(.plain)
                        Button("下载") {
                            if !linkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                videoLabel = "抖音参考视频（本地演示）"
                            }
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.text)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 10)
                        .background(AijuTheme.surfaceVariant.opacity(0.7))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .buttonStyle(.plain)
                    }
                    Text("抖音链接受限时，先在抖音保存视频，再选择本地视频上传。")
                        .font(.system(size: 10))
                        .foregroundColor(AijuTheme.textSecondary)
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 16)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("② 角色参考图（必填）")
                            .font(.system(size: 15, weight: .bold))
                        Spacer()
                        Text("按原片从左到右排序 · 最多 9 张")
                            .font(.system(size: 10))
                            .foregroundColor(AijuTheme.textSecondary)
                    }
                    Button {
                        if roleImages < 9 { roleImages += 1 }
                    } label: {
                        VStack(spacing: 4) {
                            Text("＋")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundColor(AijuTheme.primary)
                            Text("添加图片")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(AijuTheme.text)
                            Text("已添加 \(roleImages) 张 · 单人就传 1 张；双人传两张，图1在左、图2在右，系统会自动拼成双人参考图。")
                                .font(.system(size: 11))
                                .foregroundColor(AijuTheme.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity)
                        .background(AijuTheme.surfaceVariant.opacity(0.35))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(AijuTheme.line.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    Text("每人 1 张，按原片人物从左到右的顺序上传（图1=最左，图2=第二…），最多 9 张；全部上传完成后才能生成。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 16)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("③ 复刻要求")
                            .font(.system(size: 15, weight: .bold))
                        Spacer()
                        Text("可补充服装、场景、风格")
                            .font(.system(size: 10))
                            .foregroundColor(AijuTheme.textSecondary)
                    }
                    AijuTextEditor(text: $notes, placeholder: "可补充服装、场景、风格；不写就按参考视频复刻。", minHeight: 86)
                        .disabled(generating)
                    Button(generating ? "正在拆解参考视频…" : "AI 拆解参考视频 →") {
                        generate()
                    }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(!store.isLoggedIn || videoLabel.isEmpty || roleImages == 0 || generating)
                    .opacity(store.isLoggedIn && !videoLabel.isEmpty && roleImages > 0 && !generating ? 1 : 0.45)
                    if videoLabel.isEmpty || roleImages == 0 {
                        Text("请先上传参考视频和至少 1 张角色参考图。")
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.textSecondary)
                    }
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 16)

                if let lines = result {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("视频分镜 · 拆解完成（本地演示）")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(AijuTheme.green)
                        ForEach(lines.indices, id: \.self) { index in
                            let line = lines[index]
                            HStack(alignment: .top, spacing: 4) {
                                Text("\(index + 1). ")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(AijuTheme.primary)
                                Text(line)
                                    .font(.system(size: 12))
                                    .foregroundColor(AijuTheme.text)
                            }
                        }
                        Text("参考素材：\(videoLabel) · 角色图：\(roleImages) 张")
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.textSecondary)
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

struct VideoRepairFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void

    @State private var step = 0
    @State private var videoLabel = ""
    @State private var videoUrl = ""
    @State private var resolution = "1080P（推荐）"
    @State private var version = "专业版（30+ 算法，影视级）"
    @State private var frameRate = "保持原帧率"
    @State private var repairing = false
    @State private var uploading = false
    @State private var progress = 0
    @State private var done = false
    @State private var resultUrl = ""
    @State private var errorMsg = ""
    @State private var jobStatus = ""
    @State private var showPicker = false

    private func resCode() -> String {
        if resolution.hasPrefix("720") { return "720p" }
        if resolution.hasPrefix("2K") { return "2k" }
        if resolution.hasPrefix("4K") { return "4k" }
        return "1080p"
    }
    private func verCode() -> String {
        if version.hasPrefix("标准") { return "standard" }
        if version.hasPrefix("大模型") { return "generative" }
        return "professional"
    }
    private func openURL(_ raw: String) {
        if let url = URL(string: raw) { UIApplication.shared.open(url) }
    }
    private func saveRepairCloud(_ d: [String: Any], sourceUrl: String, jid: String) {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let taskId = (d["task_id"] as? String) ?? ""
        let id = "vrepair_\(Int(now))_\(Int.random(in: 100...999))"
        let out = resultUrl
        let job: [String: Any] = [
            "id": id, "kind": "edit", "created": now, "updated": now,
            "job_id": jid, "name": "视频修复 · \(DateFormatter.localizedString(from: Date(), dateStyle: .short, timeStyle: .short))",
            "mode": "repair", "task_id": taskId, "source_url": sourceUrl, "video_url": out,
            "resolution": (d["resolution"] as? String) ?? resCode(),
            "tool_version": (d["tool_version"] as? String) ?? verCode()
        ]
        Task {
            do {
                let got = try await store.voiceApi.userDataGetKeys(["aiju_quick_jobs"])
                let data = (got["data"] as? [String: Any]) ?? [:]
                var quick: [String: Any] = [:]
                if let raw = data["aiju_quick_jobs"] as? String,
                   let bytes = raw.data(using: .utf8),
                   let obj = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] {
                    quick = obj
                }
                var edits = (quick["edit"] as? [[String: Any]]) ?? []
                edits.insert(job, at: 0)
                quick["edit"] = Array(edits.prefix(100))
                if let encoded = try? JSONSerialization.data(withJSONObject: quick),
                   let text = String(data: encoded, encoding: .utf8) {
                    _ = try? await store.voiceApi.userDataSave(data: ["aiju_quick_jobs": text])
                }
            } catch {}
        }
    }
    private func startRepair() {
        guard store.isLoggedIn, !repairing, !uploading, !videoUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let url = videoUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard url.hasPrefix("http://") || url.hasPrefix("https://") || url.hasPrefix("/mj/files/") else {
            store.showToast("视频地址需要 http/https 或 /mj/files/ 直链")
            return
        }
        if url.contains("/aiju/studio/") {
            store.showToast("这是项目网页地址，不是视频直链；请复制 .mp4 或 /mj/files/ 地址")
            return
        }
        step = 2
        done = false
        repairing = true
        progress = 0
        resultUrl = ""
        errorMsg = ""
        jobStatus = "正在提交 AI MediaKit 修复任务…"
        var payload: [String: Any] = [
            "task": "videorepair",
            "video_url": url,
            "resolution": resCode(),
            "tool_version": verCode()
        ]
        if frameRate.hasPrefix("30") { payload["fps"] = 30 }
        else if frameRate.hasPrefix("60") { payload["fps"] = 60 }
        Task { @MainActor in
            do {
                let jid = try await store.voiceApi.promoStart(payload: payload)
                var fails = 0
                while !Task.isCancelled && repairing {
                    try? await Task.sleep(nanoseconds: 1_800_000_000)
                    do {
                        let st = try await store.voiceApi.promoStatus(jobId: jid)
                        fails = 0
                        let status = (st["status"] as? String) ?? ""
                        if status == "done" {
                            let r = (st["result"] as? [String: Any]) ?? [:]
                            let d = (r["data"] as? [String: Any]) ?? r
                            let out = (d["video_url"] as? String) ?? ""
                            if out.isEmpty {
                                errorMsg = "修复失败：没有返回视频地址"
                                repairing = false
                                jobStatus = ""
                                return
                            }
                            resultUrl = store.voiceApi.resolveUrl(out)
                            progress = 100
                            repairing = false
                            done = true
                            step = 3
                            jobStatus = "修复完成，已自动保存到「项目管理」"
                            store.showToast("视频修复完成，已自动保存到项目管理")
                            saveRepairCloud(d, sourceUrl: url, jid: jid)
                            return
                        }
                        if status == "failed" {
                            let msg = (st["error"] as? String) ?? (st["message"] as? String) ?? "AI MediaKit 处理失败"
                            errorMsg = "修复失败：\(msg)"
                            repairing = false
                            jobStatus = ""
                            return
                        }
                        progress = min(90, progress + 6)
                        jobStatus = "正在修复画质…（云端排队超过 45 秒会自动改用服务器本地增强）"
                    } catch {
                        fails += 1
                        if fails >= 8 {
                            errorMsg = "第三方状态查询失败，请重新提交"
                            repairing = false
                            jobStatus = ""
                            return
                        }
                    }
                }
            } catch {
                errorMsg = "修复失败：" + ((error as? VoiceApiError)?.message ?? error.localizedDescription)
                repairing = false
                jobStatus = ""
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                StudioFlowHeaderView(
                    steps: ["选择视频", "修复设置", "开始修复", "成片"],
                    activeStep: step,
                    statusText: (videoLabel.isEmpty && videoUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ? "待上传视频" : "已准备视频",
                    onNewProject: onNewProject,
                    onStepClick: { step = $0 }
                )

                if !store.isLoggedIn {
                    FeatureGuestBannerView(onShowLogin: onShowLogin)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("视频修复")
                        .font(.system(size: 24, weight: .heavy))
                    Text("火山引擎 AI MediaKit · 画质增强 / 智能超分 / 插帧 / 老片修复")
                        .font(.system(size: 12))
                        .foregroundColor(AijuTheme.textSecondary)
                    Text("AI 画质修复")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(AijuTheme.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AijuTheme.primarySoft)
                        .clipShape(Capsule())
                        .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                InfoNoteCardView(text: "按次扣 1 积分（成本价），失败自动退。支持公网视频 URL 或直接上传本地视频；云端排队超过 45 秒会自动改用服务器本地增强出片；修复成功后自动保存到「项目管理」；任务号和参数保存到账号云端，刷新后可恢复。")

                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text("修复设置")
                            .font(.system(size: 17, weight: .bold))
                        Spacer()
                        Text("按量计费")
                            .font(.system(size: 10))
                            .foregroundColor(AijuTheme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(AijuTheme.surfaceVariant.opacity(0.7))
                            .clipShape(Capsule())
                    }
                    Text("视频地址")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    AijuTextField(title: "https://...mp4 或 /mj/files/...", text: $videoUrl)
                        .disabled(!store.isLoggedIn || repairing || uploading)
                    Button(uploading ? videoLabel : "上传本地视频") {
                        if !store.isLoggedIn { onShowLogin(); return }
                        showPicker = true
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AijuTheme.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(AijuTheme.line.opacity(0.8), lineWidth: 1))
                    .buttonStyle(.plain)
                    .disabled(!store.isLoggedIn || repairing || uploading)
                    if !videoLabel.isEmpty && !uploading {
                        Text("已选：\(videoLabel)")
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.textSecondary)
                    }
                    Text("输出分辨率")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    PickerBoxView(
                        selectedValue: resolution,
                        options: ["720P（快速）", "1080P（推荐）", "2K", "4K（最清晰，按量更贵）"].map { PickerOption(value: $0, label: $0) },
                        onSelect: { resolution = $0 }
                    )
                    .disabled(!store.isLoggedIn || repairing)
                    Text("修复版本")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    PickerBoxView(
                        selectedValue: version,
                        options: ["标准版（10+ 算法，速度快）", "专业版（30+ 算法，影视级）", "大模型版（补细节，适合老片/AIGC）"].map { PickerOption(value: $0, label: $0) },
                        onSelect: { version = $0 }
                    )
                    .disabled(!store.isLoggedIn || repairing)
                    Text("帧率")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    PickerBoxView(
                        selectedValue: frameRate,
                        options: ["保持原帧率", "30 FPS（自动插帧）", "60 FPS（自动插帧）"].map { PickerOption(value: $0, label: $0) },
                        onSelect: { frameRate = $0 }
                    )
                    .disabled(!store.isLoggedIn || repairing)
                    Button(repairing ? "修复中…" : "开始修复") {
                        startRepair()
                    }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(!store.isLoggedIn || repairing || uploading || videoUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .opacity(store.isLoggedIn && !repairing && !uploading && !videoUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 1 : 0.45)
                    Text(jobStatus.isEmpty ? (videoUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "支持公网 http/https，也支持站内 /mj/files/ 地址。" : jobStatus) : jobStatus)
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                    if !errorMsg.isEmpty {
                        Text(errorMsg).font(.system(size: 11)).foregroundColor(Color(hex: "B42318"))
                    }
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 18)

                if repairing || done {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(repairing ? "正在修复" : "修复完成")
                            .font(.system(size: 15, weight: .bold))
                        if repairing {
                            ProgressView(value: Double(progress), total: 100)
                                .tint(AijuTheme.primary)
                            Text("已完成 \(progress)%")
                                .font(.system(size: 11))
                                .foregroundColor(AijuTheme.textSecondary)
                        }
                        if done && !resultUrl.isEmpty {
                            DemoVideoPlayerView(urlString: resultUrl)
                            HStack(spacing: 8) {
                                Button("打开/下载修复后视频") { openURL(resultUrl) }
                                    .buttonStyle(AijuPrimaryButtonStyle())
                                Button("复制地址") {
                                    UIPasteboard.general.string = resultUrl
                                    store.showToast("视频地址已复制")
                                }
                                .buttonStyle(AijuOutlineButtonStyle())
                            }
                            Text("已自动保存到「项目管理」。")
                                .font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                        }
                    }
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .aijuCard(radius: 16)
                }
            }
            .padding(12)
        }
        .background(AijuTheme.bg)
        .fileImporter(isPresented: $showPicker, allowedContentTypes: [.movie], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                store.showToast("读取本地视频失败")
                return
            }
            uploading = true
            videoLabel = "上传中 0%"
            Task { @MainActor in
                do {
                    let r = try await store.voiceApi.uploadMedia(data: data, name: url.lastPathComponent, mime: "video/mp4") { p in
                        Task { @MainActor in videoLabel = "上传中 \(min(99, p))%" }
                    }
                    videoUrl = store.voiceApi.resolveUrl(r.url)
                    videoLabel = url.lastPathComponent
                    store.showToast("视频已上传，可以开始修复")
                } catch {
                    store.showToast("上传失败：" + ((error as? VoiceApiError)?.message ?? error.localizedDescription))
                }
                uploading = false
                if uploading == false && videoUrl.isEmpty { videoLabel = "" }
            }
        }
    }
}

struct SmartEditFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void

    @State private var step = 0
    @State private var trimMode = "视频拼接（多个片段合成一条）"
    @State private var urlText = ""
    @State private var uploadedCount = 0
    @State private var generating = false
    @State private var resultLines: [String]? = nil

    private func startEdit() {
        guard store.isLoggedIn, !generating, !urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || uploadedCount > 0 else { return }
        step = 2
        generating = true
        resultLines = nil
        let mode = trimMode
        let raw = urlText
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 900_000_000)
            let sources = raw.components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let finalSources = sources.isEmpty ? ["示例片段 1", "示例片段 2", "示例片段 3"] : sources
            if mode.hasPrefix("视频裁剪") {
                resultLines = [
                    "裁剪区间：00:00 - 00:15  保留片段（本地演示）",
                    "输入片段：\(finalSources.first ?? "")",
                    "输出：裁剪完成，时长 15 秒"
                ]
            } else {
                var cursor = 0
                var lines: [String] = []
                for (index, name) in finalSources.enumerated() {
                    let start = cursor
                    cursor += 5
                    lines.append(String(format: "%d. %02d:%02d - %02d:%02d  %@", index + 1, start / 60, start % 60, cursor / 60, cursor % 60, name))
                }
                lines.append("拼接完成：共 \(finalSources.count) 个片段（本地演示）")
                resultLines = lines
            }
            generating = false
            step = 3
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                StudioFlowHeaderView(
                    steps: ["选择视频", "剪辑设置", "开始剪辑", "成片"],
                    activeStep: step,
                    statusText: (uploadedCount == 0 && urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ? "待上传视频" : "已准备 \(max(uploadedCount, urlText.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count)) 个视频",
                    onNewProject: onNewProject,
                    onStepClick: { step = $0 }
                )

                if !store.isLoggedIn {
                    FeatureGuestBannerView(onShowLogin: onShowLogin)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("视频剪辑")
                        .font(.system(size: 24, weight: .heavy))
                    Text("服务器本地极速拼接 / 裁剪 / 导出 · 火山 AI MediaKit 兜底")
                        .font(.system(size: 12))
                        .foregroundColor(AijuTheme.textSecondary)
                    Text("本地剪辑")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(AijuTheme.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AijuTheme.primarySoft)
                        .clipShape(Capsule())
                        .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                InfoNoteCardView(text: "按次生成（本地演示不扣积分）。在 App 内完成拼接或裁剪时间线生成，结果保存在当前页面；不跳转网页。")

                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text("剪辑设置")
                            .font(.system(size: 17, weight: .bold))
                        Spacer()
                        Text("按量计费")
                            .font(.system(size: 10))
                            .foregroundColor(AijuTheme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(AijuTheme.surfaceVariant.opacity(0.7))
                            .clipShape(Capsule())
                    }
                    Text("剪辑方式")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    PickerBoxView(
                        selectedValue: trimMode,
                        options: ["视频拼接（多个片段合成一条）", "视频裁剪（截取指定时间段）"].map { PickerOption(value: $0, label: $0) },
                        onSelect: { trimMode = $0 }
                    )
                    .disabled(!store.isLoggedIn || generating)

                    Button("上传本地视频") {
                        guard store.isLoggedIn, !generating else { return }
                        uploadedCount = 2
                        urlText = "clip_1.mp4\nclip_2.mp4"
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(AijuTheme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .buttonStyle(.plain)
                    .disabled(!store.isLoggedIn || generating)
                    .opacity(store.isLoggedIn && !generating ? 1 : 0.45)

                    Text("拼接可多选，裁剪取第一个；上传后自动填入视频地址" + (uploadedCount > 0 ? "（已选 \(uploadedCount) 个）" : ""))
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                    Text("视频 URL（每行一个，2–100 个）")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    AijuTextEditor(text: $urlText, placeholder: "https://...mp4 或 /mj/files/...", minHeight: 86)
                        .disabled(!store.isLoggedIn || generating)
                    Button("上传本地视频") {
                        guard store.isLoggedIn, !generating else { return }
                        uploadedCount += 1
                        let name = "clip_\(uploadedCount).mp4"
                        urlText = urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? name : urlText + "\n" + name
                    }
                    .buttonStyle(AijuOutlineButtonStyle())
                    .disabled(!store.isLoggedIn || generating)
                    .opacity(store.isLoggedIn && !generating ? 1 : 0.45)
                    Text("可一次选多个视频，按选择顺序追加到列表")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                    Text("片段分辨率/帧率不一致时，会自动按第一个片段缩放（本地剪辑与云端兜底同样适用）。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                    Button(generating ? "正在剪辑…" : "开始剪辑") {
                        startEdit()
                    }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(!store.isLoggedIn || generating || (urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && uploadedCount == 0))
                    .opacity(store.isLoggedIn && !generating && (!urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || uploadedCount > 0) ? 1 : 0.45)
                    Text("本地演示不扣积分；支持公网 http/https，也支持站内 /mj/files/ 地址。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 18)

                if let lines = resultLines {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("成片 · 剪辑完成（本地演示）")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(AijuTheme.green)
                        ForEach(lines.indices, id: \.self) { lineIndex in
                            let line = lines[lineIndex]
                            Text(line)
                                .font(.system(size: 12))
                                .foregroundColor(AijuTheme.text)
                        }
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

struct DigitalHumanFeatureView: View {
    @EnvironmentObject var store: StudioStore
    let onBack: () -> Void
    let onNewProject: () -> Void
    let onShowLogin: () -> Void

    @State private var step = 0
    @State private var script = ""
    @State private var category = "带货口播"
    @State private var avatar = "小雅"
    @State private var voice = "晓伊 · 活泼女声（推荐）"
    @State private var aspect = "9:16 竖屏 · 720×1280"
    @State private var generating = false
    @State private var result: String? = nil
    @State private var speaking = false
    @State private var spoken = 0

    private let avatars: [(String, String, String, String, Color)] = [
        ("小雅", "温柔女主播", "默认御用女主播，亲和自然、适合日常聊天和带货", "👩", Color(hex: "E8B7A8")),
        ("小语", "长发甜妹", "活泼甜美的口播风格，适合种草和互动", "👧", Color(hex: "E6D3C4")),
        ("阿哲", "斯文眼镜男主播", "沉稳专业的讲解风格，适合知识与测评", "👨‍💼", Color(hex: "B7C7D8"))
    ]

    private var selectedAvatar: (String, String, String, String, Color) {
        avatars.first(where: { $0.0 == avatar }) ?? avatars[0]
    }

    private func generateDigitalHuman() {
        guard store.isLoggedIn, !generating, !script.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        step = 2
        generating = true
        result = nil
        speaking = false
        spoken = 0
        let currentAvatar = selectedAvatar
        let currentVoice = voice
        let currentAspect = aspect
        let currentScript = script
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            result = "人像：\(currentAvatar.0) · \(currentAvatar.1)\n音色：\(currentVoice)\n比例：\(currentAspect)\n文案字数：\(currentScript.trimmingCharacters(in: .whitespacesAndNewlines).count) 字"
            generating = false
            step = 3
        }
    }

    private func toggleSpeak() {
        if speaking {
            speaking = false
            return
        }
        speaking = true
        spoken = 0
        Task { @MainActor in
            while spoken < 6 && speaking {
                try? await Task.sleep(nanoseconds: 400_000_000)
                spoken = min(6, spoken + 1)
            }
            speaking = false
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                StudioFlowHeaderView(
                    steps: ["填写文案", "选择形象", "生成视频", "成片"],
                    activeStep: step,
                    statusText: step == 3 ? "已成片" : (script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "待填写文案" : "已填写文案"),
                    onNewProject: onNewProject,
                    onStepClick: { step = $0 }
                )

                if !store.isLoggedIn {
                    FeatureGuestBannerView(onShowLogin: onShowLogin)
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("DIGITAL HUMAN VIDEO")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(AijuTheme.text)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(AijuTheme.surfaceVariant.opacity(0.7))
                            .clipShape(Capsule())
                        Spacer()
                        Text("AI 数字人")
                            .font(.system(size: 10))
                            .foregroundColor(AijuTheme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(AijuTheme.surfaceVariant.opacity(0.7))
                            .clipShape(Capsule())
                    }
                    Text("数字人口播成片")
                        .font(.system(size: 21, weight: .heavy))
                    Text("数字人形象")
                        .font(.system(size: 14, weight: .bold))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(avatars.indices, id: \.self) { avatarIndex in
                                let item = avatars[avatarIndex]
                                let selected = avatar == item.0
                                Button {
                                    avatar = item.0
                                } label: {
                                    VStack(spacing: 0) {
                                        ZStack {
                                            item.4
                                            Text(item.3)
                                                .font(.system(size: 42))
                                        }
                                        .frame(width: 112, height: 106)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.0)
                                                .font(.system(size: 13, weight: .bold))
                                                .foregroundColor(AijuTheme.text)
                                            Text(item.1)
                                                .font(.system(size: 10))
                                                .foregroundColor(AijuTheme.textSecondary)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 7)
                                        .background(AijuTheme.surface)
                                    }
                                    .frame(width: 112)
                                    .background(selected ? Color(hex: "FFF0F4") : AijuTheme.surface)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .stroke(selected ? Color(hex: "E8899F") : AijuTheme.line.opacity(0.6), lineWidth: 1)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    Text("\(selectedAvatar.1) · \(selectedAvatar.2)")
                        .font(.system(size: 10))
                        .foregroundColor(AijuTheme.textSecondary)

                    Text("口播文案")
                        .font(.system(size: 14, weight: .bold))
                    HStack(spacing: 7) {
                        ForEach(["带货口播", "知识分享", "直播预告"], id: \.self) { item in
                            ChoiceChipView(label: item, selected: category == item, horizontalPadding: 10) {
                                category = item
                                switch item {
                                case "知识分享":
                                    script = String("今天用一分钟，讲清楚一个让人停不下来的短剧结构……".prefix(600))
                                case "直播预告":
                                    script = String("今晚八点直播间见，给大家准备了三部高能短剧……".prefix(600))
                                default:
                                    script = String("大家好，欢迎来到直播间！今天给大家推荐一款超好用的好物……".prefix(600))
                                }
                            }
                        }
                        Spacer()
                        Text("\(script.count) / 600")
                            .font(.system(size: 11))
                            .foregroundColor(AijuTheme.textSecondary)
                    }
                    AijuTextEditor(
                        text: Binding(
                            get: { script },
                            set: { newValue in script = String(newValue.prefix(600)) }
                        ),
                        placeholder: "请输入口播文案（1–600 字）...\n例如：大家好，欢迎来到直播间！今天给大家推荐一款超好用的好物……",
                        minHeight: 110
                    )
                    .disabled(!store.isLoggedIn || generating)

                    Text("主播音色")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    PickerBoxView(
                        selectedValue: voice,
                        options: ["晓伊 · 活泼女声（推荐）", "晓晓 · 温柔女声", "云希 · 阳光男声", "云扬 · 专业男声", "云健 · 沉稳男声", "云夏 · 少年男声"].map { PickerOption(value: $0, label: $0) },
                        onSelect: { voice = $0 }
                    )
                    .disabled(!store.isLoggedIn || generating)
                    Text("画面比例")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.textSecondary)
                    PickerBoxView(
                        selectedValue: aspect,
                        options: ["9:16 竖屏 · 720×1280", "16:9 横屏 · 1280×720", "3:4 原始 · 576×768"].map { PickerOption(value: $0, label: $0) },
                        onSelect: { aspect = $0 }
                    )
                    .disabled(!store.isLoggedIn || generating)
                    Button(generating ? "正在生成口播视频…" : "生成口播视频") {
                        generateDigitalHuman()
                    }
                    .buttonStyle(AijuPrimaryButtonStyle())
                    .disabled(!store.isLoggedIn || generating || script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .opacity(store.isLoggedIn && !generating && !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 1 : 0.45)
                    Text("文案支持 1–600 字。App 内本地演示生成，不产生真实算力费用；成片可直接在页面内预览。")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 18)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("RESULT")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(AijuTheme.surfaceVariant.opacity(0.7))
                            .clipShape(Capsule())
                        Spacer()
                        Text("MP4 · 可直接下载")
                            .font(.system(size: 10))
                            .foregroundColor(AijuTheme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(AijuTheme.surfaceVariant.opacity(0.7))
                            .clipShape(Capsule())
                    }
                    Text("成片预览")
                        .font(.system(size: 15, weight: .heavy))
                    if let result = result {
                        VStack(alignment: .leading, spacing: 9) {
                            HStack(spacing: 9) {
                                Text(String(avatar.prefix(1)))
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(Color(hex: "7A2308"))
                                    .frame(width: 42, height: 42)
                                    .background(AijuTheme.primarySoft)
                                    .clipShape(Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(avatar) · \(selectedAvatar.1)")
                                        .font(.system(size: 14, weight: .bold))
                                    Text(result)
                                        .font(.system(size: 10))
                                        .foregroundColor(AijuTheme.textSecondary)
                                }
                                Spacer()
                            }
                            Text("口播稿：\(script.trimmingCharacters(in: .whitespacesAndNewlines))")
                                .font(.system(size: 12))
                                .foregroundColor(AijuTheme.text)
                            ProgressView(value: Double(spoken), total: 6)
                                .tint(AijuTheme.primary)
                            HStack {
                                Text(speaking ? "口播预演中…" : "成片已生成（本地演示）")
                                    .font(.system(size: 11))
                                    .foregroundColor(AijuTheme.textSecondary)
                                Spacer()
                                Button(speaking ? "暂停" : "播放口播") {
                                    toggleSpeak()
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(AijuTheme.text)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(AijuTheme.line.opacity(0.8), lineWidth: 1))
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(12)
                        .background(AijuTheme.surfaceVariant.opacity(0.35))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else {
                        VStack(spacing: 5) {
                            Text("还没有生成视频")
                                .font(.system(size: 14, weight: .bold))
                            Text("在左侧输入文案，选择音色和画面比例，点击「生成口播视频」即可生成带口型同步的数字人短视频。")
                                .font(.system(size: 11))
                                .foregroundColor(AijuTheme.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity)
                        .background(AijuTheme.surfaceVariant.opacity(0.35))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    Text("历史生成")
                        .font(.system(size: 14, weight: .bold))
                    Text(result == nil ? "还没有生成记录" : "已生成 1 条本地记录")
                        .font(.system(size: 11))
                        .foregroundColor(AijuTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(14)
                        .background(AijuTheme.surfaceVariant.opacity(0.35))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .aijuCard(radius: 18)
            }
            .padding(12)
        }
        .background(AijuTheme.bg)
    }
}
