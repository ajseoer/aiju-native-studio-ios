import Foundation

struct ScriptSegment: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var startSec: Int
    var endSec: Int
    var content: String
}

struct CharacterProfile: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var persona: String
    var appearance: String
    var imageUrl: String = ""
    var imagePath: String = ""
    var imageName: String = ""
    var imageSource: String = ""
    var fixed: Bool = false
    var imageLook: String = ""

    init(
        name: String,
        persona: String,
        appearance: String,
        imageUrl: String = "",
        imagePath: String = "",
        imageName: String = "",
        imageSource: String = "",
        fixed: Bool = false,
        imageLook: String = ""
    ) {
        self.name = name
        self.persona = persona
        self.appearance = appearance
        self.imageUrl = imageUrl
        self.imagePath = imagePath
        self.imageName = imageName
        self.imageSource = imageSource
        self.fixed = fixed
        self.imageLook = imageLook
    }

    enum CodingKeys: String, CodingKey {
        case id, name, persona, appearance
        case imageUrl, imagePath, imageName, imageSource, fixed, imageLook
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        persona = try c.decodeIfPresent(String.self, forKey: .persona) ?? ""
        appearance = try c.decodeIfPresent(String.self, forKey: .appearance) ?? ""
        imageUrl = try c.decodeIfPresent(String.self, forKey: .imageUrl) ?? ""
        imagePath = try c.decodeIfPresent(String.self, forKey: .imagePath) ?? ""
        imageName = try c.decodeIfPresent(String.self, forKey: .imageName) ?? ""
        imageSource = try c.decodeIfPresent(String.self, forKey: .imageSource) ?? ""
        fixed = try c.decodeIfPresent(Bool.self, forKey: .fixed) ?? false
        imageLook = try c.decodeIfPresent(String.self, forKey: .imageLook) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(persona, forKey: .persona)
        try c.encode(appearance, forKey: .appearance)
        try c.encode(imageUrl, forKey: .imageUrl)
        try c.encode(imagePath, forKey: .imagePath)
        try c.encode(imageName, forKey: .imageName)
        try c.encode(imageSource, forKey: .imageSource)
        try c.encode(fixed, forKey: .fixed)
        try c.encode(imageLook, forKey: .imageLook)
    }
}

struct StoryboardShot: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var durationSec: Int
    var sceneDescription: String
    var visualDescription: String
}

struct ScriptEpisode: Identifiable, Codable, Equatable {
    var id: String
    var no: Int
    var title: String
    var content: String
    var updated: Int64
    var words: Int { content.count }

    enum CodingKeys: String, CodingKey {
        case id, no, title, content, updated
    }
}

struct EpisodeSettings: Codable, Equatable {
    var genre: String = "都市短剧"
    var ratio: String = "9:16"
    var density: String = "standard"
    var minSeconds: Int = 2
    var keepDialogue: Bool = true

    enum CodingKeys: String, CodingKey {
        case genre, ratio, density
        case minSeconds = "min_seconds"
        case keepDialogue = "keep_dialogue"
    }
}

