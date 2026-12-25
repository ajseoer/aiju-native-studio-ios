import Foundation
import UIKit
import AVFoundation

/// 返回桌面后保持网页端后台任务与成功/失败提示音继续播放：
/// 1) 开启 AVAudioSession playback，配合 Info.plist 的 UIBackgroundModes=audio；
/// 2) 有任务时申请后台任务时间，任务结束后延迟关闭音频会话，保证提示音播完。
final class BackgroundAudioKeeper {
    static let shared = BackgroundAudioKeeper()

    private var taskActive = false
    private var bgTaskId: UIBackgroundTaskIdentifier = .invalid
    private var observers: [NSObjectProtocol] = []

    private init() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self = self else { return }
            if let num = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber,
               let type = AVAudioSession.InterruptionType(rawValue: num.uintValue),
               type == .ended {
                self.configureSession()
            }
        })
        observers.append(nc.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            self.configureSession()
            if self.taskActive { self.beginBgTask() }
        })
        observers.append(nc.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.configureSession()
        })
    }

    func activate() {
        configureSession()
    }

    func configureSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
        }
    }

    func setTaskActive(_ active: Bool) {
        taskActive = active
        if active {
            configureSession()
            beginBgTask()
        } else {
            endBgTask()
            DispatchQueue.main.asyncAfter(deadline: .now() + 6.0) { [weak self] in
                guard let self = self, !self.taskActive else { return }
                try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
            }
        }
    }

    private func beginBgTask() {
        guard bgTaskId == .invalid else { return }
        bgTaskId = UIApplication.shared.beginBackgroundTask(withName: "aiju-background-tasks") { [weak self] in
            self?.endBgTask()
        }
    }

    private func endBgTask() {
        guard bgTaskId != .invalid else { return }
        UIApplication.shared.endBackgroundTask(bgTaskId)
        bgTaskId = .invalid
    }
}
