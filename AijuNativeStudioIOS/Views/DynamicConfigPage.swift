import SwiftUI
import UIKit
import AVKit
import PhotosUI
import UniformTypeIdentifiers

private func sduiStr(_ o: [String: Any], _ key: String, _ def: String = "") -> String {
    if let s = o[key] as? String { return s }
    if let n = o[key] as? NSNumber { return n.stringValue }
    return def
}

private func sduiInt(_ o: [String: Any], _ key: String, _ def: Int = 0) -> Int {
    if let n = o[key] as? NSNumber { return n.intValue }
    if let s = o[key] as? String, let v = Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) { return v }
    return def
}

private func sduiBool(_ o: [String: Any], _ key: String, _ def: Bool = false) -> Bool {
    if let b = o[key] as? Bool { return b }
    if let n = o[key] as? NSNumber { return n.boolValue }
    if let s = o[key] as? String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if t == "true" || t == "1" { return true }
        if t == "false" || t == "0" { return false }
    }
    return def
}

private func sduiObjects(_ any: Any?) -> [[String: Any]] {
    if let arr = any as? [[String: Any]] { return arr }
    if let arr = any as? [Any] { return arr.compactMap { $0 as? [String: Any] } }
    return []
}

private func sduiStringList(_ any: Any?) -> [String] {
    if let arr = any as? [String] { return arr.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty } }
    if let arr = any as? [Any] { return arr.map { "\($0)".trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty } }
    if let s = any as? String {
        return s.components(separatedBy: CharacterSet(charactersIn: ",\n")).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
    return []
}

private func sduiTransformDict(_ dict: [String: Any], parseKeys: Set<String>, arrayKeys: Set<String>, intKeys: Set<String>, floatKeys: Set<String>, boolKeys: Set<String>, centsKeys: Set<String>) -> [String: Any] {
    var out: [String: Any] = [:]
    for (k, v) in dict {
        if let sub = v as? [String: Any] {
            out[k] = sduiTransformDict(sub, parseKeys: parseKeys, arrayKeys: arrayKeys, intKeys: intKeys, floatKeys: floatKeys, boolKeys: boolKeys, centsKeys: centsKeys)
        } else if let arr = v as? [Any] {
            out[k] = arr.map { item -> Any in
                if let sub = item as? [String: Any] {
                    return sduiTransformDict(sub, parseKeys: parseKeys, arrayKeys: arrayKeys, intKeys: intKeys, floatKeys: floatKeys, boolKeys: boolKeys, centsKeys: centsKeys)
                }
                return item
            }
        } else if let s = v as? String {
            if parseKeys.contains(k), let d = s.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: d) {
                out[k] = obj
            } else if arrayKeys.contains(k) {
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if let d = t.data(using: .utf8), let arr2 = try? JSONSerialization.jsonObject(with: d) as? [Any] {
                    out[k] = arr2
                } else {
                    out[k] = t.components(separatedBy: CharacterSet(charactersIn: ",\n")).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                }
            } else if intKeys.contains(k) {
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                out[k] = Int(t) ?? Int(Double(t) ?? 0)
            } else if floatKeys.contains(k) {
                out[k] = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0.0
            } else if boolKeys.contains(k) {
                let low = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                out[k] = (low == "true" || low == "1" || low == "yes")
            } else if centsKeys.contains(k) {
                out[k] = Int(((Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0) * 100).rounded())
            } else {
                out[k] = s
            }
        } else if boolKeys.contains(k), let b = v as? Bool {
            out[k] = b
        } else if intKeys.contains(k), let n = v as? NSNumber {
            out[k] = n.intValue
        } else if floatKeys.contains(k), let n = v as? NSNumber {
            out[k] = n.doubleValue
        } else {
            out[k] = v
        }
    }
    return out
}

private func sduiStateFlatten(value: Any, prefix: String, into out: inout [String: String]) {
    if let o = value as? [String: Any] {
        for (k, v) in o {
            let path = prefix.isEmpty ? k : prefix + "." + k
            if let s = v as? String { out[path] = s }
            else if let b = v as? Bool { out[path] = b ? "true" : "false" }
            else if let n = v as? NSNumber { out[path] = n.stringValue }
            else if let d = v as? [String: Any] {
                out[path] = sduiJsonString(d)
                sduiStateFlatten(value: d, prefix: path, into: &out)
            } else if let a = v as? [Any] {
                out[path] = sduiJsonString(a)
                sduiStateFlatten(value: a, prefix: path, into: &out)
            }
        }
    } else if let arr = value as? [Any] {
        for (i, v) in arr.enumerated() {
            let path = "\(prefix).\(i)"
            if let s = v as? String { out[path] = s }
            else if let b = v as? Bool { out[path] = b ? "true" : "false" }
            else if let n = v as? NSNumber { out[path] = n.stringValue }
            else if let d = v as? [String: Any] {
                out[path] = sduiJsonString(d)
                sduiStateFlatten(value: d, prefix: path, into: &out)
            } else if let a = v as? [Any] {
                out[path] = sduiJsonString(a)
                sduiStateFlatten(value: a, prefix: path, into: &out)
            }
        }
    }
}

private func sduiBindKey(_ o: [String: Any]) -> String {
    let b = sduiStr(o, "bind").trimmingCharacters(in: .whitespacesAndNewlines)
    if !b.isEmpty { return b }
    let i = sduiStr(o, "id").trimmingCharacters(in: .whitespacesAndNewlines)
    if !i.isEmpty { return i }
    return sduiStr(o, "key").trimmingCharacters(in: .whitespacesAndNewlines)
}

private func sduiValueAtPath(_ root: Any, _ path: String) -> Any? {
    let clean = path.trimmingCharacters(in: .whitespacesAndNewlines)
    if clean.isEmpty { return root }
    var cur: Any? = root
    for seg in clean.split(separator: ".") {
        if let o = cur as? [String: Any] {
            cur = o[String(seg)]
        } else if let a = cur as? [Any], let idx = Int(seg), idx >= 0, idx < a.count {
            cur = a[idx]
        } else if let s = cur as? String, let d = s.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) {
            if let od = o as? [String: Any] { cur = od[String(seg)] }
            else { cur = nil }
        } else {
            return nil
        }
        if cur == nil { return nil }
    }
    return cur
}

private func sduiAnyString(_ v: Any?) -> String {
    if let s = v as? String { return s }
    if let n = v as? NSNumber { return n.stringValue }
    if let b = v as? Bool { return b ? "true" : "false" }
    if let d = v as? [String: Any], let data = try? JSONSerialization.data(withJSONObject: d), let s = String(data: data, encoding: .utf8) { return s }
    if let a = v as? [Any], let data = try? JSONSerialization.data(withJSONObject: a), let s = String(data: data, encoding: .utf8) { return s }
    return ""
}

private func sduiStateLookup(_ key: String, state: [String: String]) -> String {
    if let v = state[key] { return v }
    let parts = key.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: true).map(String.init)
    guard parts.count == 2, let raw = state[parts[0]], let d = raw.data(using: .utf8) else { return "" }
    guard let obj = try? JSONSerialization.jsonObject(with: d) else { return "" }
    return sduiAnyString(sduiValueAtPath(obj, parts[1]))
}

private func sduiInterpolate(_ raw: String, state: [String: String]) -> String {
    if raw.isEmpty || !raw.contains("{{") { return raw }
    guard let re = try? NSRegularExpression(pattern: "\\{\\{\\s*([A-Za-z0-9_.\\-]+)\\s*\\}\\}") else { return raw }
    let ns = raw as NSString
    let matches = re.matches(in: raw, range: NSRange(location: 0, length: ns.length))
    var out = raw
    for m in matches.reversed() {
        let key = ns.substring(with: m.range(at: 1))
        let val = sduiStateLookup(key, state: state)
        if let r = Range(m.range, in: out) { out.replaceSubrange(r, with: val) }
    }
    return out
}

private func sduiResolveAny(_ v: Any?, state: [String: String]) -> Any? {
    if let s = v as? String { return sduiInterpolate(s, state: state) }
    if let o = v as? [String: Any] {
        var out: [String: Any] = [:]
        for (k, val) in o { out[k] = sduiResolveAny(val, state: state) ?? NSNull() }
        return out
    }
    if let a = v as? [Any] {
        return a.map { sduiResolveAny($0, state: state) ?? NSNull() }
    }
    return v
}

private func sduiJsonString(_ obj: Any) -> String {
    if let d = try? JSONSerialization.data(withJSONObject: obj), let s = String(data: d, encoding: .utf8) {
        return s
    }
    return String(describing: obj)
}

private func sduiInterpolateItem(_ item: [String: Any], state: [String: String]) -> [String: Any] {
    var tmp: [String: Any] = [:]
    for (k, v) in item {
        if let s = v as? String { tmp[k] = sduiInterpolate(s, state: state) }
        else { tmp[k] = v }
    }
    if tmp["action"] == nil && tmp["url"] != nil { tmp["action"] = "url" }
    return tmp
}

private func sduiResolveItemAction(node: [String: Any], item: [String: Any], state: [String: String], model: SduiModel) -> [String: Any]? {
    if let tmpl = node["item_action"] as? [String: Any] {
        return model.resolveObject(tmpl, state: state)
    }
    if item["action"] != nil || item["url"] != nil {
        return sduiInterpolateItem(item, state: state)
    }
    return nil
}

private func sduiExtractArray(_ res: [String: Any], dataPath: String) -> [[String: Any]] {
    if !dataPath.isEmpty {
        var cur: Any? = res
        for seg in dataPath.split(separator: ".") {
            if let o = cur as? [String: Any] { cur = o[String(seg)] } else { cur = nil; break }
            if cur == nil { break }
        }
        if let arr = cur as? [[String: Any]] { return arr }
        if let arr = cur as? [Any] { return arr.compactMap { $0 as? [String: Any] } }
    }
    for key in ["items", "list", "rows", "data", "groups"] {
        if let arr = res[key] as? [[String: Any]] { return arr }
        if let arr = res[key] as? [Any] {
            let objs = arr.compactMap { $0 as? [String: Any] }
            if !objs.isEmpty { return objs }
        }
        if let sub = res[key] as? [String: Any] {
            for k2 in ["items", "list", "rows"] {
                if let arr = sub[k2] as? [[String: Any]] { return arr }
                if let arr = sub[k2] as? [Any] {
                    let objs = arr.compactMap { $0 as? [String: Any] }
                    if !objs.isEmpty { return objs }
                }
            }
        }
    }
    return []
}

