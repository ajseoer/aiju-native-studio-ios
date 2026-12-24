import Foundation

struct ScriptCheckReport {
    let hard: [String]
    let issues: [String]
    let warnings: [String]
    let segments: Int
    let dialogues: Int

    var all: [String] {
        var seen = Set<String>()
        return (hard + issues).filter { seen.insert($0).inserted }
    }
}

/// 对齐安卓 ScriptCheckEngine 的本地剧本检查器。
enum ScriptCheckEngine {
    private static let markRegex = try! NSRegularExpression(pattern: "【第\\s*(\\d+)\\s*段[^】]*】")
    private static let sceneRegex = try! NSRegularExpression(pattern: "【本段空间与道具】([^\\n]+)")
    private static let dialogueRegex = try! NSRegularExpression(pattern: "([\u{4E00}-\u{9FA5}A-Za-z0-9·]{1,10})(?:[（(][^）)\\n]{0,20}[）)])?\\s*[：:]\\s*<d>([^<]*)</d>")
    private static let speakerLineRegex = try! NSRegularExpression(pattern: "^([^：:]{1,10})[：:]\\s*<d>")
    private static let quoteLineRegex = try! NSRegularExpression(pattern: "^[^：:]{1,10}[：:]\\s*[「“\"]")
    private static let transitionRegex = try! NSRegularExpression(pattern: "走进|走出|进入|进到|来到|回到|赶到|冲到|冲出|冲进|跑进|跑出|迈进|跨进|带进|带到|推到|推开|推门|拉门|拉进|拉到|穿过|走到|走向|转身|离开|上楼|下楼|坐下|站起")
    private static let vagueSceneRegex = try! NSRegularExpression(pattern: "同场景|同一场景|同上|同前|未移动|不变")
    private static let dialogueTagRegex = try! NSRegularExpression(pattern: "<d>([\\s\\S]*?)</d>")
    private static let scenePrefixRegex = try! NSRegularExpression(pattern: "^(?:场景|地点|空间)[：:]\\s*")
    private static let whitespaceRegex = try! NSRegularExpression(pattern: "\\s+")
    private static let sceneHeadSplitRegex = try! NSRegularExpression(pattern: "[。；;]")
    private static let placeSplitRegex = try! NSRegularExpression(pattern: "[：:，,]")

    private static func distinct(_ items: [String]) -> [String] {
        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }

