import Combine
import CoreGraphics
import SwiftUI

/// Time-based nudges that dip the notch for a moment (each one is off by default).
final class ReminderModel: ObservableObject {
    enum Note: Equatable {
        case eyeRest
        case time(String)
    }

    @Published private(set) var note: Note?
    @Published private(set) var night = false

    private var cancellables = Set<AnyCancellable>()

    private static let tickSeconds = 5.0
    private let settings: Settings
    private var work = ScreenTime()
    private var lastHour = Calendar.current.component(.hour, from: Date())
    private var clearWork: DispatchWorkItem?
    private var timer: Timer?

    init(settings: Settings = .shared) {
        self.settings = settings
        // Apply the switch right away rather than at the next tick.
        settings.$nightMode.sink { [weak self] on in self?.updateNight(enabled: on, at: Date()) }
            .store(in: &cancellables)
    }

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: Self.tickSeconds, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = Date()
        updateNight(enabled: settings.nightMode, at: now)
        let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
        if let hour = parts.hour, hour != lastHour {
            lastHour = hour
            // Only near the top of the hour, so waking the Mac later doesn't chime late.
            if settings.hourChime, parts.minute == 0 { show(.time(now.formatted(date: .omitted, time: .shortened)), for: 4) }
        }
        if settings.eyeRest {
            if work.add(Self.tickSeconds, idle: Self.idleSeconds()) { show(.eyeRest, for: 20) }
        } else {
            work = ScreenTime()
        }
    }

    static func isNight(hour: Int) -> Bool { hour >= 21 || hour < 7 }

    private func updateNight(enabled: Bool, at date: Date) {
        let new = enabled && Self.isNight(hour: Calendar.current.component(.hour, from: date))
        if new != night { night = new }
    }

    /// Time since the last key press or pointer movement. Needs no permission.
    private static func idleSeconds() -> Double {
        guard let any = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any)
    }

    private func show(_ new: Note, for seconds: TimeInterval) {
        clearWork?.cancel()
        note = new
        let work = DispatchWorkItem { [weak self] in self?.note = nil }
        clearWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}

/// Counts time spent at the Mac. A couple of minutes away counts as a rest.
struct ScreenTime {
    static let limit = 20.0 * 60
    private var active = 0.0

    /// Returns true when it's time for a break.
    mutating func add(_ seconds: Double, idle: Double) -> Bool {
        if idle >= 120 { active = 0 } else if idle < 60 { active += seconds }
        guard active >= Self.limit else { return false }
        active = 0
        return true
    }
}

/// What shows under the notch for a reminder.
struct ReminderLine: View {
    let note: ReminderModel.Note

    var body: some View {
        Group {
            switch note {
            case .time(let text):
                Text(text).font(.system(size: 13, weight: .medium)).monospacedDigit()
            case .eyeRest:
                HStack(spacing: 14) {
                    Circle().frame(width: 7, height: 7)
                    Circle().frame(width: 7, height: 7)
                }
                .accessibilityElement()
                .accessibilityLabel("Look away for twenty seconds")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 5)
    }
}