private func sduiProviderLabel(_ pid: String) -> String {
    switch pid.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
    case "deepseek": return "DeepSeek"
    case "baidu": return "百度千帆"
    case "qwen": return "千问AI"
    case "aliyun": return "阿里云"
    case "ark", "ark_audio", "volcengine": return "火山方舟"
    case "aimasker": return "AiMasker"
    case "happywan": return "HappyWan"
    case "mediakit", "volcengine_mediakit": return "火山引擎 AI MediaKit"
    case "tecmz": return "TecMZ"
    case "minimax": return "MiniMax"
    case "muye": return "牧野"
    case "seedance20", "seedancefast": return "Seedance"
    case "suno", "sunoapi": return "Suno"
    case "custom": return "自定义"
    default: return pid.isEmpty ? "未配置" : pid
    }
}

private func sduiCardStyle<V: View>(_ view: V) -> some View {
    view
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
}

final class SduiModel: ObservableObject {
    @Published var state: [String: String] = [:]
    @Published var toast: String? = nil
    @Published var reloadToken: Int = 0
    let api = AijuVoiceApi.shared
    var onBack: (() -> Void)?
    var onNavigate: ((String) -> Void)?
    var onShowLogin: (() -> Void)?

    func value(_ key: String, default def: String = "") -> String {
        state[key] ?? def
    }

    func setValue(_ key: String, _ v: String) {
        if !key.isEmpty { state[key] = v }
    }

    func interpolate(_ raw: String) -> String {
        sduiInterpolate(raw, state: state)
    }

    func resolveValue(_ v: Any?) -> Any? {
        sduiResolveAny(v, state: state)
    }

    func resolveObject(_ o: [String: Any], state overrideState: [String: String]? = nil) -> [String: Any] {
        let st = overrideState ?? state
        let tmp = sduiInterpolateDict(o, state: st)
        return tmp
    }

    func resolveBody(_ o: [String: Any], bodyKey: String = "body", allowStateFallback: Bool = true) -> [String: Any]? {
        var body: [String: Any]? = nil
        if let tmpl = o[bodyKey] as? [String: Any] { body = resolveObject(tmpl) }
        else if allowStateFallback { body = stateBody(o) }
        guard let out = body else { return nil }
        return sduiTransformDict(
            out,
            parseKeys: Set(sduiStringList(o["parse_json_fields"])),
            arrayKeys: Set(sduiStringList(o["array_fields"])),
            intKeys: Set(sduiStringList(o["int_fields"])),
            floatKeys: Set(sduiStringList(o["float_fields"])),
            boolKeys: Set(sduiStringList(o["bool_fields"])),
            centsKeys: Set(sduiStringList(o["yuan_to_cents_fields"]))
        )
    }

    func applyApiResult(_ prefix: String, _ res: [String: Any]) {
        let key = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.isEmpty { return }
        setValue(key, sduiJsonString(res))
        flattenState(prefix: key, value: res)
    }

    private func flattenState(prefix: String, value: Any) {
        if let o = value as? [String: Any] {
            for (k, v) in o {
                let path = prefix.isEmpty ? k : prefix + "." + k
                if let s = v as? String { state[path] = s }
                else if let b = v as? Bool { state[path] = b ? "true" : "false" }
                else if let n = v as? NSNumber { state[path] = n.stringValue }
                else if let d = v as? [String: Any] {
                    state[path] = sduiJsonString(d)
                    flattenState(prefix: path, value: d)
                } else if let a = v as? [Any] {
                    state[path] = sduiJsonString(a)
                    flattenState(prefix: path, value: a)
                }
            }
        } else if let arr = value as? [Any] {
            state[prefix] = sduiJsonString(arr)
            for (i, v) in arr.enumerated() {
                let path = "\(prefix).\(i)"
                if let s = v as? String { state[path] = s }
                else if let b = v as? Bool { state[path] = b ? "true" : "false" }
                else if let n = v as? NSNumber { state[path] = n.stringValue }
                else if let d = v as? [String: Any] {
                    state[path] = sduiJsonString(d)
                    flattenState(prefix: path, value: d)
                } else if let a = v as? [Any] {
                    state[path] = sduiJsonString(a)
                    flattenState(prefix: path, value: a)
                }
            }
        }
    }

    func runInitial(_ actions: [[String: Any]]) async {
        for action in actions { await runAction(action) }
    }

    private func sduiInterpolateDict(_ o: [String: Any], state st: [String: String]) -> [String: Any] {
        var out: [String: Any] = [:]
        for (k, v) in o {
            if let s = v as? String { out[k] = sduiInterpolate(s, state: st) }
            else if let child = v as? [String: Any] { out[k] = sduiInterpolateDict(child, state: st) }
            else if let arr = v as? [Any] {
                out[k] = arr.map { item -> Any in
                    if let s = item as? String { return sduiInterpolate(s, state: st) }
                    if let d = item as? [String: Any] { return sduiInterpolateDict(d, state: st) }
                    return item
                }
            } else { out[k] = v }
        }
        return out
    }

    func stateBody(_ o: [String: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        if let fields = o["fields"] as? [Any], !fields.isEmpty {
            for f in fields {
                let name = "\(f)".trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { out[name] = state[name] ?? "" }
            }
            return out
        }
        for (k, v) in state where !k.hasPrefix("_") { out[k] = v }
        return out
    }

    func showToast(_ msg: String) {
        let clean = msg.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return }
        toast = clean
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if let self = self, self.toast == clean { await MainActor.run { self.toast = nil } }
        }
    }

    func runAction(_ o: [String: Any]) async {
        let actionRaw = sduiStr(o, "action", sduiStr(o, "onClick")).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let action = interpolate(actionRaw)
        let target = interpolate(sduiStr(o, "target", sduiStr(o, "key", sduiStr(o, "page")))).trimmingCharacters(in: .whitespacesAndNewlines)
        let message = interpolate(sduiStr(o, "message", sduiStr(o, "text"))).trimmingCharacters(in: .whitespacesAndNewlines)
        switch action {
        case "back", "close":
            onBack?()
        case "navigate", "open_feature", "open":
            if !target.isEmpty { onNavigate?(target) }
        case "login":
            onShowLogin?()
        case "copy":
            UIPasteboard.general.string = target.isEmpty ? message : target
            showToast("已复制")
        case "url", "open_url":
            if let u = URL(string: target) {
                Task { @MainActor in
                    UIApplication.shared.open(u, options: [:], completionHandler: nil)
                }
            }
        case "refresh_config":
            AppUiConfigStore.shared.refreshNow()
            showToast("已请求最新配置")
        case "reload", "refresh":
            reloadToken += 1
            if !message.isEmpty { showToast(message) }
        case "set", "set_state":
            let k = sduiBindKey(o)
            let v = interpolate(sduiStr(o, "value", sduiStr(o, "text")))
            setValue(k, v)
            if !message.isEmpty { showToast(message) }
        case "api", "api_call", "api_get", "api_post", "http":
            let path = interpolate(sduiStr(o, "api", sduiStr(o, "url", sduiStr(o, "target")))).trimmingCharacters(in: .whitespacesAndNewlines)
            if !path.isEmpty {
                let method: String
                if action == "api_get" { method = "GET" }
                else if action == "api_post" { method = "POST" }
                else { method = sduiStr(o, "method", "GET").uppercased() }
                let body = (method == "GET" || method == "HEAD") ? nil : resolveBody(o)
                do {
                    let res = try await api.sduiRequest(path, method: method, body: body)
                    let rb = sduiStr(o, "result_bind").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !rb.isEmpty { applyApiResult(rb, res) }
                    if sduiBool(o, "refresh", false) || sduiBool(o, "reload", false) { reloadToken += 1 }
                    let msg = interpolate(sduiStr(o, "success_message", "请求成功")).trimmingCharacters(in: .whitespacesAndNewlines)
                    showToast(msg.isEmpty ? "请求成功" : msg)
                } catch {
                    if sduiBool(o, "silent", false) { return }
                    let m = (error as? VoiceApiError)?.message ?? error.localizedDescription
                    showToast("请求失败：\(m)")
                }
            }
        case "batch", "sequence":
            for sub in sduiObjects(o["actions"]) { await runAction(sub) }
        case "promo_wait":
            guard let payload = o["payload"] as? [String: Any] else { showToast("未配置 AI 任务参数"); return }
            do {
                let resolved = resolveObject(payload)
                let result = try await api.promoWait(payload: resolved)
                let rb = sduiStr(o, "result_bind").trimmingCharacters(in: .whitespacesAndNewlines)
                if !rb.isEmpty { applyApiResult(rb, result) }
                if sduiBool(o, "refresh", false) || sduiBool(o, "reload", false) { reloadToken += 1 }
                let msg = interpolate(sduiStr(o, "success_message", "AI 处理完成")).trimmingCharacters(in: .whitespacesAndNewlines)
                showToast(msg.isEmpty ? "AI 处理完成" : msg)
            } catch {
                let m = (error as? VoiceApiError)?.message ?? error.localizedDescription
                showToast("处理失败：\(m)")
            }
        case "save_quick_job":
            let kind = interpolate(sduiStr(o, "kind")).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !kind.isEmpty else { return }
            var job: [String: Any] = [:]
            if let tmpl = o["job"] as? [String: Any] { job = resolveObject(tmpl) }
            let saved = await rfSaveQuickJob(api, kind: kind, job: job)
            let okMsg = interpolate(sduiStr(o, "success_message", "已保存到项目管理")).trimmingCharacters(in: .whitespacesAndNewlines)
            showToast(saved ? (okMsg.isEmpty ? "已保存到项目管理" : okMsg) : "云端保存失败")
        case "save_cloud_array":
            let key = interpolate(sduiStr(o, "key")).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { return }
            var item: [String: Any] = [:]
            if let tmpl = o["item"] as? [String: Any] { item = resolveObject(tmpl) }
            let saved = await rfSaveCloudArray(api, key: key, item: item, maxCount: max(1, sduiInt(o, "max_count", 50)))
            let okMsg = interpolate(sduiStr(o, "success_message", "已保存")).trimmingCharacters(in: .whitespacesAndNewlines)
            showToast(saved ? (okMsg.isEmpty ? "已保存" : okMsg) : "云端保存失败")
        default:
            if !message.isEmpty { showToast(message) }
        }
    }
}

