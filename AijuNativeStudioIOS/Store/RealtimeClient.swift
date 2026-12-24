import Foundation

extension Notification.Name {
    static let aijuRealtimeUserData = Notification.Name("aijuRealtimeUserData")
    static let aijuRealtimeAppVersion = Notification.Name("aijuRealtimeAppVersion")
}

/// 当前 iOS 安装实例的稳定客户端 ID，用于云同步请求发送 X-Client-Id 与实时推送回声过滤。
func aijuRealtimeClientId() -> String {
    let key = "aiju_realtime_client_id"
    let d = UserDefaults.standard
    if let cur = d.string(forKey: key), !cur.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        return cur
    }
    let id = "ios_" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(24))
    d.set(id, forKey: key)
    return id
}

/// 原生 SSE 实时客户端：网页端发布配置/版本或保存云数据后，服务端秒级推送到 APP。
/// 断线自动重连，原有定时轮询继续作为兜底。
@MainActor
final class RealtimeClient {
    static let shared = RealtimeClient()

    private var task: Task<Void, Never>?
    private var sessionNum = 0
    private init() {}

    private var clientId: String { aijuRealtimeClientId() }

    func start() {
        guard task == nil else { return }
        sessionNum += 1
        let mySession = sessionNum
        task = Task { [weak self] in
            guard let self = self else { return }
            await self.runLoop(session: mySession)
        }
    }

    func restart() {
        task?.cancel()
        task = nil
        start()
    }

    private func runLoop(session: Int) async {
        while !Task.isCancelled {
            if session != sessionNum { break }
            await connectOnce()
            if Task.isCancelled { break }
            do { try await Task.sleep(nanoseconds: 2_200_000_000) } catch { break }
        }
    }

    private func connectOnce() async {
        let cid = clientId
        var comps = URLComponents(string: "https://ainiseo.com/api/app/events")
        comps?.queryItems = [
            URLQueryItem(name: "client_id", value: cid),
            URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970 * 1000)))
        ]
        guard let url = comps?.url else { return }
        var req = URLRequest(url: url)
        req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        req.setValue(cid, forHTTPHeaderField: "X-Client-Id")
        let token = AijuVoiceApi.shared.token.trimmingCharacters(in: .whitespacesAndNewlines)
        if !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 3600
        cfg.timeoutIntervalForResource = 0
        cfg.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        let session = URLSession(configuration: cfg)
        defer { session.invalidateAndCancel() }
        do {
            let (bytes, response) = try await session.bytes(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return }
            var event = ""
            var dataLines: [String] = []
            for try await line in bytes.lines {
                if Task.isCancelled { break }
                if line.isEmpty {
                    if !dataLines.isEmpty {
                        handle(event: event, data: dataLines.joined(separator: "\n"))
                    }
                    event = ""
                    dataLines = []
                } else if line.hasPrefix("event:") {
                    event = String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces)
                } else if line.hasPrefix("data:") {
                    dataLines.append(String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces))
                }
            }
        } catch {
            // 网络中断自动重连。
        }
    }

    private func handle(event: String, data: String) {
        guard let d = data.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
        let type = ((obj["type"] as? String) ?? event).trimmingCharacters(in: .whitespacesAndNewlines)
        switch type {
        case "ui_config", "app_ads":
            AppUiConfigStore.shared.refreshNow()
        case "app_version":
            let platform = ((obj["platform"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if platform.isEmpty || platform == "ios" {
                NotificationCenter.default.post(name: .aijuRealtimeAppVersion, object: obj)
            }
        case "user_data":
            let origin = ((obj["origin"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !origin.isEmpty && origin == clientId { return }
            let keys = (obj["keys"] as? [String]) ?? []
            NotificationCenter.default.post(name: .aijuRealtimeUserData, object: keys)
        default:
            break
        }
    }
}
