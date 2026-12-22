import Foundation

/// 与网页端导演面板一致的结构化选项（生成样式 / 核心设定 / 分集大纲）。
struct DirectorChoiceOption: Identifiable {
    let id = UUID()
    let index: Int
    let title: String
    var fields: [[String]] = []   // [label, value]
    var raw: String = ""
    var outline: String = ""
    var json: [String: Any]? = nil
}

struct DirectorChoiceState {
    let stage: String             // genre / market / audience / lead / bible / outline / write_confirm / episode_next
    let title: String
    let question: String
    let options: [DirectorChoiceOption]
    let recommended: Int
    let reason: String
    var episodeNo: Int = 1
}

/// 网页端导演控制台顶部的 5 步进度（定基调 → 核心设定选项 → 分集大纲选项 → 写第N集 → 交付）。
struct DirectorTimelineStep: Identifiable {
    let id = UUID()
    let label: String
    var done: Bool = false
    var running: Bool = false
}

/// 已生成的分集（顶部「共 N 集 / 第N集」分集条、继续写下一集）。
struct DirectorEpisode: Identifiable, Equatable {
    var id: Int { no }
    let no: Int
    let text: String
}

/// 网页端导演任务进度条（进行中/成功/失败/停止 + 重试）。
struct DirectorTaskState: Equatable {
    var visible: Bool = false
    var status: String = "idle" // running / success / fail / stopped
    var title: String = ""
    var message: String = ""
    var elapsedSec: Int = 0
    var progress: Double = 0.08
    var canRetry: Bool = false
}

/// 网页端 AI 灵感提示（director_prompts 实时生成）。
struct DirectorIdeaPromptsState {
    var prompts: [String] = []
    var loading: Bool = false
    var notice: String = ""
    var style: String = ""
}