struct DynamicConfigPage: View {
    @EnvironmentObject var store: StudioStore
    @ObservedObject var uiConfig = AppUiConfigStore.shared
    let pageKey: String
    let onBack: () -> Void
    let onHome: () -> Void
    let onNewProject: () -> Void
    let onOpenTab: (Int) -> Void
    let onNavigate: (String) -> Void
    let onShowLogin: () -> Void
    @StateObject private var model = SduiModel()

    private var page: [String: Any]? { uiConfig.page(pageKey) }

    private var backAction: () -> Void {
        if let dest = page?["back_to"] as? String, !dest.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return { onNavigate(dest) }
        }
        return onBack
    }

    @ViewBuilder
    private func nativeWorkflowView(_ key: String) -> some View {
        switch key {
        case "项目管理":
            ProjectsFeatureView(onBack: backAction, onNewProject: onNewProject, onProjectSelected: onHome)
        case "AI翻唱工坊":
            VoiceFeatureView(onBack: backAction, onNewProject: onNewProject, onShowLogin: onShowLogin)
        case "商家带货视频":
            RealMerchantFeatureView(onBack: backAction, onNewProject: onNewProject, onShowLogin: onShowLogin, onOpenTab: onOpenTab)
        case "动作复刻":
            RealMotionCloneFeatureView(onBack: backAction, onNewProject: onNewProject, onShowLogin: onShowLogin)
        case "AI直播工坊":
            RealLiveFeatureView(onBack: backAction, onNewProject: onNewProject, onShowLogin: onShowLogin)
        case "AI视频工坊":
            VideoStudioFeatureView(onBack: backAction, onOpenTab: onOpenTab, onOpenFeature: onNavigate)
        case "图生视频":
            RealI2vFeatureView(onBack: backAction, onNewProject: onNewProject, onShowLogin: onShowLogin)
        case "数字人口播":
            RealDigitalHumanFeatureView(onBack: backAction, onNewProject: onNewProject, onShowLogin: onShowLogin)
        case "画质修复":
            VideoRepairFeatureView(onBack: backAction, onNewProject: onNewProject, onShowLogin: onShowLogin)
        case "智能剪辑":
            RealSmartEditFeatureView(onBack: backAction, onNewProject: onNewProject, onShowLogin: onShowLogin)
        case "会员充值":
            MemberFeatureView(onBack: backAction, onShowLogin: onShowLogin)
        case "会员管理":
            RealMemberAdminFeatureView(onBack: backAction, onOpenRecharge: { onNavigate("会员充值") }, onShowLogin: onShowLogin)
        case "APP广告", "APP广告代码管理":
            RealAppAdsFeatureView(onBack: backAction, onShowLogin: onShowLogin)
        case "开户代理":
            RealAgentFeatureView(onBack: backAction, onShowLogin: onShowLogin)
        case "API模型配置":
            AdminModelsFeatureView(onBack: backAction)
        default:
            EmptyHintView(text: "暂未找到该功能页面。")
                .padding(12)
        }
    }

    var body: some View {
        let p = page
        if let nativeKey = p?["native_workflow"] as? String, !nativeKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            nativeWorkflowView(nativeKey)
        } else {
        let rawTitle = p.map { sduiStr($0, "title") } ?? ""
        let title = model.interpolate(rawTitle).trimmingCharacters(in: .whitespacesAndNewlines)
        let rawSub = p.map { sduiStr($0, "subtitle") } ?? ""
        let subtitle = model.interpolate(rawSub).trimmingCharacters(in: .whitespacesAndNewlines)
        let requiresAdmin = p.map { sduiBool($0, "requires_admin", false) } ?? false
        let requiresLogin = (p.map { sduiBool($0, "requires_login", false) } ?? false) || requiresAdmin
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Button("← 返回") { backAction() }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(AijuTheme.text)
                    Text(title.isEmpty ? pageKey : title)
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundColor(AijuTheme.text)
                        .lineLimit(1)
                    Spacer()
                    Text("配置实时同步")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color(hex: "1F8B61"))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(AijuTheme.bg)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if p == nil {
                            Text("该页面尚未配置，请在网页端配置中心配置页面「\(pageKey)」。")
                                .font(.system(size: 13))
                                .foregroundColor(AijuTheme.text)
                        } else if requiresAdmin && !store.isAdmin {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(store.isLoggedIn ? "需要管理员权限" : "请先登录管理员账号").font(.system(size: 14, weight: .bold)).foregroundColor(AijuTheme.text)
                                Text(store.isLoggedIn ? "当前账号不是管理员，无法查看该页面。" : "登录后即可查看和管理该页面。").font(.system(size: 12)).foregroundColor(AijuTheme.textSecondary)
                                if !store.isLoggedIn {
                                    Button("登录") { onShowLogin() }
                                        .font(.system(size: 13, weight: .bold)).foregroundColor(.white)
                                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                                        .background(Color(hex: "E85D2A")).clipShape(RoundedRectangle(cornerRadius: 10))
                                        .buttonStyle(.plain)
                                }
                            }
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        } else if requiresLogin && !store.isLoggedIn {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("请先登录后使用").font(.system(size: 14, weight: .bold)).foregroundColor(AijuTheme.text)
                                Text("游客模式：登录后即可同步账号数据并保存项目。").font(.system(size: 12)).foregroundColor(AijuTheme.textSecondary)
                                Button("登录") { onShowLogin() }
                                    .font(.system(size: 13, weight: .bold)).foregroundColor(.white)
                                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                                    .background(Color(hex: "E85D2A")).clipShape(RoundedRectangle(cornerRadius: 10))
                                    .buttonStyle(.plain)
                            }
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        } else {
                            if !subtitle.isEmpty {
                                Text(subtitle)
                                    .font(.system(size: 12))
                                    .foregroundColor(AijuTheme.textSecondary)
                            }
                            SduiComponentList(nodes: sduiObjects(p?["components"]), model: model)
                        }
                        Spacer(minLength: 18)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
            }
            .background(AijuTheme.bg.ignoresSafeArea())
            if let toast = model.toast {
                Text(toast)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color.black.opacity(0.82))
                    .clipShape(Capsule())
                    .padding(.bottom, 28)
            }
        }
        .onAppear {
            model.onBack = onBack
            model.onNavigate = onNavigate
            model.onShowLogin = onShowLogin
        }
        .task(id: "\(pageKey)-\(sduiAnyString(uiConfig.config["version"]))-\(model.reloadToken)-\(store.isLoggedIn ? "1" : "0")-\(store.isAdmin ? "1" : "0")") {
            if let p = page {
                if (p["native_workflow"] as? String)?.isEmpty == false { return }
                let needAdmin = sduiBool(p, "requires_admin", false)
                let needLogin = sduiBool(p, "requires_login", false) || needAdmin
                if (needAdmin && !store.isAdmin) || (needLogin && !store.isLoggedIn) { return }
                let actions = sduiObjects(p["init"])
                if !actions.isEmpty { await model.runInitial(actions) }
            }
        }
        }
    }
}

private struct SduiComponentList: View {
    let nodes: [[String: Any]]
    @ObservedObject var model: SduiModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(nodes.enumerated()), id: \.offset) { _, node in
                SduiNodeView(node: node, model: model)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SduiNodeView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel

    private var type: String {
        sduiStr(node, "type").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var children: [[String: Any]] {
        sduiObjects(node["components"])
    }

    @ViewBuilder
    var body: some View {
        switch type {
        case "text", "heading", "title":
            SduiTextView(node: node, model: model)
        case "card":
            SduiCardView(node: node, model: model)
        case "row":
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Array(children.enumerated()), id: \.offset) { _, child in
                        SduiNodeView(node: child, model: model)
                    }
                }
            }
        case "column", "section":
            VStack(alignment: .leading, spacing: 8) {
                if !sduiStr(node, "title").isEmpty {
                    SduiTextView(node: ["type": "heading", "text": sduiStr(node, "title")], model: model)
                }
                SduiComponentList(nodes: children, model: model)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case "divider":
            Divider()
        case "spacer":
            Spacer().frame(height: CGFloat(max(1, min(120, sduiInt(node, "height", 10)))))
        case "button":
            SduiButtonView(node: node, model: model)
        case "list":
            SduiListView(node: node, model: model)
        case "notice":
            SduiNoticeView(node: node, model: model)
        case "admin_models", "admin_model_groups", "models":
            SduiAdminModelsView(model: model)
        case "input", "textfield":
            SduiInputView(node: node, model: model, multiline: false)
        case "textarea", "multiline":
            SduiInputView(node: node, model: model, multiline: true)
        case "select", "dropdown":
            SduiSelectView(node: node, model: model)
        case "toggle", "switch":
            SduiToggleView(node: node, model: model)
        case "progress", "progressbar":
            SduiProgressView(node: node, model: model)
        case "image", "img":
            SduiImageView(node: node, model: model)
        case "paged_list", "paginated_list", "api_list", "data_list":
            SduiPagedListView(node: node, model: model)
        case "form":
            SduiFormView(node: node, model: model)
        case "upload", "file_upload", "media_picker", "image_upload", "video_upload", "audio_upload":
            SduiUploadView(node: node, model: model)
        case "video", "video_player", "media_video":
            SduiVideoPlayerView(node: node, model: model)
        case "audio", "audio_player", "media_audio":
            SduiAudioPlayerView(node: node, model: model)
        case "async_job", "job_runner", "poll_job":
            SduiAsyncJobView(node: node, model: model)
        default:
            SduiTextView(node: node, model: model)
        }
    }
}

