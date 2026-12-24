import Foundation
import SwiftUI

/// 网页端配置中心（纯原生 SDUI）：
/// iOS 启动、前台以及定时拉取 /api/app/ui-config，按配置动态渲染菜单、入口与动态页面；
/// 网页端改配置后不需要重新发版 APP。
final class AppUiConfigStore: ObservableObject {
    static let shared = AppUiConfigStore()

    @Published var config: [String: Any] = AppUiConfigStore.makeDefault()

    private let api = AijuVoiceApi.shared
    private let defaults = UserDefaults.standard
    private let cacheKey = "aiju_ios_ui_config_cache"
    private var pollTask: Task<Void, Never>?
    private var lastRefresh = Date.distantPast

    private init() {
        loadCache()
        start()
    }

    func start() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                do { try await Task.sleep(nanoseconds: 5_000_000_000) } catch { break }
            }
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
    }

    func refreshNow() {
        Task { await refresh(force: true) }
    }

    private func loadCache() {
        if let raw = defaults.string(forKey: cacheKey),
           let data = raw.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           !obj.isEmpty {
            config = merge(AppUiConfigStore.makeDefault(), obj)
        }
    }

    private func refresh(force: Bool = false) async {
        if !force, Date().timeIntervalSince(lastRefresh) < 4 { return }
        lastRefresh = Date()
        do {
            let r = try await api.appUiConfig()
            guard let remote = r["config"] as? [String: Any], !remote.isEmpty else { return }
            let merged = merge(AppUiConfigStore.makeDefault(), remote)
            await MainActor.run { self.config = merged }
            if let data = try? JSONSerialization.data(withJSONObject: merged),
               let raw = String(data: data, encoding: .utf8) {
                defaults.set(raw, forKey: cacheKey)
            }
        } catch {
            // 配置拉取失败时保留缓存配置，不影响原生功能。
        }
    }

    private func merge(_ base: [String: Any], _ remote: [String: Any]) -> [String: Any] {
        var out = base
        for (k, v) in remote { out[k] = v }
        return out
    }

    private static func makeDefault() -> [String: Any] {
        return [
            "version": 1,
            "brand_name": "爱剧AI",
            "top_nav": [
                ["key": "会员充值", "label": "会员充值"],
                ["key": "会员管理", "label": "会员管理", "admin_only": true],
                ["key": "开户代理", "label": "开户代理"]
            ],
            "quick_nav": [
                ["key": "AI翻唱工坊", "label": "AI翻唱工坊"],
                ["key": "AI直播工坊", "label": "AI直播工坊"],
                ["key": "AI视频工坊", "label": "AI视频工坊"],
                ["key": "项目管理", "label": "项目管理"],
                ["key": "API模型配置", "label": "API模型配置", "admin_only": true]
            ],
            "pages": [:],
            "features": [:],
            "texts": [:],
            "flags": [:]
        ]
    }

    var brandName: String {
        let s = (config["brand_name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? "爱剧AI" : s
    }

    func page(_ key: String) -> [String: Any]? {
        guard let pages = config["pages"] as? [String: Any] else { return nil }
        return pages[key] as? [String: Any]
    }

    /// 网页端配置 pages[key] 且 override_native=true 时，用原生动态页面覆盖同名核心页面（实时生效，无需发版）。
    /// iOS 使用 min_ios_build 做版本保护，不与 Android 的 min_version_code 混用。
    func overridePage(_ key: String, isAdmin: Bool) -> [String: Any]? {
        guard let p = page(key) else { return nil }
        if (p["hidden"] as? Bool) == true { return nil }
        if (p["admin_only"] as? Bool) == true && !isAdmin { return nil }
        if let platform = p["platform"] as? String {
            let pl = platform.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !pl.isEmpty && pl != "ios" && pl != "all" && pl != "both" { return nil }
        }
        if let platforms = p["platforms"] as? [String] {
            let pls = platforms.map { $0.lowercased() }
            if !pls.isEmpty && !pls.contains("ios") && !pls.contains("all") && !pls.contains("both") { return nil }
        }
        let want = (p["override_native"] as? Bool ?? false) || (p["override"] as? Bool ?? false) || (p["override_ios"] as? Bool ?? false)
        if !want { return nil }
        if let minIos = intValue(p["min_ios_build"]), minIos > 0 {
            let cur = Int((Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "0") ?? 0
            if cur < minIos { return nil }
        }
        return p
    }

    func quickNavLabels(isAdmin: Bool) -> [String] {
        let arr = (config["quick_nav"] as? [[String: Any]]) ?? []
        var out: [String] = []
        for o in arr {
            if (o["hidden"] as? Bool) == true { continue }
            if (o["admin_only"] as? Bool) == true && !isAdmin { continue }
            let label = ((o["label"] as? String) ?? (o["key"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if label.isEmpty || label == "剧情视频" { continue }
            if let menu = o["menu"] as? [[String: Any]], !menu.isEmpty {
                // iOS 快捷导航只展示一级入口；二级「剧情视频」与网页/安卓一致不显示。
            }
            out.append(label)
        }
        if !out.isEmpty { return out }
        return isAdmin
            ? ["AI翻唱工坊", "AI直播工坊", "AI视频工坊", "项目管理", "API模型配置"]
            : ["AI翻唱工坊", "AI直播工坊", "AI视频工坊", "项目管理"]
    }

    func topNavLabels(isAdmin: Bool) -> [String] {
        let arr = (config["top_nav"] as? [[String: Any]]) ?? []
        var out: [String] = []
        for o in arr {
            if (o["hidden"] as? Bool) == true { continue }
            if (o["admin_only"] as? Bool) == true && !isAdmin { continue }
            let label = ((o["label"] as? String) ?? (o["key"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !label.isEmpty { out.append(label) }
        }
        return out
    }

    private func intValue(_ any: Any?) -> Int? {
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String { return Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }
}
