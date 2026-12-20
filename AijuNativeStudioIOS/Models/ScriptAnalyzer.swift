import Foundation

enum ScriptAnalyzer {
    private static let badSpeakerNames: Set<String> = [
        "场景", "人物", "时间", "地点", "备注", "镜头", "画面", "动作", "对白", "台词",
        "旁白", "标题", "风格", "时长", "道具", "环境", "音效", "剧情", "片名", "类型",
        "色调", "光线", "人物表", "角色", "大纲", "剧本", "主题", "助理"
    ]

    static func cleanRaw(_ raw: String) -> String {
        raw.replacingOccurrences(of: "```[a-zA-Z]*", with: "", options: .regularExpression)
            .replacingOccurrences(of: "```", with: "")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func parseSegments(_ raw: String) -> [ScriptSegment] {
        let text = cleanRaw(raw)
        guard !text.isEmpty else { return [] }
        let pattern = "【第\\s*(\\d+)\\s*段[^】]*】"
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return fallbackParagraphs(text)
        }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        if !matches.isEmpty {
            var result: [ScriptSegment] = []
            for (index, match) in matches.enumerated() {
                let contentStart = match.range.location + match.range.length
                let contentEnd = index + 1 < matches.count ? matches[index + 1].range.location : ns.length
                guard contentEnd > contentStart else { continue }
                let content = ns.substring(with: NSRange(location: contentStart, length: contentEnd - contentStart))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if content.isEmpty { continue }
                let start = index * 45
                result.append(ScriptSegment(startSec: start, endSec: start + 45, content: content))
            }
            if !result.isEmpty { return result }
        }
        return fallbackParagraphs(text)
    }