private struct SduiTextView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel

    var body: some View {
        let type = sduiStr(node, "type").lowercased()
        let raw = sduiStr(node, "text", sduiStr(node, "title"))
        let text = model.interpolate(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            let size: CGFloat = type == "title" ? 19 : (type == "heading" ? 16 : (sduiStr(node, "size") == "small" ? 11 : 13))
            let bold = sduiBool(node, "bold", type == "heading" || type == "title")
            Text(text)
                .font(.system(size: size, weight: bold ? .bold : .regular))
                .foregroundColor(bold ? AijuTheme.text : AijuTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct SduiNoticeView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel

    var body: some View {
        let text = model.interpolate(sduiStr(node, "text", sduiStr(node, "title"))).trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(Color(hex: "6B4A20"))
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(hex: "FFF8EC"))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "F1DFC2"), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}

private struct SduiCardView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel

    var body: some View {
        let title = model.interpolate(sduiStr(node, "title")).trimmingCharacters(in: .whitespacesAndNewlines)
        let text = model.interpolate(sduiStr(node, "text")).trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 6) {
            if !title.isEmpty {
                Text(title).font(.system(size: 14, weight: .bold)).foregroundColor(AijuTheme.text)
            }
            if !text.isEmpty {
                Text(text).font(.system(size: 12.5)).foregroundColor(Color(hex: "5F574B")).fixedSize(horizontal: false, vertical: true)
            }
            SduiComponentList(nodes: sduiObjects(node["components"]), model: model)
        }
        .modifier(SduiCardModifier())
    }
}

private struct SduiCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

private struct SduiButtonView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel

    var body: some View {
        let label = model.interpolate(sduiStr(node, "label", sduiStr(node, "text", "确定"))).trimmingCharacters(in: .whitespacesAndNewlines)
        let primary = sduiStr(node, "style").lowercased() != "outline"
        Button {
            Task { await model.runAction(node) }
        } label: {
            Text(label.isEmpty ? "确定" : label)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(primary ? .white : AijuTheme.text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(primary ? Color(hex: "E85D2A") : Color.white)
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(primary ? Color.clear : Color(hex: "E7D9CA"), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }
}

private struct SduiListView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel

    var body: some View {
        let arr = sduiObjects(node["items"])
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(arr.enumerated()), id: \.offset) { _, item in
                let title = model.interpolate(sduiStr(item, "title", sduiStr(item, "text")))
                let sub = model.interpolate(sduiStr(item, "subtitle"))
                let clickable = item["action"] != nil || item["url"] != nil || item["onClick"] != nil
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 13, weight: .semibold)).foregroundColor(AijuTheme.text)
                    if !sub.isEmpty {
                        Text(sub).font(.system(size: 11.5)).foregroundColor(Color(hex: "7A6A5B"))
                    }
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
                .onTapGesture {
                    guard clickable else { return }
                    var act = item
                    if act["action"] == nil && act["url"] != nil { act["action"] = "url" }
                    Task { await model.runAction(act) }
                }
            }
        }
    }
}

private struct SduiInputView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel
    let multiline: Bool
    @State private var localValue: String

    init(node: [String: Any], model: SduiModel, multiline: Bool) {
        self.node = node
        self.model = model
        self.multiline = multiline
        _localValue = State(initialValue: sduiStr(node, "value", sduiStr(node, "default")))
    }

    private var binding: Binding<String> {
        let bind = sduiBindKey(node)
        let def = sduiStr(node, "value", sduiStr(node, "default"))
        return Binding(
            get: { bind.isEmpty ? localValue : model.value(bind, default: def) },
            set: { v in
                if bind.isEmpty { localValue = v } else { model.setValue(bind, v) }
            }
        )
    }

    var body: some View {
        let label = model.interpolate(sduiStr(node, "label", sduiStr(node, "title"))).trimmingCharacters(in: .whitespacesAndNewlines)
        let ph = model.interpolate(sduiStr(node, "placeholder"))
        VStack(alignment: .leading, spacing: 4) {
            if !label.isEmpty {
                Text(label).font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: "5F574B"))
            }
            if multiline {
                ZStack(alignment: .topLeading) {
                    if binding.wrappedValue.isEmpty && !ph.isEmpty {
                        Text(ph).font(.system(size: 13)).foregroundColor(.gray.opacity(0.6)).padding(.top, 8).padding(.leading, 5)
                    }
                    TextEditor(text: binding)
                        .font(.system(size: 13))
                        .frame(minHeight: 96, maxHeight: 180)
                        .scrollContentBackground(.hidden)
                }
                .padding(4)
                .background(Color.white)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "D9CABC"), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                TextField(ph, text: binding)
                    .font(.system(size: 13))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 11)
                    .background(Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "D9CABC"), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .disabled(!sduiBool(node, "enabled", true))
            }
        }
        .onAppear {
            let bind = sduiBindKey(node)
            if !bind.isEmpty && model.state[bind] == nil {
                model.setValue(bind, sduiStr(node, "value", sduiStr(node, "default")))
            }
        }
    }
}

private struct SduiSelectView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel
    @State private var localValue: String
    @State private var remoteOptions: [(String, String)] = []
    @State private var optionsLoading = false

    init(node: [String: Any], model: SduiModel) {
        self.node = node
        self.model = model
        _localValue = State(initialValue: sduiStr(node, "value", sduiStr(node, "default")))
    }

    private var staticOptions: [(String, String)] {
        let arr = (node["options"] as? [Any]) ?? []
        var out: [(String, String)] = []
        for item in arr {
            if let o = item as? [String: Any] {
                let rawV = sduiStr(o, "value", sduiStr(o, "label", sduiStr(o, "title")))
                let rawL = sduiStr(o, "label", sduiStr(o, "title", rawV))
                let v = model.interpolate(rawV).trimmingCharacters(in: .whitespacesAndNewlines)
                let l = model.interpolate(rawL).trimmingCharacters(in: .whitespacesAndNewlines)
                if !v.isEmpty || !l.isEmpty { out.append((v.isEmpty ? l : v, l.isEmpty ? v : l)) }
            } else {
                let s = model.interpolate("\(item)").trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty { out.append((s, s)) }
            }
        }
        let blankLabel = model.interpolate(sduiStr(node, "blank_label")).trimmingCharacters(in: .whitespacesAndNewlines)
        if !blankLabel.isEmpty && !out.contains(where: { $0.0.isEmpty }) {
            out.insert(("", blankLabel), at: 0)
        }
        return out
    }

    private var optionsApi: String {
        model.interpolate(sduiStr(node, "options_api", sduiStr(node, "options_url"))).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func ensureSelection(_ opts: [(String, String)]) {
        guard !opts.isEmpty else { return }
        let bind = sduiBindKey(node)
        let configured = model.interpolate(sduiStr(node, "value", sduiStr(node, "default"))).trimmingCharacters(in: .whitespacesAndNewlines)
        if bind.isEmpty {
            if localValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { localValue = configured.isEmpty ? (opts.first?.0 ?? "") : configured }
        } else {
            let cur = model.state[bind] ?? ""
            if cur.isEmpty {
                let pick = configured.isEmpty ? (opts.first?.0 ?? "") : configured
                if !pick.isEmpty { model.setValue(bind, pick) }
            }
        }
    }

    private func loadOptions() async {
        let path = optionsApi
        if path.isEmpty {
            ensureSelection(staticOptions)
            return
        }
        optionsLoading = true
        defer { optionsLoading = false }
        do {
            let method = sduiStr(node, "options_method", "GET").uppercased()
            let res = try await model.api.sduiRequest(path, method: method, body: nil)
            let dataPath = sduiStr(node, "options_path")
            var arr: [[String: Any]] = []
            if !dataPath.isEmpty, let v = sduiValueAtPath(res, dataPath) { arr = sduiObjects(v) }
            if arr.isEmpty { arr = sduiExtractArray(res, dataPath: dataPath) }
            let vk = sduiStr(node, "option_value", "name")
            let lk = sduiStr(node, "option_label", "label")
            var out: [(String, String)] = []
            for o in arr {
                let rawV = sduiStr(o, vk, sduiStr(o, "value", sduiStr(o, "name", sduiStr(o, "code", ""))))
                let rawL = sduiStr(o, lk, sduiStr(o, "label", sduiStr(o, "name", rawV)))
                let v = model.interpolate(rawV).trimmingCharacters(in: .whitespacesAndNewlines)
                let l = model.interpolate(rawL).trimmingCharacters(in: .whitespacesAndNewlines)
                if !v.isEmpty || !l.isEmpty { out.append((v.isEmpty ? l : v, l.isEmpty ? v : l)) }
            }
            let blankLabel = model.interpolate(sduiStr(node, "blank_label")).trimmingCharacters(in: .whitespacesAndNewlines)
            if !blankLabel.isEmpty && !out.contains(where: { $0.0.isEmpty }) {
                out.insert(("", blankLabel), at: 0)
            }
            if !out.isEmpty { remoteOptions = out }
            ensureSelection(out.isEmpty ? staticOptions : out)
        } catch {
            ensureSelection(staticOptions)
        }
    }

    var body: some View {
        let bind = sduiBindKey(node)
        let opts = remoteOptions.isEmpty ? staticOptions : remoteOptions
        let def = sduiStr(node, "value", sduiStr(node, "default")).isEmpty ? (opts.first?.0 ?? "") : model.interpolate(sduiStr(node, "value", sduiStr(node, "default")))
        let cur = bind.isEmpty ? localValue : (model.state[bind] ?? def)
        let label = model.interpolate(sduiStr(node, "label", sduiStr(node, "title"))).trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 4) {
            if !label.isEmpty {
                HStack(spacing: 6) {
                    Text(label).font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: "5F574B"))
                    if optionsLoading { ProgressView().scaleEffect(0.55) }
                }
            }
            Menu {
                if opts.isEmpty {
                    Button(optionsLoading ? "加载中…" : "暂无可选项") {}
                }
                ForEach(Array(opts.enumerated()), id: \.offset) { _, pair in
                    Button(pair.1) {
                        if bind.isEmpty { localValue = pair.0 } else { model.setValue(bind, pair.0) }
                    }
                }
            } label: {
                HStack {
                    Text(opts.first(where: { $0.0 == cur })?.1 ?? (cur.isEmpty ? "请选择" : cur)).font(.system(size: 13)).foregroundColor(AijuTheme.text).lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                }
                .padding(.horizontal, 10).padding(.vertical, 11)
                .background(Color.white)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "D9CABC"), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .disabled(!sduiBool(node, "enabled", true))
        }
        .task(id: "\(optionsApi)|\(model.reloadToken)") { await loadOptions() }
    }
}