struct StudioProject: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var isDemo: Bool
    var updatedAt: Date
    var segments: [ScriptSegment]
    var characters: [CharacterProfile]
    var shots: [StoryboardShot]
    var document: String
    var episodes: [ScriptEpisode]
    var currentEpisodeId: String
    var sbOptions: EpisodeSettings
    var style: String
    var total: Int

    init(
        id: String,
        name: String,
        isDemo: Bool,
        updatedAt: Date,
        segments: [ScriptSegment],
        characters: [CharacterProfile],
        shots: [StoryboardShot],
        document: String = "",
        episodes: [ScriptEpisode] = [],
        currentEpisodeId: String = "",
        sbOptions: EpisodeSettings = EpisodeSettings(),
        style: String = PromptLibrary.defaultStyle,
        total: Int = PromptLibrary.defaultTotalSeconds
    ) {
        self.id = id
        self.name = name
        self.isDemo = isDemo
        self.updatedAt = updatedAt
        self.segments = segments
        self.characters = characters
        self.shots = shots
        self.document = document
        self.episodes = episodes
        self.currentEpisodeId = currentEpisodeId
        self.sbOptions = sbOptions
        self.style = style
        self.total = total
    }

    enum CodingKeys: String, CodingKey {
        case id, name, isDemo, updatedAt, segments, characters, shots
        case document, episodes, currentEpisodeId, sbOptions, style, total
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        isDemo = try c.decodeIfPresent(Bool.self, forKey: .isDemo) ?? false
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        let decodedSegments = try c.decodeIfPresent([ScriptSegment].self, forKey: .segments) ?? []
        segments = decodedSegments
        characters = try c.decodeIfPresent([CharacterProfile].self, forKey: .characters) ?? []
        shots = try c.decodeIfPresent([StoryboardShot].self, forKey: .shots) ?? []
        let decodedDoc = try c.decodeIfPresent(String.self, forKey: .document) ?? ""
        let fallbackDoc = decodedSegments.sorted(by: { $0.startSec < $1.startSec }).map { $0.content }.joined(separator: "\n\n")
        document = decodedDoc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? fallbackDoc : decodedDoc
        var decodedEps = try c.decodeIfPresent([ScriptEpisode].self, forKey: .episodes) ?? []
        if decodedEps.isEmpty {
            let ms = Int64((updatedAt.timeIntervalSince1970 * 1000).rounded())
            decodedEps = [ScriptEpisode(id: "ep_\(id)", no: 1, title: "第1集", content: document, updated: ms)]
        }
        episodes = decodedEps.sorted(by: { $0.no < $1.no })
        let decodedCur = try c.decodeIfPresent(String.self, forKey: .currentEpisodeId) ?? ""
        currentEpisodeId = episodes.contains(where: { $0.id == decodedCur }) ? decodedCur : (episodes.first?.id ?? "")
        sbOptions = try c.decodeIfPresent(EpisodeSettings.self, forKey: .sbOptions) ?? EpisodeSettings()
        style = try c.decodeIfPresent(String.self, forKey: .style) ?? PromptLibrary.defaultStyle
        total = try c.decodeIfPresent(Int.self, forKey: .total) ?? PromptLibrary.defaultTotalSeconds
    }
}

struct AgentMessage: Identifiable, Equatable {
    var id: UUID = UUID()
    var role: String
    var content: String
    var streaming: Bool = false
    var fileTitle: String? = nil
    var fileMeta: String? = nil
    var fileOpen: Bool = false
    var fileActions: Bool = false
}

struct PickerOption: Identifiable {
    var value: String
    var label: String
    var id: String { value }
}

enum StudioTab: Int, CaseIterable, Identifiable {
    case script = 0
    case characters = 1
    case storyboard = 2
    case video = 3

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .script: return "剧本"
        case .characters: return "角色"
        case .storyboard: return "分镜"
        case .video: return "视频"
        }
    }
    var numberedTitle: String { "\(rawValue + 1). \(title)" }
}

enum DemoData {
    static let projectID = "demo-main-table-third-row"
    static let projectName = "主桌第三排（示例）"

    static func demoProject() -> StudioProject {
        StudioProject(
            id: projectID,
            name: projectName,
            isDemo: true,
            updatedAt: Date(),
            segments: [
                ScriptSegment(
                    startSec: 0,
                    endSec: 45,
                    content: "婚礼宴会厅。林晚站在花门下，苏蔓挽着陈屿走上红毯。苏蔓：晚晚，别等了，他今天娶的是我。林晚捡起捧花，抬眼看向主桌。"
                )
            ],
            characters: [
                CharacterProfile(name: "林晚", persona: "被抢婚的新娘，主桌第三排的关键人物", appearance: "站在花门下，手持捧花"),
                CharacterProfile(name: "苏蔓", persona: "挽着陈屿走上红毯的女人", appearance: "红毯上挽着陈屿"),
                CharacterProfile(name: "陈屿", persona: "婚礼男主角", appearance: "婚礼礼服，与苏蔓同行")
            ],
            shots: [
                StoryboardShot(durationSec: 45, sceneDescription: "婚礼现场", visualDescription: "婚礼现场，林晚被抢婚，抬眼看向主桌。"),
                StoryboardShot(durationSec: 45, sceneDescription: "走廊监控 / 婚礼大屏", visualDescription: "大屏切到走廊监控，苏蔓脸色僵住。"),
                StoryboardShot(durationSec: 45, sceneDescription: "婚礼宴会厅主桌", visualDescription: "林晚拿出收购文件，当众反杀。")
            ]
        )
    }
}
