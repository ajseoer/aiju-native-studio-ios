import SwiftUI
import UIKit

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

private func sduiBindKey(_ o: [String: Any]) -> String {
    let b = sduiStr(o, "bind").trimmingCharacters(in: .whitespacesAndNewlines)
    if !b.isEmpty { return b }
    let i = sduiStr(o, "id").trimmingCharacters(in: .whitespacesAndNewlines)
    if !i.isEmpty { return i }
    return sduiStr(o, "key").trimmingCharacters(in: .whitespacesAndNewlines)
}

private func sduiInterpolate(_ raw: String, state: [String: String]) -> String {
    if raw.isEmpty || !raw.contains("{{") { return raw }
    guard let re = try? NSRegularExpression(pattern: "\\{\\{\\s*([A-Za-z0-9_.\\-]+)\\s*\\}\\}") else { return raw }
    let ns = raw as NSString
    let matches = re.matches(in: raw, range: NSRange(location: 0, length: ns.length))
    var out = raw
    for m in matches.reversed() {
        let key = ns.substring(with: m.range(at: 1))
        let val = state[key] ?? ""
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
                var body: [String: Any]? = nil
                if method != "GET" && method != "HEAD" {
                    if let tmpl = o["body"] as? [String: Any] { body = resolveObject(tmpl) }
                    else { body = stateBody(o) }
                }
                do {
                    let res = try await api.sduiRequest(path, method: method, body: body)
                    let rb = sduiStr(o, "result_bind").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !rb.isEmpty { setValue(rb, sduiJsonString(res)) }
                    let msg = interpolate(sduiStr(o, "success_message", "请求成功")).trimmingCharacters(in: .whitespacesAndNewlines)
                    showToast(msg.isEmpty ? "请求成功" : msg)
                } catch {
                    let m = (error as? VoiceApiError)?.message ?? error.localizedDescription
                    showToast("请求失败：\(m)")
                }
            }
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
    let onNavigate: (String) -> Void
    let onShowLogin: () -> Void
    @StateObject private var model = SduiModel()

    private var page: [String: Any]? { uiConfig.page(pageKey) }

    var body: some View {
        let p = page
        let rawTitle = p.map { sduiStr($0, "title") } ?? ""
        let title = model.interpolate(rawTitle).trimmingCharacters(in: .whitespacesAndNewlines)
        let rawSub = p.map { sduiStr($0, "subtitle") } ?? ""
        let subtitle = model.interpolate(rawSub).trimmingCharacters(in: .whitespacesAndNewlines)
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Button("← 返回") { onBack() }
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
    }
}

private struct SduiSelectView: View {
    let node: [String: Any]
    @ObservedObject var model: SduiModel
    @State private var localValue: String

    init(node: [String: Any], model: SduiModel) {
        self.node = node
        self.model = model
        _localValue = State(initialValue: sduiStr(node, "value", sduiStr(node, "default")))
    }

    private var options: [(String, String)] {
        let arr = (node["options"] as? [Any]) ?? []
        var out: [(String, String)] = []
        for item in arr {
            if let o = item as? [String: Any] {
                let v = sduiStr(o, "value", sduiStr(o, "label", sduiStr(o, "title"))).trimmingCharacters(in: .whitespacesAndNewlines)
                let l = sduiStr(o, "label", sduiStr(o, "title", v)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !v.isEmpty || !l.isEmpty { out.append((v.isEmpty ? l : v, l.isEmpty ? v : l)) }
            } else {
                let s = "\(item)".trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty { out.append((s, s)) }
            }
        }
        return out
    }

    var body: some View {
        let bind = sduiBindKey(node)
        let opts = options
        let def = sduiStr(node, "value", sduiStr(node, "default")).isEmpty ? (opts.first?.0 ?? "") : sduiStr(node, "value", sduiStr(node, "default"))
        let cur = bind.isEmpty ? localValue : (model.state[bind] ?? def)
        let label = model.interpolate(sduiStr(node, "label", sduiStr(node, "title"))).trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 4) {
            if !label.isEmpty {
                Text(label).font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: "5F574B"))
            }
            Menu {
                ForEach(Array(opts.enumerated()), id: \.offset) { _, pair in
                    Button(pair.1) {
                        if bind.isEmpty { localValue = pair.0 } else { model.setValue(bind, pair.0) }
                    }
                }
            } label: {
                HStack {
                    Text(opts.first(where: { $0.0 == cur })?.1 ?? cur).font(.system(size: 13)).foregroundColor(AijuTheme.text).lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
                }
                .padding(.horizontal, 10).padding(.vertical, 11)
                .background(Color.white)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "D9CABC"), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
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
        for (k, v) in item {
            if let s = v as? String { st[k] = s }
            else if let n = v as? NSNumber { st[k] = n.stringValue }
        }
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
                    VStack(alignment: .leading, spacing: 3) {
                        Text(itemTitle.isEmpty ? "第 \(start + idx + 1) 项" : itemTitle)
                            .font(.system(size: 13, weight: .semibold)).foregroundColor(AijuTheme.text)
                        if !itemSub.isEmpty {
                            Text(itemSub).font(.system(size: 11.5)).foregroundColor(Color(hex: "7A6A5B"))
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
        .task(id: "\(source)|\(reloadTick)") { await load() }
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
        if method != "GET" && method != "HEAD" {
            if let tmpl = node["body"] as? [String: Any] { payload = model.resolveObject(tmpl) }
            else { payload = model.stateBody(node) }
        }
        do {
            let res = try await model.api.sduiRequest(apiPath, method: method, body: payload)
            if !resultBind.isEmpty { model.setValue(resultBind, sduiJsonString(res)) }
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