private struct SduiToggleView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel
    @State private var localValue: Bool

    init(node: [String: Any], model: SduiModel) {
        self.node = node
        self.model = model
        _localValue = State(initialValue: sduiStr(node, "value", sduiStr(node, "default", "false")).lowercased() == "true")
    }

    var body: some View {
        let bind = sduiBindKey(node)
        let def = sduiStr(node, "value", sduiStr(node, "default", "false")).lowercased() == "true"
        let cur = bind.isEmpty ? localValue : ((model.state[bind] ?? (def ? "true" : "false")).lowercased() == "true")
        let label = model.interpolate(sduiStr(node, "label", sduiStr(node, "title", "开关"))).trimmingCharacters(in: .whitespacesAndNewlines)
        HStack {
            Text(label).font(.system(size: 13)).foregroundColor(AijuTheme.text)
            Spacer()
            Toggle("", isOn: Binding(
                get: { cur },
                set: { v in if bind.isEmpty { localValue = v } else { model.setValue(bind, v ? "true" : "false") } }
            ))
            .labelsHidden()
            .disabled(!sduiBool(node, "enabled", true))
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color.white)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .onAppear {
            let bind = sduiBindKey(node)
            if !bind.isEmpty && model.state[bind] == nil {
                model.setValue(bind, sduiStr(node, "value", sduiStr(node, "default", "false")))
            }
        }
    }
}

private struct SduiProgressView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel

    var body: some View {
        let bind = sduiBindKey(node)
        let raw = bind.isEmpty ? model.interpolate(sduiStr(node, "value", sduiStr(node, "default"))) : model.value(bind, default: sduiStr(node, "value", sduiStr(node, "default")))
        let num = Double(raw.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let p = max(0, min(1, num > 1 ? num / 100.0 : num))
        let pct = Int((p * 100).rounded())
        let label = model.interpolate(sduiStr(node, "label", sduiStr(node, "title"))).trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                if !label.isEmpty {
                    Text(label).font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: "5F574B"))
                }
                Spacer()
                Text("\(pct)%").font(.system(size: 11.5, weight: .bold)).foregroundColor(Color(hex: "7A5A42"))
            }
            ProgressView(value: p)
                .progressViewStyle(.linear)
                .tint(Color(hex: "E85D2A"))
        }
    }
}

private struct SduiImageView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel

    var body: some View {
        let rawUrl = model.interpolate(sduiStr(node, "url", sduiStr(node, "src"))).trimmingCharacters(in: .whitespacesAndNewlines)
        let url = URL(string: rawUrl.isEmpty ? "" : model.api.resolveUrl(rawUrl))
        let height = CGFloat(max(60, min(600, sduiInt(node, "height", 180))))
        let caption = model.interpolate(sduiStr(node, "caption")).trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 4) {
            ZStack {
                Color(hex: "F3EEE5")
                if let u = url {
                    AsyncImage(url: u) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        case .failure:
                            Text("图片加载失败").font(.system(size: 12)).foregroundColor(Color(hex: "7A6A5B"))
                        default:
                            Text("图片加载中…").font(.system(size: 12)).foregroundColor(Color(hex: "7A6A5B"))
                        }
                    }
                } else {
                    Text("未配置图片").font(.system(size: 12)).foregroundColor(Color(hex: "7A6A5B"))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
            if !caption.isEmpty {
                Text(caption).font(.system(size: 11)).foregroundColor(Color(hex: "7A6A5B"))
            }
        }
    }
}

private struct SduiAdminModelsView: View {
    @ObservedObject var model: SduiModel
    @State private var groups: [String: Any] = [:]
    @State private var loading = true
    @State private var error = ""
    @State private var reloadTick = 0

    private let preferred = ["llm", "llm_outline", "llm_body", "vision", "image", "tts", "asr", "happywan", "aimasker", "mediakit", "videorepair", "tecmz"]

    private func load() async {
        loading = true
        error = ""
        defer { loading = false }
        do {
            let r = try await model.api.adminModels()
            groups = (r["groups"] as? [String: Any]) ?? [:]
        } catch {
            self.error = (error as? VoiceApiError)?.message ?? error.localizedDescription
            groups = [:]
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if loading {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在读取服务器模型配置…").font(.system(size: 12.5)).foregroundColor(Color(hex: "7A6A5B"))
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            } else if !error.isEmpty && groups.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    Text("模型配置读取失败").font(.system(size: 14, weight: .bold)).foregroundColor(AijuTheme.text)
                    Text(error).font(.system(size: 12)).foregroundColor(Color(hex: "B3261E"))
                    Button("重试") { reloadTick += 1 }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(AijuTheme.text)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Color.white)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .buttonStyle(.plain)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                let avail = Array(groups.keys)
                let keys = preferred.filter { avail.contains($0) } + avail.filter { !preferred.contains($0) }.sorted()
                HStack(spacing: 8) {
                    Text("共 \(keys.count) 个模型分组 · 网页端配置实时同步")
                        .font(.system(size: 11.5, weight: .bold)).foregroundColor(Color(hex: "7A5A42"))
                    Spacer()
                    Button("刷新") { reloadTick += 1 }
                        .font(.system(size: 11, weight: .bold)).foregroundColor(AijuTheme.text)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.white)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .buttonStyle(.plain)
                }
                ForEach(keys, id: \.self) { key in
                    let o = (groups[key] as? [String: Any]) ?? [:]
                    let label = sduiStr(o, "label", key).trimmingCharacters(in: .whitespacesAndNewlines)
                    let provider = sduiStr(o, "provider").trimmingCharacters(in: .whitespacesAndNewlines)
                    let baseUrl = sduiStr(o, "base_url").trimmingCharacters(in: .whitespacesAndNewlines)
                    let modelName = sduiStr(o, "model").trimmingCharacters(in: .whitespacesAndNewlines)
                    let keySet = sduiBool(o, "api_key_set", false)
                    let rawTimeout = sduiStr(o, "timeout").trimmingCharacters(in: .whitespacesAndNewlines)
                    let timeoutRaw = rawTimeout.hasSuffix(".0") ? String(rawTimeout.dropLast(2)) : rawTimeout
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(label.isEmpty ? key : label).font(.system(size: 14, weight: .bold)).foregroundColor(AijuTheme.text)
                            Spacer()
                            Text(keySet ? "Key 已配置" : "Key 未配置")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(keySet ? Color(hex: "2E7D32") : Color(hex: "E65100"))
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background((keySet ? Color(hex: "E8F5E9") : Color(hex: "FFF3E0")))
                                .clipShape(Capsule())
                        }
                        if !provider.isEmpty {
                            Text("商家：\(sduiProviderLabel(provider))").font(.system(size: 12)).foregroundColor(Color(hex: "5F574B"))
                        }
                        Text("接口地址：\(baseUrl.isEmpty ? "未配置" : baseUrl)").font(.system(size: 12)).foregroundColor(Color(hex: "5F574B"))
                        Text("模型名：\(modelName.isEmpty ? "未配置" : modelName)").font(.system(size: 12)).foregroundColor(Color(hex: "5F574B"))
                        if !timeoutRaw.isEmpty {
                            Text("超时：\(timeoutRaw) 秒").font(.system(size: 12)).foregroundColor(Color(hex: "5F574B"))
                        }
                    }
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .task(id: reloadTick) { await load() }
    }
}

private struct SduiPagedListView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel
    @State private var items: [[String: Any]] = []
    @State private var loading = true
    @State private var error = ""
    @State private var page = 0
    @State private var reloadTick = 0

    private var source: String {
        model.interpolate(sduiStr(node, "source", sduiStr(node, "api", sduiStr(node, "url")))).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func load() async {
        loading = true
        error = ""
        let src = source
        if src.isEmpty {
            loading = false
            error = "未配置列表数据源"
            return
        }
        let method = sduiStr(node, "method", "GET").uppercased()
        do {
            let res = try await model.api.sduiRequest(src, method: method, body: nil)
            items = sduiExtractArray(res, dataPath: sduiStr(node, "data_path"))
            page = 0
        } catch {
            self.error = (error as? VoiceApiError)?.message ?? error.localizedDescription
            items = []
        }
        loading = false
    }

    private func itemState(_ item: [String: Any]) -> [String: String] {
        var st = model.state
        sduiStateFlatten(value: item, prefix: "", into: &st)
        if (st["title"] ?? "").isEmpty { st["title"] = sduiStr(item, "title", sduiStr(item, "name", sduiStr(item, "label"))) }
        if (st["subtitle"] ?? "").isEmpty { st["subtitle"] = sduiStr(item, "subtitle", sduiStr(item, "desc", sduiStr(item, "description"))) }
        return st
    }

    var body: some View {
        let title = model.interpolate(sduiStr(node, "title")).trimmingCharacters(in: .whitespacesAndNewlines)
        let pageSize = max(1, min(50, sduiInt(node, "page_size", 10)))
        let totalPages = max(1, (items.count + pageSize - 1) / pageSize)
        let safePage = min(max(0, page), totalPages - 1)
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text((title.isEmpty ? "" : "\(title) · ") + "共 \(items.count) 条")
                    .font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: "7A5A42"))
                Spacer()
                Button("刷新") { reloadTick += 1 }
                    .font(.system(size: 11, weight: .bold)).foregroundColor(AijuTheme.text)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .buttonStyle(.plain)
            }
            if loading {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在读取列表…").font(.system(size: 12)).foregroundColor(Color(hex: "7A6A5B"))
                }
                .padding(.vertical, 8)
            } else if !error.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("列表读取失败：\(error)").font(.system(size: 12)).foregroundColor(Color(hex: "9A2E1B"))
                    Button("重试") { reloadTick += 1 }
                        .font(.system(size: 11, weight: .semibold)).foregroundColor(AijuTheme.text)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.white)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .buttonStyle(.plain)
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(hex: "FFF4F0"))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "E9B7A8"), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            } else if items.isEmpty {
                Text(model.interpolate(sduiStr(node, "empty_text", "暂无数据")))
                    .font(.system(size: 12)).foregroundColor(Color(hex: "7A6A5B"))
            } else {
                let start = safePage * pageSize
                let pageItems = Array(items.dropFirst(start).prefix(pageSize))
                ForEach(Array(pageItems.enumerated()), id: \.offset) { idx, item in
                    let st = itemState(item)
                    let titleTpl = sduiStr(node, "title_template", "{{title}}")
                    let subTpl = sduiStr(node, "subtitle_template", "{{subtitle}}")
                    let itemTitle = sduiInterpolate(titleTpl, state: st).trimmingCharacters(in: .whitespacesAndNewlines)
                    let itemSub = sduiInterpolate(subTpl, state: st).trimmingCharacters(in: .whitespacesAndNewlines)
                    let actionObj = sduiResolveItemAction(node: node, item: item, state: st, model: model)
                    let actionButtons = sduiObjects(node["item_actions"])
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(itemTitle.isEmpty ? "第 \(start + idx + 1) 项" : itemTitle)
                                .font(.system(size: 13, weight: .semibold)).foregroundColor(AijuTheme.text)
                            if !itemSub.isEmpty {
                                Text(itemSub).font(.system(size: 11.5)).foregroundColor(Color(hex: "7A6A5B"))
                            }
                        }
                        if !actionButtons.isEmpty {
                            HStack(spacing: 6) {
                                ForEach(Array(actionButtons.enumerated()), id: \.offset) { _, actTpl in
                                    let resolved = model.resolveObject(actTpl, state: st)
                                    let rawLabel = sduiStr(actTpl, "label", sduiStr(actTpl, "text", "操作"))
                                    let label = sduiInterpolate(rawLabel, state: st).trimmingCharacters(in: .whitespacesAndNewlines)
                                    Button(label.isEmpty ? "操作" : label) {
                                        Task { await model.runAction(resolved) }
                                    }
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(AijuTheme.text)
                                    .padding(.horizontal, 9).padding(.vertical, 5)
                                    .background(Color(hex: "FFF8F2"))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(11).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if let act = actionObj { Task { await model.runAction(act) } }
                    }
                }
                if totalPages > 1 {
                    HStack(spacing: 8) {
                        Button("上一页") { if safePage > 0 { page = safePage - 1 } }
                            .disabled(safePage <= 0)
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("第 \(safePage + 1) / \(totalPages) 页")
                            .font(.system(size: 11.5)).foregroundColor(Color(hex: "7A6A5B"))
                            .frame(maxWidth: .infinity)
                        Button("下一页") { if safePage + 1 < totalPages { page = safePage + 1 } }
                            .disabled(safePage + 1 >= totalPages)
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .padding(.top, 4)
                }
            }
        }
        .task(id: "\(source)|\(reloadTick)|\(model.reloadToken)") { await load() }
    }
}

