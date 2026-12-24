import Foundation

struct VoiceApiError: LocalizedError {
    let message: String
    let status: Int
    init(_ message: String, _ status: Int = 0) {
        self.message = message
        self.status = status
    }
    var errorDescription: String? { message }
}

struct VoiceSong: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var artist: String
    var name: String
    var url: String
    var seconds: Int = 0
    var created: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
}

struct VoiceRef: Codable, Equatable {
    var name: String
    var url: String
}

struct VoiceResult: Codable, Equatable {
    var url: String
    var video: Bool
    var title: String
}

struct VoiceState: Codable, Equatable {
    var ref: VoiceRef?
    var selectedId: String
    var mode: String
    var jobId: String
    var result: VoiceResult?
    var updated: Int64
}

/// 项目管理「AI翻唱」分类下的翻唱成品记录（与网页端 cover 项目卡片对应）。
struct VoiceCoverHistoryItem: Codable, Identifiable, Equatable {
    var id: String
    var url: String
    var video: Bool
    var title: String
    var mode: String
    var updated: Int64
}

struct VoiceUpload {
    let name: String
    let url: String
}

struct CoverImportResult {
    let title: String
    let artist: String
    let name: String
    let url: String
}

struct YycSong: Identifiable, Equatable {
    let id: String
    let title: String
    let artist: String
    let duration: String
}

struct VoiceConvertJob {
    let status: String
    let progress: Int
    let message: String
    let providerStatus: String
    let url: String
    let video: Bool
    let error: String
}

/// AI 翻唱真实后端接口。与 ainiseo.com 网页端共用同一套账号 token 与接口。
final class AijuVoiceApi {
    static let shared = AijuVoiceApi()

