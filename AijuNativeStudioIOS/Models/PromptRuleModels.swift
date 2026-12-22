import Foundation

struct StyleRuleItem: Codable, Equatable {
    var text: String
    var category: String = ""
    var tags: [String] = []
    var weight: Double = 1.0
    var enabled: Bool = true
}

struct StyleRuleEntry: Codable, Equatable {
    var name: String
    var core: String
    var rules: [StyleRuleItem]
}

/// 与安卓 PromptLibrary / PromptRuleStore 对齐的本地解析风格规则对象。
struct StyleRuleLibrary: Codable, Equatable {
    var styles: [String: StyleRuleEntry] = [:]
    var globals: [StyleRuleItem] = []

    static let empty = StyleRuleLibrary()

    var styleNames: [String] { Array(styles.keys).sorted() }

    func entry(for style: String) -> StyleRuleEntry? {
        styles[style]
    }

    func rules(for style: String, limit: Int = 20) -> [String] {
        var out: [String] = []
        for item in globals where item.enabled {
            let t = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { out.append(t) }
        }
        if let entry = styles[style] {
            let core = entry.core.trimmingCharacters(in: .whitespacesAndNewlines)
            if !core.isEmpty { out.append(core) }
            for item in entry.rules where item.enabled {
                let t = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { out.append(t) }
            }
        }
        var seen = Set<String>()
        return Array(out.filter { seen.insert($0).inserted }.prefix(limit))
    }

    static func parse(_ obj: [String: Any]) -> StyleRuleLibrary {
        var lib = StyleRuleLibrary()
        if let stylesObj = obj["styles"] as? [String: Any] {
            for (rawName, rawEntry) in stylesObj {
                let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, let entryObj = rawEntry as? [String: Any] else { continue }
                let core = (entryObj["core"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let rules = parseItems(entryObj["rules"])
                lib.styles[name] = StyleRuleEntry(name: name, core: core, rules: rules)
            }
        }
        lib.globals = parseItems(obj["global"])
        return lib
    }

    private static func parseItems(_ raw: Any?) -> [StyleRuleItem] {
        guard let arr = raw as? [Any] else { return [] }
        var out: [StyleRuleItem] = []
        for element in arr {
            if let s = element as? String {
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { out.append(StyleRuleItem(text: t)) }
                continue
            }
            guard let o = element as? [String: Any] else { continue }
            let rawText = (o["text"] as? String) ?? (o["rule"] as? String) ?? ""
            let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { continue }
            let category = ((o["category"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            var tags: [String] = []
            if let rawTags = o["tags"] as? [Any] {
                for tag in rawTags {
                    if let ts = tag as? String {
                        let t = ts.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !t.isEmpty { tags.append(t) }
                    }
                }
            }
            var weight = 1.0
            if let num = o["weight"] as? NSNumber { weight = num.doubleValue }
            else if let d = o["weight"] as? Double { weight = d }
            else if let i = o["weight"] as? Int { weight = Double(i) }
            if weight.isNaN { weight = 1.0 }
            let enabled = (o["enabled"] as? Bool) ?? true
            out.append(StyleRuleItem(text: text, category: category, tags: tags, weight: weight, enabled: enabled))
        }
        return out
    }
}