private struct SduiFormView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel
    @State private var submitting = false
    @State private var resultText = ""

    private func submit() async {
        if submitting { return }
        submitting = true
        resultText = ""
        defer { submitting = false }
        let apiPath = model.interpolate(sduiStr(node, "api", sduiStr(node, "submit_api", sduiStr(node, "submit_url")))).trimmingCharacters(in: .whitespacesAndNewlines)
        let method = sduiStr(node, "method", "POST").uppercased()
        let successMsg = model.interpolate(sduiStr(node, "success_message", "提交成功")).trimmingCharacters(in: .whitespacesAndNewlines)
        let resultBind = sduiStr(node, "result_bind").trimmingCharacters(in: .whitespacesAndNewlines)
        let resultField = sduiStr(node, "result_message_field").trimmingCharacters(in: .whitespacesAndNewlines)
        if apiPath.isEmpty {
            await model.runAction(node)
            return
        }
        var payload: [String: Any]? = nil
        if method != "GET" && method != "HEAD" { payload = model.resolveBody(node) }
        do {
            let res = try await model.api.sduiRequest(apiPath, method: method, body: payload)
            if !resultBind.isEmpty { model.applyApiResult(resultBind, res) }
            if sduiBool(node, "refresh", false) || sduiBool(node, "reload", false) { model.reloadToken += 1 }
            var summary = ""
            if !resultField.isEmpty {
                summary = sduiStr(res, resultField).trimmingCharacters(in: .whitespacesAndNewlines)
                if summary.isEmpty, let data = res["data"] as? [String: Any] {
                    summary = sduiStr(data, resultField).trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            let msg = summary.isEmpty ? (successMsg.isEmpty ? "提交成功" : successMsg) : summary
            resultText = msg
            model.showToast(msg)
        } catch {
            let m = (error as? VoiceApiError)?.message ?? error.localizedDescription
            resultText = "失败：\(m)"
            model.showToast("失败：\(m)")
        }
    }

    var body: some View {
        let title = model.interpolate(sduiStr(node, "title")).trimmingCharacters(in: .whitespacesAndNewlines)
        let label = model.interpolate(sduiStr(node, "submit_label", sduiStr(node, "button", "提交"))).trimmingCharacters(in: .whitespacesAndNewlines)
        let showResult = sduiBool(node, "show_result", true)
        VStack(alignment: .leading, spacing: 8) {
            if !title.isEmpty {
                Text(title).font(.system(size: 14, weight: .bold)).foregroundColor(AijuTheme.text)
            }
            SduiComponentList(nodes: sduiObjects(node["components"]), model: model)
            Button {
                Task { await submit() }
            } label: {
                Text(submitting ? "提交中…" : (label.isEmpty ? "提交" : label))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Color(hex: "E85D2A"))
                    .clipShape(RoundedRectangle(cornerRadius: 11))
            }
            .buttonStyle(.plain)
            .disabled(submitting)
            if showResult && !resultText.isEmpty {
                Text(resultText)
                    .font(.system(size: 11.5))
                    .foregroundColor(resultText.hasPrefix("失败") ? Color(hex: "B3261E") : Color(hex: "1F6B49"))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .modifier(SduiCardModifier())
    }
}

private func sduiFindKey(_ value: Any, keys: [String], depth: Int = 0) -> Any? {
    if depth > 6 { return nil }
    if let o = value as? [String: Any] {
        for k in keys {
            if let v = o[k], !(v is NSNull) { return v }
        }
        for (_, v) in o {
            if let f = sduiFindKey(v, keys: keys, depth: depth + 1) { return f }
        }
    } else if let a = value as? [Any] {
        for v in a {
            if let f = sduiFindKey(v, keys: keys, depth: depth + 1) { return f }
        }
    }
    return nil
}

private func sduiApiErrorText(_ res: [String: Any], fallback: String = "请求失败") -> String {
    if let s = res["detail"] as? String, !s.isEmpty { return s }
    if let s = res["message"] as? String, !s.isEmpty { return s }
    if let s = res["error"] as? String, !s.isEmpty { return s }
    if let d = res["data"] as? [String: Any] {
        if let s = d["detail"] as? String, !s.isEmpty { return s }
        if let s = d["message"] as? String, !s.isEmpty { return s }
        if let s = d["error"] as? String, !s.isEmpty { return s }
    }
    return fallback
}

private struct SduiUploadView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showFile = false
    @State private var uploading = false
    @State private var progress = 0
    @State private var errorText = ""
    @State private var urls: [String] = []
    @State private var names: [String] = []

    private var accept: String {
        let t = sduiStr(node, "type").lowercased()
        let a = sduiStr(node, "accept", "").lowercased()
        if !a.isEmpty { return a }
        if t.contains("image") { return "image" }
        if t.contains("video") { return "video" }
        if t.contains("audio") { return "audio" }
        return "media"
    }

    private var maxCount: Int {
        if sduiBool(node, "multiple", false) { return max(1, min(9, sduiInt(node, "max_count", 9))) }
        return 1
    }

    private var isAudio: Bool { accept == "audio" }
    private var isImage: Bool { accept == "image" }
    private var pickerFilter: PHPickerFilter {
        if accept == "image" { return .images }
        if accept == "video" { return .videos }
        return .any(of: [.images, .videos])
    }
    private var allowedTypes: [UTType] {
        if accept == "image" { return [.image] }
        if accept == "video" { return [.movie] }
        if accept == "audio" { return [.audio] }
        return [.image, .movie, .audio]
    }

    private var bindKey: String { sduiBindKey(node) }
    private var urlBind: String {
        let explicit = sduiStr(node, "url_bind")
        if !explicit.isEmpty { return explicit }
        return bindKey.isEmpty ? "" : bindKey + "_url"
    }
    private var listBind: String { sduiStr(node, "list_bind") }
    private var namesBind: String {
        let n = sduiStr(node, "names_bind")
        return n.isEmpty ? (bindKey.isEmpty ? "" : bindKey + "_names") : n
    }

    private func applyState() {
        if !bindKey.isEmpty { model.setValue(bindKey, names.last ?? "") }
        if !urlBind.isEmpty { model.setValue(urlBind, urls.first ?? "") }
        if !listBind.isEmpty { model.setValue(listBind, sduiJsonString(urls)) }
        if !namesBind.isEmpty { model.setValue(namesBind, sduiJsonString(names)) }
        let textBind = sduiStr(node, "text_bind").trimmingCharacters(in: .whitespacesAndNewlines)
        if !textBind.isEmpty { model.setValue(textBind, urls.joined(separator: "\n")) }
        model.reloadToken += 1
    }

    private func uploadItem(data: Data, name: String, mime: String) async throws -> VoiceUpload {
        if accept == "image" {
            return try await model.api.uploadImage(data: data, name: name, mime: mime)
        }
        return try await model.api.uploadMedia(data: data, name: name, mime: mime) { pct in
            Task { @MainActor in progress = pct }
        }
    }

    private func finishUpload(_ up: VoiceUpload) {
        if maxCount <= 1 {
            urls = [up.url]
            names = [up.name]
        } else {
            if !urls.contains(up.url) {
                urls.append(up.url)
                names.append(up.name)
            }
        }
        applyState()
    }

    private func runUploadedActions() async {
        let actions = sduiObjects(node["on_uploaded"])
        if !actions.isEmpty { await model.runInitial(actions) }
    }

    private func requireLogin() -> Bool {
        if model.api.hasToken { return true }
        model.showToast("请先登录后上传")
        model.onShowLogin?()
        return false
    }

    private func handlePicker() async {
        guard !pickerItems.isEmpty else { return }
        guard requireLogin() else { pickerItems = []; return }
        let selected = pickerItems
        pickerItems = []
        uploading = true
        errorText = ""
        defer { uploading = false }
        for (idx, item) in selected.enumerated() {
            do {
                guard urls.count < maxCount else { break }
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    errorText = "第 \(idx + 1) 个文件读取失败"
                    continue
                }
                let types = item.supportedContentTypes
                let mime = types.first?.preferredMIMEType ?? (isImage ? "image/jpeg" : "application/octet-stream")
                let ext = types.first?.preferredFilenameExtension ?? (isImage ? "jpg" : "mp4")
                let prefix = sduiStr(node, "name_prefix", accept == "image" ? "image" : "media")
                let name = "\(prefix)_\(Int(Date().timeIntervalSince1970 * 1000))_\(idx).\(ext)"
                let up = try await uploadItem(data: data, name: name, mime: mime)
                finishUpload(up)
                await runUploadedActions()
            } catch {
                errorText = "上传失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)"
                model.showToast(errorText)
            }
        }
        progress = 0
    }

    private func handleFile(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let err):
            errorText = "选择文件失败：\(err.localizedDescription)"
        case .success(let fileUrl):
            guard requireLogin() else { return }
            uploading = true
            errorText = ""
            Task { @MainActor in
                let scoped = fileUrl.startAccessingSecurityScopedResource()
                defer {
                    if scoped { fileUrl.stopAccessingSecurityScopedResource() }
                    uploading = false
                    progress = 0
                }
                do {
                    let data = try Data(contentsOf: fileUrl)
                    let rawName = fileUrl.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
                    let name = rawName.isEmpty ? "\(accept)_\(Int(Date().timeIntervalSince1970 * 1000)).bin" : rawName
                    let mime = UTType(filenameExtension: fileUrl.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
                    let up = try await uploadItem(data: data, name: name, mime: mime)
                    finishUpload(up)
                    await runUploadedActions()
                    model.showToast("已上传：\(up.name)")
                } catch {
                    errorText = "上传失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)"
                    model.showToast(errorText)
                }
            }
        }
    }

    private func clearUploaded() {
        urls = []
        names = []
        if !bindKey.isEmpty { model.setValue(bindKey, "") }
        if !urlBind.isEmpty { model.setValue(urlBind, "") }
        if !listBind.isEmpty { model.setValue(listBind, "[]") }
        if !namesBind.isEmpty { model.setValue(namesBind, "[]") }
        let textBind = sduiStr(node, "text_bind").trimmingCharacters(in: .whitespacesAndNewlines)
        if !textBind.isEmpty { model.setValue(textBind, "") }
        model.reloadToken += 1
    }

    var body: some View {
        let label = model.interpolate(sduiStr(node, "label", sduiStr(node, "title"))).trimmingCharacters(in: .whitespacesAndNewlines)
        let hint = model.interpolate(sduiStr(node, "hint", sduiStr(node, "subtitle"))).trimmingCharacters(in: .whitespacesAndNewlines)
        let actionText = sduiStr(node, "action_label", "").trimmingCharacters(in: .whitespacesAndNewlines)
        let clearLabel = model.interpolate(sduiStr(node, "clear_label", "清空")).trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 7) {
            if !label.isEmpty {
                Text(label).font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: "5F574B"))
            }
            if !hint.isEmpty {
                Text(hint).font(.system(size: 11)).foregroundColor(Color(hex: "7A6A5B")).fixedSize(horizontal: false, vertical: true)
            }
            if !isAudio {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: maxCount, matching: pickerFilter, photoLibrary: .shared()) {
                    HStack(spacing: 7) {
                        Image(systemName: isImage ? "photo.on.rectangle.angled" : "film").font(.system(size: 15))
                        Text(uploading ? "上传中 \(progress)%…" : (actionText.isEmpty ? (urls.isEmpty ? "从相册选择" : "继续添加") : actionText))
                            .font(.system(size: 12.5, weight: .bold))
                    }
                    .foregroundColor(AijuTheme.text)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(hex: "FAF5EE"))
                    .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color(hex: "D9CABC"), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    .clipShape(RoundedRectangle(cornerRadius: 11))
                }
                .disabled(uploading || urls.count >= maxCount)
                .onChange(of: pickerItems) { _ in
                    Task { await handlePicker() }
                }
            }
            Button {
                if !uploading { showFile = true }
            } label: {
                Text(isAudio ? (uploading ? "上传中 \(progress)%…" : "选择音频文件") : "从文件选择")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AijuTheme.text)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .disabled(uploading || urls.count >= maxCount)
            if uploading {
                ProgressView(value: Double(max(0, min(100, progress))), total: 100).tint(Color(hex: "E85D2A"))
            }
            if !urls.isEmpty {
                if isImage {
                    AsyncImage(url: URL(string: model.api.resolveUrl(urls.first ?? ""))) { phase in
                        if let img = phase.image {
                            img.resizable().scaledToFill()
                        } else {
                            Color(hex: "F3EEE5")
                        }
                    }
                    .frame(height: 120)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                Text("已上传 \(urls.count) 个文件：\((names.last ?? urls.last ?? ""))")
                    .font(.system(size: 11)).foregroundColor(Color(hex: "1F6B49")).lineLimit(2)
                Button(clearLabel.isEmpty ? "清空" : clearLabel) { clearUploaded() }
                    .font(.system(size: 11, weight: .semibold)).foregroundColor(Color(hex: "9A2E1B"))
                    .buttonStyle(.plain)
            } else if !sduiStr(node, "placeholder", "").isEmpty {
                Text(model.interpolate(sduiStr(node, "placeholder"))).font(.system(size: 11)).foregroundColor(Color(hex: "7A6A5B"))
            }
            if !errorText.isEmpty {
                Text(errorText).font(.system(size: 11)).foregroundColor(Color(hex: "B3261E"))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .fileImporter(isPresented: $showFile, allowedContentTypes: allowedTypes) { result in handleFile(result) }
    }
}

