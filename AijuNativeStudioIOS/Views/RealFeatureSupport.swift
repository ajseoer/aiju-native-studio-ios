import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct RealUploadItem: Identifiable, Equatable {
    let id: String
    let name: String
    let url: String
}

struct RealVideoModel: Identifiable, Equatable {
    let name: String
    let label: String
    let minSec: Int
    let maxSec: Int
    var id: String { name }
}

struct RealPickedImage: Identifiable, Equatable {
    let id: String
    let data: Data
    let name: String
    let mime: String
}

func rfStr(_ o: [String: Any]?, _ keys: String...) -> String {
    guard let o = o else { return "" }
    for k in keys {
        if let v = o[k] as? String {
            let s = v.trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty && s != "null" { return s }
        }
        if let v = o[k] as? NSNumber { return v.stringValue }
    }
    return ""
}

func rfInt(_ o: [String: Any]?, _ keys: String...) -> Int {
    guard let o = o else { return 0 }
    for k in keys {
        if let v = o[k] as? Int { return v }
        if let v = o[k] as? Double { return Int(v) }
        if let v = o[k] as? NSNumber { return v.intValue }
        if let v = o[k] as? String, let n = Int(v) { return n }
    }
    return 0
}

func rfDouble(_ o: [String: Any]?, _ keys: String...) -> Double {
    guard let o = o else { return 0 }
    for k in keys {
        if let v = o[k] as? Double { return v }
        if let v = o[k] as? Int { return Double(v) }
        if let v = o[k] as? NSNumber { return v.doubleValue }
        if let v = o[k] as? String, let d = Double(v) { return d }
    }
    return 0
}

func rfBool(_ o: [String: Any]?, _ keys: String...) -> Bool {
    guard let o = o else { return false }
    for k in keys {
        if let v = o[k] as? Bool { return v }
        if let v = o[k] as? NSNumber { return v.boolValue }
        if let v = o[k] as? String { return v == "1" || v.lowercased() == "true" }
    }
    return false
}

func rfResolve(_ raw: String) -> String {
    let u = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if u.isEmpty { return "" }
    if u.hasPrefix("http://") || u.hasPrefix("https://") { return u }
    if u.hasPrefix("//") { return "https:" + u }
    if u.hasPrefix("/") { return "https://ainiseo.com" + u }
    return "https://ainiseo.com/" + u
}

func rfMs() -> Int { Int(Date().timeIntervalSince1970 * 1000) }

func rfStamp() -> String {
    let f = DateFormatter()
    f.dateFormat = "MMdd HH:mm"
    return f.string(from: Date())
}

func rfNewId(_ prefix: String) -> String {
    "\(prefix)_\(String(Int(Date().timeIntervalSince1970 * 1000), radix: 36))\(String(UUID().uuidString.prefix(4)).lowercased())"
}

func rfBasename(_ raw: String) -> String {
    let clean = raw.components(separatedBy: ["?", "#"]).first ?? raw
    let tail = clean.trimmingCharacters(in: CharacterSet(charactersIn: "/")).split(separator: "/").last.map(String.init) ?? clean
    return tail
}

func rfModelLabel(_ models: [RealVideoModel], _ name: String) -> String {
    models.first(where: { $0.name == name })?.label ?? name
}

func rfParseModels(_ raw: [[String: Any]]) -> [RealVideoModel] {
    var out: [RealVideoModel] = []
    for o in raw {
        let name = rfStr(o, "name")
        if name.isEmpty { continue }
        if let av = o["available"] as? Bool, !av { continue }
        let label = rfStr(o, "label")
        let mn = rfInt(o, "min_seconds")
        let mx = rfInt(o, "max_seconds")
        out.append(RealVideoModel(
            name: name,
            label: label.isEmpty ? name : label,
            minSec: max(1, min(15, mn > 0 ? mn : 4)),
            maxSec: max(2, min(60, mx > 0 ? mx : 45))
        ))
    }
    return out
}

func rfQueryResult(_ q: [String: Any]) -> (status: String, url: String, error: String, progress: Int) {
    let d = (q["data"] as? [String: Any]) ?? [:]
    var st = rfStr(q, "status", "state")
    if st.isEmpty { st = rfStr(d, "status", "state") }
    st = st.uppercased()
    var url = rfStr(q, "url", "video_url", "video", "output")
    if url.isEmpty { url = rfStr(d, "url", "video_url", "video", "output") }
    var err = rfStr(q, "error", "detail")
    if err.isEmpty { err = rfStr(d, "error", "detail") }
    let msg = rfStr(q, "message").isEmpty ? rfStr(d, "message") : rfStr(q, "message")
    if err.isEmpty { err = msg }
    var p = rfInt(q, "provider_progress")
    if p == 0 { p = rfInt(q, "progress") }
    if p == 0 { p = rfInt(d, "provider_progress") }
    if p == 0 { p = rfInt(d, "progress") }
    if p > 0 && p <= 1 { p = p * 100 }
    return (st, url, err, max(0, min(100, p)))
}

func rfIsDoneStatus(_ s: String) -> Bool {
    ["SUCCESS", "SUCCEEDED", "DONE", "COMPLETED", "FINISH", "FINISHED"].contains(s.uppercased())
}

func rfIsFailStatus(_ s: String) -> Bool {
    ["FAILED", "FAIL", "ERROR", "CANCELLED", "CANCELED", "STOPPED"].contains(s.uppercased())
}