    private static func fallbackParagraphs(_ text: String) -> [ScriptSegment] {
        var blocks = text.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if blocks.count <= 1 {
            blocks = text.components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
        return blocks.enumerated().map { index, content in
            ScriptSegment(startSec: index * 45, endSec: (index + 1) * 45, content: content)
        }
    }

    static func extractCharacters(_ raw: String) -> [CharacterProfile] {
        let text = cleanRaw(raw)
        guard !text.isEmpty else { return [] }
        let pattern = "(?:^|[。！？!?；;\\n])\\s*([\\u4e00-\\u9fa5A-Za-z0-9·]{2,8})\\s*[：:]"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        var names: [String] = []
        for match in matches where match.numberOfRanges > 1 {
            let name = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            if isValidName(name) && !names.contains(name) {
                names.append(name)
            }
        }
        return names.prefix(8).map { name in
            let contextPattern = "[^。！？\\n]*\(NSRegularExpression.escapedPattern(for: name))[^。！？\\n]*[。！？]?"
            var context = ""
            if let ctxRegex = try? NSRegularExpression(pattern: contextPattern),
               let ctxMatch = ctxRegex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
                context = ns.substring(with: ctxMatch.range).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return CharacterProfile(name: name, persona: "剧本角色", appearance: String(context.prefix(120)))
        }
    }

    private static func isValidName(_ name: String) -> Bool {
        guard name.count >= 2 && name.count <= 6 else { return false }
        if badSpeakerNames.contains(name) { return false }
        if name.contains(where: { $0.isNumber }) { return false }
        if name.hasPrefix("第") && name.hasSuffix("段") { return false }
        return true
    }

    static func buildStoryboard(_ raw: String) -> [StoryboardShot] {
        let segments = parseSegments(raw)
        guard !segments.isEmpty else { return [] }
        var shots: [StoryboardShot] = []
        for segment in segments {
            let sentences = splitSentences(segment.content)
            let usable = sentences.isEmpty ? [segment.content] : sentences
            let shotCount = min(3, max(1, usable.count))
            for index in 0..<shotCount {
                let start = index * usable.count / shotCount
                let end = (index + 1) * usable.count / shotCount
                let safeEnd = end <= start ? min(usable.count, start + 1) : end
                let text = usable[start..<safeEnd].joined(separator: " ")
                let base = 45 / shotCount
                let remainder = 45 % shotCount
                let duration = base + (index < remainder ? 1 : 0)
                let scene = firstSceneName(text)
                shots.append(StoryboardShot(durationSec: duration, sceneDescription: scene, visualDescription: String(text.prefix(180))))
            }
        }
        return shots
    }

    private static func splitSentences(_ text: String) -> [String] {
        let pattern = "(?<=[。！？!?])|\\n+"
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return [text]
        }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        var out: [String] = []
        var cursor = 0
        for match in matches {
            let len = match.range.location - cursor
            if len > 0 {
                let piece = ns.substring(with: NSRange(location: cursor, length: len))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !piece.isEmpty { out.append(piece) }
            }
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length {
            let piece = ns.substring(with: NSRange(location: cursor, length: ns.length - cursor))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !piece.isEmpty { out.append(piece) }
        }
        return out
    }

    private static func firstSceneName(_ text: String) -> String {
        let head = text.components(separatedBy: "。").first ?? text
        let short = head.components(separatedBy: "，").first ?? head
        let trimmed = short.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "场景" : String(trimmed.prefix(24))
    }

    static func buildMockScript(prompt: String, style: String, totalSeconds: Int) -> String {
        let cleanPrompt = prompt.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        let topic = String((cleanPrompt.isEmpty ? "先婚后爱，婚礼抢婚反杀" : cleanPrompt).prefix(36))
        let styleName = style.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? PromptLibrary.defaultStyle : style
        let count = min(6, max(1, totalSeconds / 45))
        let beats: [String] = [
            """
            【第1段｜45秒】
            \(styleName)短剧开场。婚礼宴会厅，创作需求：\(topic)。林晚站在花门下，苏蔓挽着陈屿走上红毯。
            苏蔓：晚晚，别等了，他今天娶的是我。
            林晚：你挽着他走红毯的时候，怎么没想过我会来？
            陈屿：晚晚，你听我解释。
            林晚：解释留着对主桌的宾客说吧。
            """,
            """
            【第2段｜45秒】
            婚礼大屏突然亮起走廊监控，苏蔓脸色僵住。
            苏蔓：这不可能，监控怎么会被调出来？
            林晚：昨晚你进休息室的时候，镜头可一直开着。
            苏蔓：你算计我？
            林晚：我只是把大家该看的画面放出来。
            陈屿：苏蔓，这件事你必须给我一个交代。
            """,
            """
            【第3段｜45秒】
            林晚拿出收购文件放在主桌，全场安静。
            苏蔓：你拿张纸就想吓唬谁？
            林晚：从今天起，这场婚礼的主办方是我。
            陈屿：晚晚，我们谈谈。
            林晚：先问问主桌的各位，现在谁说了算。
            苏蔓：你以为一张文件就能买走陈家？
            """,
            """
            【第4段｜45秒】
            主桌长辈起身打圆场，林晚把股权转让书推到众人面前。
            林晚：陈氏最大的债权人已经换成我的名字。
            陈屿：你早就计划好了？
            林晚：不是计划，是把你们欠我的拿回来。
            苏蔓：晚晚，我们之间一定有误会。
            林晚：误会留给律师解释。
            """,
            """
            【第5段｜45秒】
            苏蔓伸手去抢文件，助理上前一步把文件收好。
            助理：苏小姐，监控和转账记录已经提交。
            苏蔓：你们不能这样对我！
            林晚：你挽着他进场时，就该想到今天。
            陈屿：晚晚，给我一次机会。
            林晚：机会我给过，是你亲手扔了。
            """,
            """
            【第6段｜45秒】
            宴会厅安静下来，林晚转身走向主桌第三排落座。
            陈屿：晚晚，这婚礼还继续吗？
            林晚：继续，不过从今天起按我的规矩来。
            苏蔓：我不会就这样算了。
            林晚：那就法庭见。
            助理：林总，发布会的时间到了。
            """
        ]
        return Array(beats.prefix(count)).joined(separator: "\n")
    }
}
