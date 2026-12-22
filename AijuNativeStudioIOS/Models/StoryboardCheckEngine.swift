import Foundation

/// 对齐安卓 StoryboardCheckEngine 的本地分镜检查器。
enum StoryboardCheckEngine {
    private static let speakerDialogueRegex = try! NSRegularExpression(pattern: "([\u{4E00}-\u{9FA5}A-Za-z0-9·]{1,10})\\s*[：:]\\s*<d>([\\s\\S]*?)</d>")
    private static let forbiddenRegex = try! NSRegularExpression(pattern: "同框|同时摄入|。；")

    static func check(_ shots: [StoryboardShot]) -> [String] {
        if shots.isEmpty { return ["当前还没有分镜，请先点击「从剧本生成分镜」"] }
        var issues: [String] = []
        for (index, shot) in shots.enumerated() {
            let no = index + 1
            if shot.durationSec < 2 || shot.durationSec > 5 {
                issues.append("镜头 \(no) 时长 \(shot.durationSec) 秒，超出 GitHub 规则 2–5 秒/镜")
            }
            let scene = shot.sceneDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            let visual = shot.visualDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            if scene.isEmpty {
                issues.append("镜头 \(no) 缺少场景描述")
            }
            if visual.isEmpty {
                issues.append("镜头 \(no) 缺少画面/动作描述")
            } else {
                let ns = visual as NSString
                let full = NSRange(location: 0, length: ns.length)
                let dlg = speakerDialogueRegex.matches(in: visual, range: full).count
                if dlg > 1 {
                    issues.append("镜头 \(no) 出现 \(dlg) 句台词（GitHub 规则：一句台词一镜）")
                }
                if visual.contains("---") {
                    issues.append("镜头 \(no) 出现文稿分隔符 ---")
                }
                var forbidden: [String] = []
                for m in forbiddenRegex.matches(in: visual, range: full) {
                    let v = ns.substring(with: m.range)
                    if !forbidden.contains(v) { forbidden.append(v) }
                }
                if !forbidden.isEmpty {
                    issues.append("镜头 \(no) 出现禁用词/异常标点：\(forbidden.joined(separator: "、"))")
                }
            }
        }
        var sceneOrder: [String] = []
        var sceneCounts: [String: Int] = [:]
        for shot in shots {
            let key = shot.sceneDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            if key.isEmpty { continue }
            if sceneCounts[key] == nil { sceneOrder.append(key) }
            sceneCounts[key, default: 0] += 1
        }
        for scene in sceneOrder {
            if let count = sceneCounts[scene], count > 3 {
                issues.append("场景「\(scene.prefix(18))」连续重复超过 3 镜，需拆分动作节拍")
            }
        }
        var seen = Set<String>()
        return issues.filter { seen.insert($0).inserted }
    }
}
