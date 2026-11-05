import AppKit
import DeskPalCore

/// PetController の生成と破棄、更新ループ、画面変化・スリープの通知を配る（DESIGN.md 10章）。
/// MVPでは1体だけだが、複数体に対応できるよう最初から配列で持つ
@MainActor
final class PetManager: NSObject {
    private static let framesPerSecond: Double = 30

    private(set) var controllers: [PetController] = []
    var contextMenuProvider: (() -> NSMenu?)?

    private var timer: Timer?
    private var lastTick: TimeInterval?
    private var isPaused = false
    private var isSleeping = false
    private var isSpeechEnabled = true

    override init() {
        super.init()
        NotificationCenter.default.addObserver(
            self, selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    /// MVPでは1体だけ。すでにいれば差し替え、いなければ作る
    func show(_ character: LoadedCharacter) {
        if let controller = controllers.first {
            controller.swapCharacter(character)
        } else {
            let controller = PetController(character: character)
            controller.isSpeechEnabled = isSpeechEnabled
            controller.contextMenuProvider = { [weak self] in self?.contextMenuProvider?() }
            controllers.append(controller)
            controller.spawn()
        }
        if isPaused { controllers.forEach { $0.showPausedFrame() } }
        updateTimer()
    }

    func removeAll() {
        controllers.forEach { $0.close() }
        controllers.removeAll()
        updateTimer()
    }

    /// 一時停止中もウィンドウは表示したまま、idle の最初のフレームで固定する
    func setPaused(_ paused: Bool) {
        isPaused = paused
        if paused { controllers.forEach { $0.showPausedFrame() } }
        updateTimer()
    }

    func setSpeechEnabled(_ enabled: Bool) {
        isSpeechEnabled = enabled
        controllers.forEach { $0.isSpeechEnabled = enabled }
    }

    // MARK: - 更新ループ

    /// 一時停止中もタイマーは止めない（カーソルが近づいたときの半透明だけは動かす）
    private func updateTimer() {
        let shouldRun = !isSleeping && !controllers.isEmpty
        if shouldRun, timer == nil {
            lastTick = nil
            let timer = Timer(timeInterval: 1 / Self.framesPerSecond, target: self,
                              selector: #selector(tick), userInfo: nil, repeats: true)
            timer.tolerance = 0.25 / Self.framesPerSecond
            // メニューの表示中やドラッグ中も止まらないように .common モードに登録する
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        } else if !shouldRun, let timer {
            timer.invalidate()
            self.timer = nil
        }
    }

    @objc private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = lastTick.map { now - $0 } ?? 0
        lastTick = now
        for controller in controllers {
            if isPaused {
                controller.updateHoverFade(dt: dt)
            } else {
                controller.tick(dt: dt)
            }
        }
    }

    // MARK: - 通知

    @objc private func screenParametersChanged() {
        controllers.forEach { $0.screenParametersChanged() }
    }

    @objc private func willSleep() {
        isSleeping = true
        updateTimer()
    }

    /// 前回のtickの時刻を戻してから再開する（updateTimer で lastTick = nil にする）
    @objc private func didWake() {
        isSleeping = false
        updateTimer()
    }
}
