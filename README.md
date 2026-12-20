# 爱剧AI 原生工作台 iOS（SwiftUI）

与 Android 原生版 v1.9.0 对应的 iOS 原生 SwiftUI 工程：纯原生界面，不使用 WebView，不调用 ainiseo.com 私有接口，本地数据保存在设备 Documents 目录。

## 当前已实现

- 顶部导航：`爱剧AI`、版本标签、首页 / 会员充值 / 开户代理 / 我的账号、AI翻唱工坊 / AI直播工坊 / AI视频工坊 / 项目管理
- 首页：
  - 当前项目下拉菜单（切换 / 新建 / 项目管理）
  - 保存 / 剧本检查 / 删除
  - 四步标签：1. 剧本 / 2. 角色 / 3. 分镜 / 4. 视频 + 新建 / 上传剧本
  - 创作对话：导演 Agent 开场白、流式消息、重来、风格（13 种）、单集时长（45–270 秒）、AI 灵感提示自动轮播 / 换一批 / 点击填入
  - 创作台：方案 / 文稿切换；「从文稿生成分镜」；分段剧本编辑、+片段、导出 TXT
  - 角色、分镜、视频 Tab（本地 CRUD、从剧本生成角色/分镜、视频本地演示）
- 顶部功能页（全部 App 内原生实现，不跳转网页）：
  - 项目管理
  - 会员充值（本地体验会员）
  - 开户代理（本地登记）
  - AI翻唱工坊：录制音色样本 / 曲库选择 / 类型（说话对白、清唱、保留音高）/ 执行方式 / 生成 AI 翻唱
  - AI直播工坊：GPU 直播引擎、LIVE PREVIEW、指标、直播剧本
  - AI视频工坊：
    - AI 短视频生成 → App 视频 Tab
    - 图生视频：图片节点 / 文本节点 / 视频节点 / 成片
    - 商家带货视频：商品素材、原图锁定、真人图、商品信息、平台、ClipForge 风格、AI 识别商品、3 秒钩子、卖点分镜 / 生成视频 / 成片
    - 动作复刻：①参考视频 ②角色参考图（必填） ③复刻要求
    - 画质修复：视频地址、上传本地视频、输出分辨率、修复版本、帧率、开始修复
    - 智能剪辑：剪辑方式（拼接/裁剪）、视频 URL、上传本地视频、开始剪辑、时间线
    - 数字人口播：小雅 / 小语 / 阿哲、口播文案、主播音色、画面比例、生成口播视频、RESULT 成片预览 / 历史生成

> 生成逻辑目前为客户端本地演示/占位实现，不依赖真实后端；接入自己的后端时替换 `StudioStore` 中的本地生成方法即可。

## 工程结构

```text
AijuNativeStudioIOS/
├── project.yml                       # XcodeGen 工程描述
├── generate_xcodeproj.sh             # macOS 一键生成 Xcode 工程
└── AijuNativeStudioIOS/
    ├── App/AijuNativeStudioIOSApp.swift
    ├── Models/
    │   ├── Models.swift
    │   ├── PromptLibrary.swift
    │   └── ScriptAnalyzer.swift
    ├── Store/StudioStore.swift
    ├── Theme/Theme.swift
    ├── Views/
    │   ├── ContentView.swift
    │   ├── HomeViews.swift
    │   ├── FeaturePages.swift
    │   └── FeaturePages2.swift
    └── Resources/Assets.xcassets
```

## 在 macOS 上编译

环境要求：
- macOS 13+
- Xcode 15+
- XcodeGen（`brew install xcodegen`）

步骤：

```bash
cd AijuNativeStudioIOS
chmod +x generate_xcodeproj.sh
./generate_xcodeproj.sh
```

或者直接手动在 Xcode 新建 iOS App 工程，把 `AijuNativeStudioIOS/` 下所有 Swift 文件与 `Assets.xcassets` 拖入工程。

命令行编译（模拟器）：

```bash
xcodebuild -project AijuNativeStudioIOS.xcodeproj \
  -scheme AijuNativeStudioIOS \
  -sdk iphonesimulator \
  -configuration Debug \
  build
```

真机安装 / 导出 IPA 需要：
1. 在 Xcode 的 Signing & Capabilities 选择自己的 Apple Developer Team
2. 设置唯一 Bundle Identifier（默认 `com.aiju.studio.ios`）
3. 连接 iPhone 运行，或 Product → Archive 导出 IPA / 上传 TestFlight

> 当前 ZCode 运行环境为 Windows，没有 Xcode / iOS SDK，无法在本机直接编译和签名 IPA。源码已按原生 SwiftUI 工程准备完成，需要在 macOS + Xcode 上执行签名打包。

## 参考说明

仅参考以下公开 GitHub 项目的业务分层思路，未复制其源码，也未复制 ainiseo.com 的页面样式/私有接口：

- AID-Studio：`https://github.com/gzxx-2025/aid-studio`
- GeekReel：`https://github.com/geekhome-lab/geekreel`
- SelfCanvas：`https://github.com/xiaochendeep/selfcanvas`
- AI-Short-Drama-Studio：`https://github.com/JerrIsTheBesta/AI-Short-Drama-Studio`
