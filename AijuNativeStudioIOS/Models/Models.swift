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
}

struct StoryboardShot: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var durationSec: Int
    var sceneDescription: String
    var visualDescription: String
}

struct StudioProject: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var isDemo: Bool
    var updatedAt: Date
    var segments: [ScriptSegment]
    var characters: [CharacterProfile]
    var shots: [StoryboardShot]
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