private struct SduiVideoPlayerView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel

    private var resolved: String {
        let bind = sduiStr(node, "bind", "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawTpl = sduiStr(node, "url", sduiStr(node, "src", ""))
        let raw: String
        if !rawTpl.isEmpty { raw = model.interpolate(rawTpl) } else if !bind.isEmpty { raw = model.value(bind) } else { raw = "" }
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? "" : model.api.resolveUrl(clean)
    }

    var body: some View {
        let u = resolved
        let height = CGFloat(max(120, min(520, sduiInt(node, "height", 200))))
        let caption = model.interpolate(sduiStr(node, "caption")).trimmingCharacters(in: .whitespacesAndNewlines)
        if !u.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                DemoVideoPlayerView(urlString: u)
                if !caption.isEmpty {
                    Text(caption).font(.system(size: 11)).foregroundColor(Color(hex: "7A6A5B"))
                }
                if sduiBool(node, "show_actions", true) {
                    HStack(spacing: 8) {
                        Button("打开 / 下载") {
                            if let url = URL(string: u) {
                                Task { @MainActor in UIApplication.shared.open(url, options: [:], completionHandler: nil) }
                            }
                        }
                        .font(.system(size: 11.5, weight: .bold)).foregroundColor(.white)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Color(hex: "E85D2A")).clipShape(RoundedRectangle(cornerRadius: 8))
                        Button("复制地址") {
                            UIPasteboard.general.string = u
                            model.showToast("地址已复制")
                        }
                        .font(.system(size: 11.5, weight: .bold)).foregroundColor(AijuTheme.text)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Color.white).overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        } else if !sduiStr(node, "empty_text", "").isEmpty {
            Text(model.interpolate(sduiStr(node, "empty_text"))).font(.system(size: 12)).foregroundColor(Color(hex: "7A6A5B"))
        }
    }
}

private struct SduiAudioPlayerView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel
    @State private var player: AVPlayer?
    @State private var playing = false
    @State private var currentUrl = ""

    private var resolved: String {
        let bind = sduiStr(node, "bind", "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawTpl = sduiStr(node, "url", sduiStr(node, "src", ""))
        let raw: String
        if !rawTpl.isEmpty { raw = model.interpolate(rawTpl) } else if !bind.isEmpty { raw = model.value(bind) } else { raw = "" }
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? "" : model.api.resolveUrl(clean)
    }

    private func toggle(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        if currentUrl != urlString {
            player?.pause()
            player = AVPlayer(url: url)
            currentUrl = urlString
            playing = false
        }
        if playing {
            player?.pause()
            playing = false
        } else {
            player?.play()
            playing = true
        }
    }

    var body: some View {
        let u = resolved
        let label = model.interpolate(sduiStr(node, "label")).trimmingCharacters(in: .whitespacesAndNewlines)
        if !u.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                if !label.isEmpty {
                    Text(label).font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: "5F574B"))
                }
                HStack(spacing: 8) {
                    Button {
                        toggle(u)
                    } label: {
                        Text(playing ? "暂停播放" : "播放音频")
                            .font(.system(size: 12.5, weight: .bold)).foregroundColor(.white)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(Color(hex: "E85D2A")).clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)
                    if sduiBool(node, "show_actions", true) {
                        Button("打开 / 下载") {
                            if let url = URL(string: u) {
                                Task { @MainActor in UIApplication.shared.open(url, options: [:], completionHandler: nil) }
                            }
                        }
                        .font(.system(size: 11.5, weight: .bold)).foregroundColor(AijuTheme.text)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(Color.white).overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .onChange(of: u) { _ in
                player?.pause()
                player = nil
                playing = false
                currentUrl = ""
            }
            .onDisappear { player?.pause(); playing = false }
        }
    }
}

