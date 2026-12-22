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
    let stage: String             // genre / bible / outline
    let title: String
    let question: String
    let options: [DirectorChoiceOption]
    let recommended: Int
    let reason: String
}