    private static func firstMatch(_ regex: NSRegularExpression, in text: String) -> NSTextCheckingResult? {
        let ns = text as NSString
        return regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length))
    }

    private static func allMatches(_ regex: NSRegularExpression, in text: String) -> [NSTextCheckingResult] {
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
    }

    private static func group(_ ns: NSString, _ match: NSTextCheckingResult, _ index: Int) -> String {
        guard index < match.numberOfRanges else { return "" }
        let r = match.range(at: index)
        if r.location == NSNotFound { return "" }
        return ns.substring(with: r)
    }

    private static func firstRegexPiece(_ text: String, regex: NSRegularExpression) -> String {
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        guard let m = regex.firstMatch(in: text, range: full), m.range.location != NSNotFound else { return text }
        return ns.substring(to: m.range.location)
    }

    static func check(script: String, characterNames: [String] = [], totalSeconds: Int = 135) -> ScriptCheckReport {
        let raw = script.replacingOccurrences(of: "\r\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty {
            return ScriptCheckReport(hard: [], issues: ["当前项目还没有剧本内容"], warnings: [], segments: 0, dialogues: 0)
        }
        let rawNS = raw as NSString
        let rawFull = NSRange(location: 0, length: rawNS.length)
        let marks = markRegex.matches(in: raw, range: rawFull)
        var hard: [String] = []
        var issues: [String] = []
        var warnings: [String] = []
        if marks.isEmpty { hard.append("没有检测到【第N段｜45秒】段头") }

        struct Seg { let no: Int; let text: String }
        var segs: [Seg] = []
        for (i, m) in marks.enumerated() {
            let start = m.range.location + m.range.length
            let end = i + 1 < marks.count ? marks[i + 1].range.location : rawNS.length
            let no = Int(group(rawNS, m, 1)) ?? (i + 1)
            let text: String
            if end > start {
                text = rawNS.substring(with: NSRange(location: start, length: end - start))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                text = ""
            }
            segs.append(Seg(no: no, text: text))
        }
        let wantN = max(1, Int((Double(totalSeconds) / 45.0).rounded()))
        if !segs.isEmpty && segs.count != wantN {
            hard.append("段数 \(segs.count) 与项目 \(wantN * 45) 秒需要 \(wantN) 段不一致")
        }

        for sg in segs {
            let lines = sg.text.components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && $0.contains("<d>") }
            var speakers: [String] = []
            for ln in lines {
                let ns = ln as NSString
                if let m = speakerLineRegex.firstMatch(in: ln, range: NSRange(location: 0, length: ns.length)) {
                    let name = group(ns, m, 1).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !name.isEmpty && !speakers.contains(name) { speakers.append(name) }
                }
            }
            if speakers.count > 1 {
                hard.append("第\(sg.no)段出现多个说话人：\(speakers.joined(separator: "、"))")
            }
            if !lines.isEmpty && (lines.count < 4 || lines.count > 8) {
                hard.append("第\(sg.no)段台词 \(lines.count) 句（要求 4–8 句）")
            }
            var cjk = 0
            var tooLong = ""
            for ln in lines {
                let ns = ln as NSString
                var inner = ""
                if let m = dialogueTagRegex.firstMatch(in: ln, range: NSRange(location: 0, length: ns.length)) {
                    inner = group(ns, m, 1)
                }
                inner = inner.replacingOccurrences(of: "[Chinese]", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let n = inner.unicodeScalars.filter { $0.value >= 0x4E00 && $0.value <= 0x9FA5 }.count
                cjk += n
                if n > 22 && tooLong.isEmpty {
                    tooLong = String(inner.prefix(20)) + "…"
                }
            }
            if !lines.isEmpty && (cjk < 70 || cjk > 130) {
                hard.append("第\(sg.no)段台词 \(cjk) 字（要求 70–130 字）")
            }
            if !tooLong.isEmpty {
                hard.append("第\(sg.no)段单句超过 22 字：\(tooLong)")
            }
        }

        var prevScene = ""
        for sg in segs {
            let ns = sg.text as NSString
            let full = NSRange(location: 0, length: ns.length)
            guard let sm = sceneRegex.firstMatch(in: sg.text, range: full) else {
                issues.append("第\(sg.no)段缺少【本段空间与道具】空间锚点")
                continue
            }
            let sp = group(ns, sm, 1).trimmingCharacters(in: .whitespacesAndNewlines)
            let first = firstRegexPiece(sp, regex: sceneHeadSplitRegex)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            var place = firstRegexPiece(first, regex: placeSplitRegex)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let placeNS = place as NSString
            if let pm = scenePrefixRegex.firstMatch(in: place, range: NSRange(location: 0, length: placeNS.length)) {
                place = placeNS.substring(from: pm.range.location + pm.range.length)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let scene = place.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
            if scene.isEmpty || vagueSceneRegex.firstMatch(in: scene, range: NSRange(location: 0, length: (scene as NSString).length)) != nil {
                issues.append("第\(sg.no)段场景锚点没有写具体地点")
            }
            if !prevScene.isEmpty && !scene.isEmpty && scene != prevScene {
                let actionText = sg.text.replacingOccurrences(of: "<d>[\\s\\S]*?</d>", with: "", options: .regularExpression)
                let actionNS = actionText as NSString
                if transitionRegex.firstMatch(in: actionText, range: NSRange(location: 0, length: actionNS.length)) == nil {
                    issues.append("第\(sg.no)段场景从「\(prevScene)」切到「\(scene)」，缺少人物走位/可见过渡动作")
                }
            }
            if !scene.isEmpty { prevScene = scene }
        }

        var allDlgs: [String] = []
        for m in dialogueRegex.matches(in: raw, range: rawFull) {
            let line = group(rawNS, m, 2).trimmingCharacters(in: .whitespacesAndNewlines)
            if !line.isEmpty { allDlgs.append(line) }
        }
        var seenOrder: [String] = []
        var counts: [String: Int] = [:]
        for line in allDlgs {
            if counts[line] == nil { seenOrder.append(line) }
            counts[line, default: 0] += 1
        }
        for line in seenOrder {
            let count = counts[line] ?? 0
            if count > 1 { warnings.append("台词重复出现 \(count) 次：\(line.prefix(24))") }
        }

        if let first = segs.first {
            let firstAct = first.text
                .replacingOccurrences(of: "【本段空间与道具】([^\\n]+)", with: "", options: .regularExpression)
                .replacingOccurrences(of: "<d>[\\s\\S]*?</d>", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if firstAct.count < 8 { warnings.append("第1段缺少冷开场可见动作/画面描述") }
        }
        if let last = segs.last {
            let lastAct = last.text
                .replacingOccurrences(of: "【本段空间与道具】([^\\n]+)", with: "", options: .regularExpression)
                .replacingOccurrences(of: "<d>[\\s\\S]*?</d>", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if lastAct.isEmpty { warnings.append("最后一段结尾缺少可见动作/钩子画面") }
        }

        for sg in segs {
            for line in sg.text.components(separatedBy: "\n") {
                let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty || t.contains("<d>") { continue }
                let ns = t as NSString
                if quoteLineRegex.firstMatch(in: t, range: NSRange(location: 0, length: ns.length)) != nil {
                    issues.append("第\(sg.no)段台词疑似没包 <d>：\(t.prefix(28))")
                }
            }
        }

        let names = characterNames.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if !names.isEmpty {
            var badSp: [String] = []
            for m in dialogueRegex.matches(in: raw, range: rawFull) {
                let sp = group(rawNS, m, 1).trimmingCharacters(in: .whitespacesAndNewlines)
                if !sp.isEmpty && !names.contains(sp) && !badSp.contains(sp) { badSp.append(sp) }
            }
            for nm in badSp {
                warnings.append("说话人「\(nm)」不在人物设定表：\(names.joined(separator: "、"))")
            }
        }

        return ScriptCheckReport(
            hard: distinct(hard),
            issues: distinct(issues),
            warnings: distinct(warnings),
            segments: segs.count,
            dialogues: allDlgs.count
        )
    }
}
