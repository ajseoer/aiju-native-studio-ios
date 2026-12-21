import Foundation
import AVFoundation
import AudioToolbox

/// 任务成功 / 失败提示音；不用于打开功能、返回桌面等普通点击。
final class AijuFeedback {
    static let shared = AijuFeedback()
    private var successPlayer: AVAudioPlayer?
    private var failPlayer: AVAudioPlayer?
    private var lastPlay: TimeInterval = 0

    private init() {
        if let u = Bundle.main.url(forResource: "aiju_success", withExtension: "mp3") {
            successPlayer = try? AVAudioPlayer(contentsOf: u)
            successPlayer?.prepareToPlay()
        }
        if let u = Bundle.main.url(forResource: "aiju_fail", withExtension: "mp3") {
            failPlayer = try? AVAudioPlayer(contentsOf: u)
            failPlayer?.prepareToPlay()
        }
    }

    func success() { play(successPlayer, fallback: 1057) }
    func failure() { play(failPlayer, fallback: 1007) }

    private func play(_ player: AVAudioPlayer?, fallback: SystemSoundID) {
        let now = Date().timeIntervalSince1970
        if now - lastPlay < 0.28 { return }
        lastPlay = now
        if let p = player {
            p.currentTime = 0
            p.volume = 0.7
            p.play()
        } else {
            AudioServicesPlaySystemSound(fallback)
        }
    }

    func auto(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return }
        if text.contains("已复制") || text.contains("复制成功") || text.contains("已重来") || text.contains("已打开") { return }
        let failWords = ["失败", "错误", "异常", "不可", "不能", "无法", "无效", "超时", "不足", "未找到", "请先", "超出", "限制", "中断"]
        if failWords.contains(where: { text.contains($0) }) {
            failure()
            return
        }
        let okWords = ["成功", "完成", "已保存", "已下载", "已上传", "已生成", "已删除", "已创建", "已修改", "已重命名", "已恢复", "已停止", "就绪", "已更新", "已导入", "已导出"]
        if okWords.contains(where: { text.contains($0) }) { success() }
    }
}