@MainActor
func rfSaveQuickJob(_ api: AijuVoiceApi, kind: String, job: [String: Any]) async -> Bool {
    guard api.hasToken else { return false }
    do {
        let r = try await api.userDataGetKeys(["aiju_quick_jobs"])
        let data = (r["data"] as? [String: Any]) ?? [:]
        var quick: [String: Any] = [:]
        if let s = data["aiju_quick_jobs"] as? String, let d = s.data(using: .utf8),
           let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            quick = o
        } else if let o = data["aiju_quick_jobs"] as? [String: Any] {
            quick = o
        }
        var arr = (quick[kind] as? [[String: Any]]) ?? []
        let id = rfStr(job, "id")
        if !id.isEmpty { arr.removeAll { rfStr($0, "id") == id } }
        arr.insert(job, at: 0)
        quick[kind] = Array(arr.prefix(40))
        if let d = try? JSONSerialization.data(withJSONObject: quick), let s = String(data: d, encoding: .utf8) {
            _ = try? await api.userDataSave(data: ["aiju_quick_jobs": s])
            return true
        }
    } catch {}
    return false
}

@MainActor
func rfSaveCloudArray(_ api: AijuVoiceApi, key: String, item: [String: Any], maxCount: Int = 50) async -> Bool {
    guard api.hasToken else { return false }
    do {
        let r = try await api.userDataGetKeys([key])
        let data = (r["data"] as? [String: Any]) ?? [:]
        var arr: [[String: Any]] = []
        if let s = data[key] as? String, let d = s.data(using: .utf8),
           let a = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] {
            arr = a
        } else if let a = data[key] as? [[String: Any]] {
            arr = a
        }
        let id = rfStr(item, "id")
        if !id.isEmpty { arr.removeAll { rfStr($0, "id") == id } }
        arr.insert(item, at: 0)
        if let d = try? JSONSerialization.data(withJSONObject: Array(arr.prefix(maxCount))),
           let s = String(data: d, encoding: .utf8) {
            _ = try? await api.userDataSave(data: [key: s])
            return true
        }
    } catch {}
    return false
}

func rfImageMime(_ name: String, fallback: String = "image/jpeg") -> String {
    let low = name.lowercased()
    if low.hasSuffix(".png") { return "image/png" }
    if low.hasSuffix(".webp") { return "image/webp" }
    if low.hasSuffix(".heic") || low.hasSuffix(".heif") { return "image/heic" }
    if low.hasSuffix(".mp4") { return "video/mp4" }
    if low.hasSuffix(".mov") { return "video/quicktime" }
    return fallback
}

@MainActor
func rfUploadPickedImages(_ api: AijuVoiceApi, items: [PhotosPickerItem], prefix: String, onItem: @escaping (RealUploadItem) -> Void) async -> [String] {
    var errors: [String] = []
    for (index, item) in items.enumerated() {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                errors.append("第 \(index + 1) 张图片读取失败")
                continue
            }
            let mime = item.supportedContentTypes.first?.preferredMIMEType ?? "image/jpeg"
            let ext: String
            if mime.contains("png") { ext = "png" } else if mime.contains("webp") { ext = "webp" } else { ext = "jpg" }
            let name = "\(prefix)_\(rfMs())_\(index).\(ext)"
            let up = try await api.uploadImage(data: data, name: name, mime: mime)
            onItem(RealUploadItem(id: rfNewId("up"), name: up.name, url: up.url))
        } catch {
            errors.append("第 \(index + 1) 张上传失败：\((error as? VoiceApiError)?.message ?? error.localizedDescription)")
        }
    }
    return errors
}

struct RealPageHeader: View {
    let title: String
    let subtitle: String
    let onBack: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Button(action: onBack) {
                Text("‹ 返回")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(AijuTheme.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(AijuTheme.surface)
                    .overlay(Capsule().stroke(AijuTheme.line.opacity(0.7), lineWidth: 1))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 19, weight: .heavy)).foregroundColor(AijuTheme.text)
                Text(subtitle).font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
    }
}

struct RealCard<Content: View>: View {
    let title: String
    let subtitle: String
    let content: () -> Content

    init(_ title: String, subtitle: String = "", @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 15, weight: .heavy)).foregroundColor(AijuTheme.text)
            if !subtitle.isEmpty {
                Text(subtitle).font(.system(size: 11)).foregroundColor(AijuTheme.textSecondary)
            }
            content()
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aijuCard(radius: 16)
    }
}

struct RealUploadStrip: View {
    let items: [RealUploadItem]
    let onRemove: (RealUploadItem) -> Void

    var body: some View {
        if !items.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(items) { item in
                        ZStack(alignment: .topTrailing) {
                            let u = rfResolve(item.url)
                            AsyncImage(url: URL(string: u)) { phase in
                                if let img = phase.image {
                                    img.resizable().scaledToFill()
                                } else {
                                    Color.gray.opacity(0.15)
                                }
                            }
                            .frame(width: 72, height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AijuTheme.line.opacity(0.6), lineWidth: 1))
                            Button {
                                onRemove(item)
                            } label: {
                                Text("×")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(width: 20, height: 20)
                                    .background(Color.black.opacity(0.6))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .offset(x: 4, y: -4)
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
    }
}

struct RealToastOverlay: View {
    let text: String

    var body: some View {
        if !text.isEmpty {
            VStack {
                Spacer()
                Text(text)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.82))
                    .clipShape(Capsule())
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
            }
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }
}