    private let base = "https://ainiseo.com"
    private let defaults = UserDefaults.standard
    private let session: URLSession

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 180
        cfg.timeoutIntervalForResource = 300
        session = URLSession(configuration: cfg)
    }

    var token: String {
        get { defaults.string(forKey: "aiju_auth_token") ?? "" }
        set { defaults.set(newValue, forKey: "aiju_auth_token") }
    }

    var hasToken: Bool { !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func resolveUrl(_ raw: String) -> String {
        let u = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if u.isEmpty { return "" }
        if u.hasPrefix("http://") || u.hasPrefix("https://") { return u }
        if u.hasPrefix("/") { return base + u }
        return base + "/" + u
    }

    // MARK: - Auth

    func login(username: String, password: String) async throws {
        let r = try await requestJSON("/api/auth/login", method: "POST", body: [
            "username": username.trimmingCharacters(in: .whitespacesAndNewlines),
            "password": password
        ], auth: false)
        guard let t = (r["token"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else {
            throw VoiceApiError("登录失败：服务器未返回登录凭证")
        }
        token = t
        let user = r["user"] as? [String: Any]
        defaults.set((user?["role"] as? String) == "admin", forKey: "aiju_is_admin")
    }

    func logout() async {
        if hasToken {
            _ = try? await requestJSON("/api/auth/logout", method: "POST", body: [:], auth: true)
        }
        token = ""
    }

    func me() async throws -> [String: Any] {
        try await requestJSON("/api/auth/me", auth: true)
    }

    // MARK: - Upload / prepare

    func uploadMedia(data: Data, name: String, mime: String = "application/octet-stream", onProgress: ((Int) -> Void)? = nil) async throws -> VoiceUpload {
        guard hasToken else { throw VoiceApiError("请先登录后上传", 401) }
        guard !data.isEmpty else { throw VoiceApiError("文件为空") }
        let safeName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "audio.mp3" : name
        let chunkSize = 16 * 1024 * 1024
        let total = max(1, (data.count + chunkSize - 1) / chunkSize)
        let uid = String(Int(Date().timeIntervalSince1970 * 1000), radix: 36) + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10))

        for i in 0..<total {
            let start = i * chunkSize
            let end = min(data.count, start + chunkSize)
            let part = data.subdata(in: start..<end)
            var lastError: Error?
            for attempt in 0..<3 {
                do {
                    var req = URLRequest(url: try buildURL("/api/upload_chunk", query: [
                        "upload_id": String(uid), "index": String(i), "total": String(total)
                    ]))
                    req.httpMethod = "POST"
                    req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                    req.setValue(mime.isEmpty ? "application/octet-stream" : mime, forHTTPHeaderField: "Content-Type")
                    let (respData, resp) = try await session.upload(for: req, from: part)
                    let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
                    let obj = (try? JSONSerialization.jsonObject(with: respData)) as? [String: Any]
                    if status >= 400 { throw VoiceApiError(errorMessage(obj, status), status) }
                    if let success = obj?["success"] as? Bool, !success {
                        throw VoiceApiError(errorMessage(obj, status), status)
                    }
                    lastError = nil
                    break
                } catch let e as VoiceApiError {
                    if e.status == 401 || e.status == 403 { throw e }
                    lastError = e
                } catch {
                    lastError = error
                    if attempt < 2 { try? await Task.sleep(nanoseconds: UInt64(400_000_000 * (attempt + 1))) }
                }
            }
            if let e = lastError { throw VoiceApiError("上传分片 \(i + 1)/\(total) 失败：\(e.localizedDescription)") }
            onProgress?((i + 1) * 90 / total)
        }

        let finish = try await requestJSON("/api/upload_finish", method: "POST", body: [
            "upload_id": String(uid), "total": total, "name": safeName
        ], auth: true)
        if let success = finish["success"] as? Bool, !success {
            throw VoiceApiError(errorMessage(finish, 200), 200)
        }
        let returnedName = (finish["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var url = (finish["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if url.isEmpty && !returnedName.isEmpty { url = "/mj/files/\(returnedName)" }
        guard !returnedName.isEmpty, !url.isEmpty else { throw VoiceApiError("上传没有返回文件") }
        onProgress?(100)
        return VoiceUpload(name: returnedName, url: url)
    }

    func refPrepare(name: String) async throws -> VoiceRef {
        let r = try await requestJSON("/api/voice/ref/prepare", method: "POST", body: ["ref": name], auth: true)
        let n = ((r["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? name
        let u = ((r["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "/mj/files/\(n)"
        return VoiceRef(name: n, url: u)
    }

    func audioPrepare(name: String) async throws -> String {
        let r = try await requestJSON("/api/voice/audio/prepare", method: "POST", body: ["name": name], auth: true)
        return (r["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    // MARK: - Convert

    func startConvert(ref: String, target: String, mode: String) async throws -> String {
        let r = try await requestJSON("/api/voice/convert/start", method: "POST", body: [
            "ref": ref, "target": target, "mode": mode, "prefer_cloud": true
        ], auth: true)
        if let success = r["success"] as? Bool, !success {
            throw VoiceApiError(errorMessage(r, 200), 200)
        }
        let jid = (r["job_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !jid.isEmpty else { throw VoiceApiError("没有返回任务号") }
        return jid
    }

    func convertStatus(jobId: String) async throws -> VoiceConvertJob {
        let r = try await requestJSON("/api/voice/convert/status", query: [
            "job_id": jobId, "t": String(Int(Date().timeIntervalSince1970 * 1000))
        ], auth: true)
        let j = (r["job"] as? [String: Any]) ?? [:]
        return VoiceConvertJob(
            status: (j["status"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            progress: max(0, min(100, intValue(j["progress"]) ?? 0)),
            message: (j["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            providerStatus: (j["provider_status"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            url: (j["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            video: boolValue(j["video"]),
            error: ((j["error"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
                ?? (j["detail"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        )
    }

    func cancelConvert(jobId: String) async {
        _ = try? await requestJSON("/api/voice/convert/cancel", method: "POST", body: ["job_id": jobId], auth: true)
    }

    // MARK: - Song library / link import / yyc

    func importCover(url: String, title: String, artist: String) async throws -> CoverImportResult {
        let r = try await requestJSON("/api/cover/import", method: "POST", body: [
            "url": url, "title": title, "artist": artist
        ], auth: true)
        if let success = r["success"] as? Bool, !success {
            throw VoiceApiError((r["detail"] as? String) ?? (r["message"] as? String) ?? "导入失败")
        }
        guard let u = (r["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !u.isEmpty else {
            throw VoiceApiError((r["detail"] as? String) ?? "导入失败")
        }
        return CoverImportResult(
            title: (r["title"] as? String)?.nonEmpty ?? (title.nonEmpty ?? "导入歌曲"),
            artist: (r["artist"] as? String)?.nonEmpty ?? (artist.nonEmpty ?? "我的曲库"),
            name: (r["name"] as? String) ?? "",
            url: u
        )
    }

    func yycSearch(_ wd: String) async throws -> [YycSong] {
        let url = try buildURL("/yyc-api.php", query: ["action": "search", "wd": wd])
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await session.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status < 400 else { throw VoiceApiError("搜索失败（HTTP \(status)）", status) }
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard boolValue(obj["ok"]) else { return [] }
        let list = (obj["list"] as? [[String: Any]]) ?? []
        return list.compactMap { o in
            let id = (o["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if id.isEmpty { return nil }
            return YycSong(
                id: id,
                title: (o["title"] as? String)?.nonEmpty ?? "未命名歌曲",
                artist: (o["artist"] as? String) ?? "",
                duration: (o["duration"] as? String) ?? ""
            )
        }
    }

    func yycDownload(_ id: String) async throws -> Data {
        let url = try buildURL("/yyc-api.php", query: ["action": "stream", "id": id])
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await session.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status < 400 else { throw VoiceApiError("取音频失败（HTTP \(status)）", status) }
        guard !data.isEmpty else { throw VoiceApiError("音频为空") }
        return data
    }

    // MARK: - Cloud data

    func cloudSongs() async -> [VoiceSong] {
        guard hasToken else { return [] }
        guard let r = try? await requestJSON("/api/user/data", query: [
            "keys": "aiju_cover_songs", "t": String(Int(Date().timeIntervalSince1970 * 1000))
        ], auth: true),
              let data = r["data"] as? [String: Any],
              let raw = data["aiju_cover_songs"] else { return [] }
        return decodeSongs(raw)
    }

    func cloudState() async -> VoiceState? {
        guard hasToken else { return nil }
        guard let r = try? await requestJSON("/api/user/data", query: [
            "keys": "aiju_cover_state", "t": String(Int(Date().timeIntervalSince1970 * 1000))
        ], auth: true),
              let data = r["data"] as? [String: Any],
              let raw = data["aiju_cover_state"] else { return nil }
        return decodeState(raw)
    }

    func saveCloudSongs(_ songs: [VoiceSong]) async {
        guard hasToken, let json = encodeJSONString(songs) else { return }
        _ = try? await requestJSON("/api/user/data", method: "POST", body: [
            "data": ["aiju_cover_songs": json], "deleted": [] as [Any]
        ], auth: true)
    }

    func saveCloudState(_ state: VoiceState) async {
        guard hasToken, let json = encodeJSONString(state) else { return }
        _ = try? await requestJSON("/api/user/data", method: "POST", body: [
            "data": ["aiju_cover_state": json], "deleted": [] as [Any]
        ], auth: true)
    }

    var isAdmin: Bool {
        get { defaults.bool(forKey: "aiju_is_admin") }
        set { defaults.set(newValue, forKey: "aiju_is_admin") }
    }

    func memberCenter() async throws -> [String: Any] {
        try await requestJSON("/api/member/me", query: ["t": String(Int(Date().timeIntervalSince1970 * 1000))], auth: true)
    }

    func createPay(planCode: String, channel: String, customCredits: Int = 0) async throws -> [String: Any] {
        var body: [String: Any] = [
            "plan_code": planCode, "channel": channel, "ref": ""
        ]
        if customCredits > 0 { body["custom_credits"] = customCredits }
        let r = try await requestJSON("/api/pay/create", method: "POST", body: body, auth: true)
        if let ok = r["success"] as? Bool, !ok {
            throw VoiceApiError(errorMessage(r, 200), 200)
        }
        return r
    }

    func payStatus(orderNo: String) async throws -> [String: Any] {
        try await requestJSON("/api/pay/status", query: [
            "order_no": orderNo, "t": String(Int(Date().timeIntervalSince1970 * 1000))
        ], auth: true)
    }

    func adminModels() async throws -> [String: Any] {
        try await requestJSON("/api/admin/models", query: ["t": String(Int(Date().timeIntervalSince1970 * 1000))], auth: true)
    }

    func appUiConfig() async throws -> [String: Any] {
        try await requestJSON("/api/app/ui-config", query: ["t": String(Int(Date().timeIntervalSince1970 * 1000))], auth: false)
    }

    /// SDUI 动态页面通用接口调用：支持 GET/POST/PUT/DELETE，自动带登录令牌。
    func sduiRequest(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> [String: Any] {
        let clean = path.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = (clean.hasPrefix("/") || clean.hasPrefix("http://") || clean.hasPrefix("https://")) ? clean : "/" + clean
        let m = method.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let useMethod = m.isEmpty ? "GET" : m
        let payload = (useMethod == "GET" || useMethod == "HEAD") ? nil : (body ?? [:])
        let gpuPrefix = "/aiju/studio/live-gpu"
        if p.hasPrefix(gpuPrefix) {
            return try await gpuRequest(String(p.dropFirst(gpuPrefix.count)), method: useMethod, body: payload)
        }
        let livePrefix = "/aiju/studio/live-api"
        if p.hasPrefix(livePrefix) {
            return try await liveApiRequest(String(p.dropFirst(livePrefix.count)), method: useMethod, body: payload)
        }
        return try await requestJSON(p, method: useMethod, body: payload, auth: true)
    }

    func fetchRuleLibrary(path: String) async throws -> [String: Any] {
        try await requestJSON(path, query: ["t": String(Int(Date().timeIntervalSince1970 * 1000))], auth: true)
    }

    func applyRule(path: String, rules: [[String: Any]]) async throws -> [String: Any] {
        try await requestJSON(path, method: "POST", body: ["rules": rules], auth: true)
    }

    func proposeRules(issues: [String], projectId: String) async throws -> [String: Any] {
        try await requestJSON("/api/aiju/rule-proposal", method: "POST", body: [
            "issues": Array(issues.prefix(12)), "projectId": projectId, "episodeId": ""
        ], auth: true)
    }

    func scriptCheck(payload: [String: Any]) async throws -> [String: Any] {
        try await requestJSON("/api/aiju/script-check", method: "POST", body: payload, auth: true)
    }

    func storyboardCheck(payload: [String: Any]) async throws -> [String: Any] {
        try await requestJSON("/api/aiju/storyboard-check", method: "POST", body: payload, auth: true)
    }

    func deleteProjectFiles(kind: String, projectId: String) async throws -> [String: Any] {
        try await requestJSON("/api/project/files/delete", method: "POST", body: [
            "kind": kind, "project_id": projectId
        ], auth: true)
    }

    func promoStart(payload: [String: Any]) async throws -> String {
        let r = try await requestJSON("/api/promo/llm/start", method: "POST", body: ["payload": payload], auth: true)
        if let ok = r["success"] as? Bool, !ok {
            throw VoiceApiError(errorMessage(r, 200), 200)
        }
        let jid = (r["job_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !jid.isEmpty else { throw VoiceApiError("服务器没有返回任务号") }
        return jid
    }

    func promoStatus(jobId: String) async throws -> [String: Any] {
        try await requestJSON("/api/promo/llm/status", query: ["job_id": jobId], auth: true)
    }

    func userDataGetKeys(_ keys: [String]) async throws -> [String: Any] {
        try await requestJSON("/api/user/data", query: ["keys": keys.joined(separator: ","), "t": String(Int(Date().timeIntervalSince1970 * 1000))], auth: true)
    }

    func userDataSave(data: [String: Any], deleted: [String] = []) async throws -> [String: Any] {
        try await requestJSON("/api/user/data", method: "POST", body: ["data": data, "deleted": deleted], auth: true)
    }

    // MARK: - Real feature APIs (web parity: I2V / merchant / dance / edit / repair / DH / admin)

    func uploadImage(data: Data, name: String, mime: String = "image/jpeg") async throws -> VoiceUpload {
        guard hasToken else { throw VoiceApiError("请先登录后上传", 401) }
        guard !data.isEmpty else { throw VoiceApiError("文件为空") }
        let safeName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "image.jpg" : name
        let enc = safeName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? safeName
        guard let url = URL(string: base + "/api/upload?name=" + enc) else { throw VoiceApiError("上传地址错误") }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue(mime, forHTTPHeaderField: "Content-Type")
        let respData: Data
        let resp: URLResponse
        do {
            (respData, resp) = try await session.upload(for: req, from: data)
        } catch {
            throw VoiceApiError(error.localizedDescription.isEmpty ? "无法连接服务" : error.localizedDescription)
        }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let obj = (try? JSONSerialization.jsonObject(with: respData)) as? [String: Any]
        if status >= 400 { throw VoiceApiError(errorMessage(obj, status), status) }
        if let success = obj?["success"] as? Bool, !success { throw VoiceApiError(errorMessage(obj, status), status) }
        let returnedName = ((obj?["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? safeName
        var out = ((obj?["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)) ?? ""
        if out.isEmpty, let path = (obj?["path"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty {
            let tail = path.replacingOccurrences(of: "\\", with: "/").split(separator: "/").last.map(String.init) ?? path
            out = "/mj/files/" + tail
        }
        if out.isEmpty { out = "/mj/files/" + returnedName }
        return VoiceUpload(name: returnedName, url: out)
    }

    func promoImage(prompt: String, options: [String: Any] = [:]) async throws -> [String: Any] {
        guard hasToken else { throw VoiceApiError("请先登录后生成人物图", 401) }
        var body = options
        body["task"] = "image"
        body["prompt"] = prompt
        return try await requestJSON("/mj/user/promo/ai", method: "POST", body: body, auth: true)
    }

    func videoModels() async throws -> [[String: Any]] {
        let r = try await requestJSON("/mj/user/video/models", query: ["t": String(Int(Date().timeIntervalSince1970 * 1000))], auth: true)
        return (r["models"] as? [[String: Any]]) ?? []
    }

    func submitVideo(payload: [String: Any]) async throws -> String {
        let r = try await requestJSON("/mj/user/video/submit", method: "POST", body: payload, auth: true)
        let direct = (r["task_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let nested = ((r["data"] as? [String: Any])?["task_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let tid = direct.isEmpty ? nested : direct
        guard !tid.isEmpty else { throw VoiceApiError("服务器没有返回任务编号") }
        return tid
    }

    func queryVideo(taskId: String) async throws -> [String: Any] {
        try await requestJSON("/mj/user/video/query", method: "POST", body: [
            "task_id": taskId, "prompts": [""]
        ], auth: true)
    }

    func cancelVideo(taskId: String) async {
        _ = try? await requestJSON("/api/video/cancel", method: "POST", body: ["task_id": taskId], auth: true)
    }

    func mergeVideos(files: [String], audioUrl: String = "", projectId: String = "") async throws -> String {
        var body: [String: Any] = ["files": files]
        if !audioUrl.isEmpty { body["audio_url"] = audioUrl }
        if !projectId.isEmpty { body["project_id"] = projectId }
        let r = try await requestJSON("/api/video/merge", method: "POST", body: body, auth: true)
        let url = (r["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !url.isEmpty else { throw VoiceApiError("合成没有返回成片地址") }
        return url
    }

    func cloneFetch(url: String) async throws -> [String: Any] {
        try await requestJSON("/api/clone/fetch", method: "POST", body: ["url": url.trimmingCharacters(in: .whitespacesAndNewlines)], auth: true)
    }

    func promoWait(payload: [String: Any]) async throws -> [String: Any] {
        var lastError: Error = VoiceApiError("AI 处理失败")
        for attempt in 0..<2 {
            do {
                let start = try await requestJSON("/api/promo/llm/start", method: "POST", body: ["payload": payload], auth: true)
                let jid = (start["job_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !jid.isEmpty else { throw VoiceApiError("AI 任务创建失败") }
                for _ in 0..<300 {
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                    let st = try await requestJSON("/api/promo/llm/status", query: [
                        "job_id": jid, "t": String(Int(Date().timeIntervalSince1970 * 1000))
                    ], auth: true)
                    let status = (st["status"] as? String ?? "").lowercased()
                    if status == "done" { return (st["result"] as? [String: Any]) ?? [:] }
                    if status == "failed" || status == "cancelled" || status == "canceled" {
                        let msg = (st["error"] as? String) ?? (st["message"] as? String) ?? "AI 处理失败"
                        throw VoiceApiError(msg)
                    }
                }
                throw VoiceApiError("AI 处理超时，请重试")
            } catch {
                lastError = error
                let status = (error as? VoiceApiError)?.status ?? 0
                let msg = (error as? VoiceApiError)?.message ?? error.localizedDescription
                let low = msg.lowercased()
                let retryable = status == 0 || status == 404 || status == 502 || status == 503 || status == 504 ||
                    msg.contains("任务不存在") || low.contains("timeout") || msg.contains("超时") || low.contains("upstream") || low.contains("bad gateway")
                if !retryable || attempt >= 1 { throw error }
                try? await Task.sleep(nanoseconds: 900_000_000)
            }
        }
        throw lastError
    }

    func adminUsers() async throws -> [String: Any] {
        try await requestJSON("/api/member/admin/users", query: ["t": String(Int(Date().timeIntervalSince1970 * 1000))], auth: true)
    }

    func adminUpdateMember(username: String, credits: Int, days: Int, planCode: String, free: Bool) async throws -> [String: Any] {
        try await requestJSON("/api/member/admin/update", method: "POST", body: [
            "username": username, "credits": credits, "days": days, "plan_code": planCode, "free": free
        ], auth: true)
    }

    func adminDeleteMember(username: String) async throws -> [String: Any] {
        try await requestJSON("/api/member/admin/delete", method: "POST", body: ["username": username], auth: true)
    }

    func appAdsGet() async throws -> [String: Any] {
        try await requestJSON("/api/admin/app-ads", query: ["t": String(Int(Date().timeIntervalSince1970 * 1000))], auth: true)
    }

    func appAdsSave(config: Any) async throws -> [String: Any] {
        try await requestJSON("/api/admin/app-ads", method: "POST", body: ["config": config], auth: true)
    }

    func publicAppAdsBanner() async throws -> [String: Any] {
        try await requestJSON("/api/public/app-ads/banner", query: ["t": String(Int(Date().timeIntervalSince1970 * 1000))], auth: false)
    }

    func syncStatus() async throws -> [String: Any] {
        try await requestJSON("/api/sync/status", query: ["t": String(Int(Date().timeIntervalSince1970 * 1000))], auth: true)
    }

    func agentsList() async throws -> [String: Any] {
        try await requestJSON("/api/agents/list", query: ["t": String(Int(Date().timeIntervalSince1970 * 1000))], auth: true)
    }

    func agentCreate(_ payload: [String: Any]) async throws -> [String: Any] {
        try await requestJSON("/api/agents/create", method: "POST", body: payload, auth: true)
    }

    func agentUpdate(_ payload: [String: Any]) async throws -> [String: Any] {
        try await requestJSON("/api/agents/update", method: "POST", body: payload, auth: true)
    }

    func agentDelete(id: String) async throws -> [String: Any] {
        try await requestJSON("/api/agents/delete", method: "POST", body: ["id": id], auth: true)
    }

    func agentWithdraw(_ payload: [String: Any]) async throws -> [String: Any] {
        try await requestJSON("/api/agents/withdraw", method: "POST", body: payload, auth: true)
    }

    private func gpuRequest(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> [String: Any] {
        guard let url = URL(string: base + "/aiju/studio/live-gpu" + path) else { throw VoiceApiError("请求地址错误") }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("aiju-live-9f3c7b1e", forHTTPHeaderField: "X-Live-Token")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body = body {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await session.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if status >= 400 || obj?["ok"] as? Bool == false {
            throw VoiceApiError(errorMessage(obj, status), status)
        }
        return obj ?? [:]
    }

    func dhAvatars() async throws -> [[String: Any]] {
        let r = try await gpuRequest("/avatars")
        let data = (r["data"] as? [String: Any]) ?? [:]
        return (data["avatars"] as? [[String: Any]]) ?? []
    }

    func dhRender(text: String, voice: String, ratio: String, avatar: String) async throws -> String {
        let r = try await gpuRequest("/dh/render", method: "POST", body: [
            "text": text, "voice": voice, "ratio": ratio, "avatar": avatar
        ])
        let job = (r["data"] as? [String: Any]) ?? [:]
        let jid = (job["job_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !jid.isEmpty else { throw VoiceApiError("没有返回任务编号") }
        return jid
    }

    func dhJob(jobId: String) async throws -> [String: Any] {
        let enc = jobId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? jobId
        let r = try await gpuRequest("/dh/job/" + enc)
        return (r["data"] as? [String: Any]) ?? [:]
    }

    // MARK: - AI 直播工坊（GPU 实况直播 + 实时语音）

    private func dataPayload(_ r: [String: Any]) -> [String: Any] {
        if let d = r["data"] as? [String: Any] { return d }
        return r
    }

    func liveGpuAvatars() async throws -> [[String: Any]] {
        let r = try await gpuRequest("/avatars")
        let data = dataPayload(r)
        return (data["avatars"] as? [[String: Any]]) ?? (r["avatars"] as? [[String: Any]]) ?? []
    }

    func liveGpuStatus() async throws -> [String: Any] {
        let r = try await gpuRequest("/status")
        return dataPayload(r)
    }

    func liveGpuStart() async throws -> [String: Any] {
        let r = try await gpuRequest("/start", method: "POST", body: [:])
        return dataPayload(r)
    }

    func liveGpuStop() async throws -> [String: Any] {
        let r = try await gpuRequest("/stop", method: "POST", body: [:])
        return dataPayload(r)
    }

    func liveSettings() async throws -> [String: Any] {
        let r = try await gpuRequest("/settings")
        return dataPayload(r)
    }

    func liveSaveSettings(_ settings: [String: Any]) async throws -> [String: Any] {
        let r = try await gpuRequest("/settings", method: "POST", body: ["settings": settings])
        return dataPayload(r)
    }

    func liveScriptAction(_ action: String) async throws -> [String: Any] {
        let r = try await gpuRequest("/script/" + action, method: "POST", body: [:])
        return dataPayload(r)
    }

    private func liveApiRequest(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> [String: Any] {
        guard let url = URL(string: base + "/aiju/studio/live-api" + path) else { throw VoiceApiError("请求地址错误") }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("aiju-live-9f3c7b1e", forHTTPHeaderField: "X-Live-Token")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body = body {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await session.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if status >= 400 || obj?["ok"] as? Bool == false {
            throw VoiceApiError(errorMessage(obj, status), status)
        }
        guard let obj = obj else { throw VoiceApiError("服务器返回为空（HTTP \(status)）", status) }
        return obj
    }

    func liveStatus() async throws -> [String: Any] {
        let r = try await liveApiRequest("/status")
        return dataPayload(r)
    }

    func liveSpeak(text: String, voice: String) async throws -> [String: Any] {
        let r = try await liveApiRequest("/speak", method: "POST", body: ["text": text, "voice": voice])
        return dataPayload(r)
    }

    func liveInterrupt() async throws -> [String: Any] {
        let r = try await liveApiRequest("/interrupt", method: "POST", body: [:])
        return dataPayload(r)
    }

    func liveStreamURL() -> String {
        "\(base)/aiju/studio/live-api/stream.mp4?t=\(Int(Date().timeIntervalSince1970 * 1000))"
    }

    private func decodeSongs(_ raw: Any) -> [VoiceSong] {
        if let s = raw as? String {
            guard let data = s.data(using: .utf8) else { return [] }
            if let arr = try? JSONDecoder().decode([VoiceSong].self, from: data) { return arr }
        }
        if let arr = raw as? [[String: Any]], let data = try? JSONSerialization.data(withJSONObject: arr),
           let decoded = try? JSONDecoder().decode([VoiceSong].self, from: data) {
            return decoded
        }
        return []
    }

    private func decodeState(_ raw: Any) -> VoiceState? {
        if let s = raw as? String, let data = s.data(using: .utf8) {
            return try? JSONDecoder().decode(VoiceState.self, from: data)
        }
        if let dict = raw as? [String: Any], let data = try? JSONSerialization.data(withJSONObject: dict) {
            return try? JSONDecoder().decode(VoiceState.self, from: data)
        }
        return nil
    }

    private func encodeJSONString<T: Encodable>(_ value: T) -> String? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Request helpers

    private func buildURL(_ path: String, query: [String: String] = [:]) throws -> URL {
        var comps = URLComponents(string: base + path)
        if !query.isEmpty {
            comps?.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = comps?.url else { throw VoiceApiError("请求地址错误") }
        return url
    }

    private func requestJSON(_ path: String, method: String = "GET", query: [String: String] = [:], body: [String: Any]? = nil, auth: Bool) async throws -> [String: Any] {
        let url = try buildURL(path, query: query)
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if auth && hasToken {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body = body {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await session.data(for: req)
        } catch {
            throw VoiceApiError(error.localizedDescription.isEmpty ? "无法连接服务" : error.localizedDescription)
        }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if status >= 400 {
            throw VoiceApiError(errorMessage(obj, status), status)
        }
        guard let obj = obj else { throw VoiceApiError("服务器返回为空（HTTP \(status)）", status) }
        if let success = obj["success"] as? Bool, !success {
            throw VoiceApiError(errorMessage(obj, status), status)
        }
        return obj
    }

    private func errorMessage(_ data: [String: Any]?, _ code: Int) -> String {
        guard let data = data else { return "请求失败（HTTP \(code)）" }
        let nested = data["data"] as? [String: Any]
        let candidates: [String?] = [
            data["detail"] as? String,
            data["message"] as? String,
            data["error"] as? String,
            data["msg"] as? String,
            nested?["detail"] as? String,
            nested?["message"] as? String,
            nested?["error"] as? String,
            nested?["msg"] as? String
        ]
        for c in candidates {
            if let c = c, !c.isEmpty, c != "null" { return c }
        }
        return "请求失败（HTTP \(code)）"
    }

    private func intValue(_ v: Any?) -> Int? {
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String { return Int(s) }
        return nil
    }

    private func boolValue(_ v: Any?) -> Bool {
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.boolValue }
        if let s = v as? String { return s == "1" || s.lowercased() == "true" }
        return false
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
