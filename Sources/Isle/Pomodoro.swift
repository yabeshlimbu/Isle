import Foundation

/// Focus / break cycles that run on the shared countdown timer, so pausing and the
/// circle beside the notch work the same way as for a plain timer.
final class PomodoroModel: ObservableObject {
    enum Phase {
        case focus, shortBreak, longBreak

        var title: String {
            switch self {
            case .focus: return "Focus"
            case .shortBreak: return "Short break"
            case .longBreak: return "Long break"
            }
        }
    }

    /// nil = no Pomodoro running (the timer may still be running as a plain timer).
    @Published private(set) var phase: Phase?
    /// Which focus session of the cycle this is, starting at 1. A break belongs to the session before it.
    @Published private(set) var round = 1
    /// True while the next focus session waits for the user to start it.
    @Published private(set) var isWaiting = false

    private let timer: TimerModel
    private let settings: Settings

    init(timer: TimerModel, settings: Settings = .shared) {
        self.timer = timer
        self.settings = settings
    }

    var isActive: Bool { phase != nil }
    var rounds: Int { settings.pomodoroRounds }

    func start() {
        round = 1
        begin(.focus)
    }

    func stop() {
        phase = nil
        isWaiting = false
        timer.cancel()
    }

    func resume() {
        isWaiting = false
        timer.resume()
    }

    /// Jump straight to the next phase.
    func skip() {
        moveOn(waitBeforeFocus: false)
    }

    /// The countdown reached zero. Breaks start on their own; focus waits for the
    /// user unless they chose otherwise, so it doesn't run while they are away.
    func phaseFinished() {
        moveOn(waitBeforeFocus: !settings.pomodoroAutoFocus)
    }

    private func moveOn(waitBeforeFocus: Bool) {
        switch phase {
        case nil:
            return
        case .focus:
            begin(round >= rounds ? .longBreak : .shortBreak)
        case .shortBreak:
            round += 1
            begin(.focus, waiting: waitBeforeFocus)
        case .longBreak:
            round = 1
            begin(.focus, waiting: waitBeforeFocus)
        }
    }

    private func begin(_ next: Phase, waiting: Bool = false) {
        phase = next
        isWaiting = waiting
        timer.start(TimeInterval(minutes(next) * 60))
        if waiting { timer.pause() }
    }

    func minutes(_ phase: Phase) -> Int {
        switch phase {
        case .focus: return settings.pomodoroFocus
        case .shortBreak: return settings.pomodoroShortBreak
        case .longBreak: return settings.pomodoroLongBreak
        }
    }
}