private struct SduiAsyncJobView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel
    @State private var running = false
    @State private var cancelled = false
    @State private var progress = 0
    @State private var statusText = ""
    @State private var errorText = ""
    @State private var jobId = ""

    private func cancelJob() {
        cancelled = true
        let cancelApi = model.interpolate(sduiStr(node, "cancel_api", "")).trimmingCharacters(in: .whitespacesAndNewlines)
        if !cancelApi.isEmpty {
            let method = sduiStr(node, "cancel_method", "POST").uppercased()
            let body = (method == "GET" || method == "HEAD") ? nil : model.resolveBody(node, bodyKey: "cancel_body", allowStateFallback: false)
            Task { _ = try? await model.api.sduiRequest(cancelApi, method: method, body: body) }
        }
        running = false
        statusText = model.interpolate(sduiStr(node, "cancelled_text", "已停止任务")).trimmingCharacters(in: .whitespacesAndNewlines)
        model.showToast(statusText.isEmpty ? "已停止任务" : statusText)
    }

    private func runJob() async {
        if running { return }
        if !model.api.hasToken {
            model.showToast("请先登录后使用")
            model.onShowLogin?()
            return
        }
        let startPath = model.interpolate(sduiStr(node, "start_api", "")).trimmingCharacters(in: .whitespacesAndNewlines)
        if startPath.isEmpty { model.showToast("未配置任务接口"); return }
        running = true
        cancelled = false
        progress = 0
        errorText = ""
        jobId = ""
        statusText = model.interpolate(sduiStr(node, "starting_text", "正在提交任务…")).trimmingCharacters(in: .whitespacesAndNewlines)
        let startMethod = sduiStr(node, "start_method", "POST").uppercased()
        let startBody = (startMethod == "GET" || startMethod == "HEAD") ? nil : model.resolveBody(node, bodyKey: "start_body", allowStateFallback: false)
        do {
            let res = try await model.api.sduiRequest(startPath, method: startMethod, body: startBody)
            if let ok = res["success"] as? Bool, !ok {
                throw VoiceApiError(sduiApiErrorText(res, fallback: "任务提交失败"))
            }
            let jobPath = sduiStr(node, "job_id_path").trimmingCharacters(in: .whitespacesAndNewlines)
            var jid = ""
            if !jobPath.isEmpty { jid = sduiAnyString(sduiValueAtPath(res, jobPath)).trimmingCharacters(in: .whitespacesAndNewlines) }
            if jid.isEmpty { jid = sduiAnyString(sduiFindKey(res, keys: ["job_id", "task_id", "taskId", "jid"])).trimmingCharacters(in: .whitespacesAndNewlines) }
            if jid.isEmpty { throw VoiceApiError("服务器没有返回任务编号") }
            jobId = jid
            let jobBind = sduiStr(node, "job_bind").trimmingCharacters(in: .whitespacesAndNewlines)
            if !jobBind.isEmpty { model.setValue(jobBind, jid) }
            let startMsg = model.interpolate(sduiStr(node, "start_success_message", "任务已提交，正在处理…")).trimmingCharacters(in: .whitespacesAndNewlines)
            if !startMsg.isEmpty { statusText = startMsg }
            let statusTpl = sduiStr(node, "status_api", "").trimmingCharacters(in: .whitespacesAndNewlines)
            if statusTpl.isEmpty {
                progress = 100
                running = false
                statusText = model.interpolate(sduiStr(node, "success_message", "任务完成")).trimmingCharacters(in: .whitespacesAndNewlines)
                model.showToast(statusText.isEmpty ? "任务完成" : statusText)
                return
            }
            let maxPolls = max(1, sduiInt(node, "max_polls", 180))
            let interval = max(300, sduiInt(node, "poll_interval_ms", 2000))
            let maxErrors = max(1, sduiInt(node, "max_errors", 5))
            let configuredSuccess = sduiStringList(node["success_values"])
            let successVals = Set((configuredSuccess.isEmpty ? ["SUCCESS", "SUCCEEDED", "DONE", "COMPLETED", "FINISH", "FINISHED"] : configuredSuccess).map { $0.uppercased() })
            let configuredFail = sduiStringList(node["fail_values"])
            let failVals = Set((configuredFail.isEmpty ? ["FAILED", "FAIL", "ERROR", "CANCELLED", "CANCELED", "STOPPED"] : configuredFail).map { $0.uppercased() })
            var consecutiveErrors = 0
            for _ in 0..<maxPolls {
                if cancelled || Task.isCancelled {
                    running = false
                    statusText = model.interpolate(sduiStr(node, "cancelled_text", "已停止任务"))
                    return
                }
                try? await Task.sleep(nanoseconds: UInt64(interval) * 1_000_000)
                if cancelled || Task.isCancelled {
                    running = false
                    statusText = model.interpolate(sduiStr(node, "cancelled_text", "已停止任务"))
                    return
                }
                let statusPath = model.interpolate(statusTpl).trimmingCharacters(in: .whitespacesAndNewlines)
                let statusMethod = sduiStr(node, "status_method", "GET").uppercased()
                let statusBody = (statusMethod == "GET" || statusMethod == "HEAD") ? nil : model.resolveBody(node, bodyKey: "status_body", allowStateFallback: false)
                let stRes: [String: Any]
                do {
                    stRes = try await model.api.sduiRequest(statusPath, method: statusMethod, body: statusBody)
                    consecutiveErrors = 0
                } catch {
                    consecutiveErrors += 1
                    if consecutiveErrors >= maxErrors { throw error }
                    continue
                }
                let statusPathExplicit = sduiStr(node, "status_path").trimmingCharacters(in: .whitespacesAndNewlines)
                var stRaw = ""
                if !statusPathExplicit.isEmpty { stRaw = sduiAnyString(sduiValueAtPath(stRes, statusPathExplicit)) }
                if stRaw.isEmpty { stRaw = sduiAnyString(sduiFindKey(stRes, keys: ["status", "state", "phase"])) }
                let st = stRaw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                let pPath = sduiStr(node, "progress_path").trimmingCharacters(in: .whitespacesAndNewlines)
                let pVal: Any? = pPath.isEmpty ? sduiFindKey(stRes, keys: ["provider_progress", "progress", "percent", "percentage"]) : sduiValueAtPath(stRes, pPath)
                let pStr = sduiAnyString(pVal).trimmingCharacters(in: .whitespacesAndNewlines)
                if let pn = Double(pStr) {
                    let pp = (pn > 0 && pn <= 1) ? pn * 100 : pn
                    progress = max(progress, max(0, min(100, Int(pp.rounded()))))
                }
                let progBind = sduiStr(node, "progress_bind").trimmingCharacters(in: .whitespacesAndNewlines)
                if !progBind.isEmpty { model.setValue(progBind, String(progress)) }
                let stateBind = sduiStr(node, "status_bind").trimmingCharacters(in: .whitespacesAndNewlines)
                if !stateBind.isEmpty { model.setValue(stateBind, st) }
                if successVals.contains(st) {
                    let urlPath = sduiStr(node, "result_url_path").trimmingCharacters(in: .whitespacesAndNewlines)
                    var rawUrl = ""
                    if !urlPath.isEmpty { rawUrl = sduiAnyString(sduiValueAtPath(stRes, urlPath)) }
                    if rawUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        rawUrl = sduiAnyString(sduiFindKey(stRes, keys: ["video_url", "output_url", "result_url", "url", "video", "output", "audio_url"]))
                    }
                    rawUrl = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
                    if rawUrl.isEmpty && sduiBool(node, "result_required", true) {
                        throw VoiceApiError("任务完成但没有返回结果地址")
                    }
                    if !rawUrl.isEmpty {
                        let full = model.api.resolveUrl(rawUrl)
                        let resultBind = sduiStr(node, "result_bind").trimmingCharacters(in: .whitespacesAndNewlines)
                        if !resultBind.isEmpty { model.setValue(resultBind, full) }
                    }
                    progress = 100
                    let okMsg = model.interpolate(sduiStr(node, "success_message", "任务完成")).trimmingCharacters(in: .whitespacesAndNewlines)
                    statusText = okMsg.isEmpty ? "任务完成" : okMsg
                    running = false
                    if !okMsg.isEmpty { model.showToast(okMsg) }
                    if let onSuccess = node["on_success"] as? [String: Any] { await model.runAction(onSuccess) }
                    return
                }
                if !st.isEmpty && failVals.contains(st) {
                    let msg = sduiAnyString(sduiFindKey(stRes, keys: ["error", "detail", "message"]))
                    throw VoiceApiError(msg.isEmpty ? "任务处理失败" : msg)
                }
                let runningTpl = sduiStr(node, "running_text", "任务处理中…")
                let runningMsg = model.interpolate(runningTpl).trimmingCharacters(in: .whitespacesAndNewlines)
                let serverMsg = sduiAnyString(sduiFindKey(stRes, keys: ["message"]))
                statusText = serverMsg.isEmpty ? runningMsg : serverMsg
            }
            throw VoiceApiError(model.interpolate(sduiStr(node, "timeout_message", "任务超时，请稍后重试")))
        } catch {
            running = false
            let msg = (error as? VoiceApiError)?.message ?? error.localizedDescription
            errorText = "失败：\(msg)"
            statusText = errorText
            model.showToast(errorText)
        }
    }

    var body: some View {
        let title = model.interpolate(sduiStr(node, "title")).trimmingCharacters(in: .whitespacesAndNewlines)
        let subtitle = model.interpolate(sduiStr(node, "subtitle")).trimmingCharacters(in: .whitespacesAndNewlines)
        let startLabel = model.interpolate(sduiStr(node, "start_label", "开始生成")).trimmingCharacters(in: .whitespacesAndNewlines)
        let runningLabel = model.interpolate(sduiStr(node, "running_label", "处理中…")).trimmingCharacters(in: .whitespacesAndNewlines)
        let cancelLabel = model.interpolate(sduiStr(node, "cancel_label", "停止生成")).trimmingCharacters(in: .whitespacesAndNewlines)
        let showProgress = sduiBool(node, "show_progress", true)
        VStack(alignment: .leading, spacing: 8) {
            if !title.isEmpty {
                Text(title).font(.system(size: 14, weight: .bold)).foregroundColor(AijuTheme.text)
            }
            if !subtitle.isEmpty {
                Text(subtitle).font(.system(size: 11.5)).foregroundColor(Color(hex: "7A6A5B")).fixedSize(horizontal: false, vertical: true)
            }
            if showProgress && (running || progress > 0) {
                ProgressView(value: Double(max(0, min(100, progress))), total: 100).tint(Color(hex: "E85D2A"))
            }
            if !statusText.isEmpty {
                Text(statusText)
                    .font(.system(size: 12))
                    .foregroundColor(errorText.isEmpty ? Color(hex: "7A6A5B") : Color(hex: "B3261E"))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                Task { await runJob() }
            } label: {
                Text(running ? (runningLabel.isEmpty ? "处理中…" : runningLabel) : (startLabel.isEmpty ? "开始生成" : startLabel))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(running ? Color(hex: "C9B8A8") : Color(hex: "E85D2A"))
                    .clipShape(RoundedRectangle(cornerRadius: 11))
            }
            .buttonStyle(.plain)
            .disabled(running)
            if running {
                Button(cancelLabel.isEmpty ? "停止生成" : cancelLabel) { cancelJob() }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AijuTheme.text)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Color.white)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "E7D9CA"), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .onDisappear { cancelled = true }
    }
}
