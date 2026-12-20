import Combine
import SwiftUI

/// Short, quiet signals drawn around the notch (each one is off by default).
final class EdgeModel: ObservableObject {
    enum Flash: Hashable {
        case charge(Double)   // battery level, 0...1
        case copy
    }

    @Published private(set) var flash: Flash?
    @Published private(set) var lowBattery = false

    static let lowLevel = 15   // percent

    private let settings: Settings
    private var clearWork: DispatchWorkItem?
    private var cancellables = Set<AnyCancellable>()

    init(battery: BatteryMonitor, clipboard: ClipboardHistory, settings: Settings = .shared) {
        self.settings = settings
        clipboard.onNewCopy = { [weak self] in
            guard let self, self.settings.copyBlink else { return }
            self.show(.copy, for: 0.35)
        }
        battery.onPlugIn = { [weak self] level in
            guard let self, self.settings.chargeSweep else { return }
            self.show(.charge(Double(level) / 100), for: 2.4)
        }
        battery.$level.combineLatest(battery.$charging, settings.$lowBatteryEmber).sink { [weak self] level, charging, on in
            let low = on && !charging && (level ?? 100) < Self.lowLevel
            if self?.lowBattery != low { self?.lowBattery = low }
        }.store(in: &cancellables)
    }

    private func show(_ new: Flash, for seconds: TimeInterval) {
        clearWork?.cancel()
        flash = new
        let work = DispatchWorkItem { [weak self] in self?.flash = nil }
        clearWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}

/// The notch outline as an open line, for glows.
struct NotchEdge: Shape {
    var notch: NotchShape
    var animatableData: CGFloat {
        get { notch.animatableData }
        set { notch.animatableData = newValue }
    }
    func path(in rect: CGRect) -> Path { notch.edge(in: rect) }
}

struct FlashEdge: View {
    let shape: NotchShape
    let flash: EdgeModel.Flash

    var body: some View {
        Group {
            switch flash {
            case .charge(let level): ChargeSweep(shape: shape, level: level)
            case .copy:
                NotchEdge(notch: shape)
                    .stroke(Color.white.opacity(0.9), lineWidth: 3)
                    .shadow(color: .white.opacity(0.5), radius: 4)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A green line that runs along the notch and stops at the battery level.
private struct ChargeSweep: View {
    let shape: NotchShape
    let level: Double
    @State private var progress = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NotchEdge(notch: shape)
            .trim(from: 0, to: reduceMotion ? level : progress)
            .stroke(Color.green, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .shadow(color: .green.opacity(0.6), radius: 4)
            .onAppear { withAnimation(.easeInOut(duration: 1.4)) { progress = level } }
    }
}

/// A small red dot that slowly pulses while the battery is low.
struct Ember: View {
    @State private var dim = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .fill(Color(red: 1, green: 0.3, blue: 0.25))
            .frame(width: 7, height: 7)
            .shadow(color: .red.opacity(0.7), radius: 3)
            .opacity(dim ? 0.25 : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { dim = true }
            }
            .allowsHitTesting(false)
            .accessibilityLabel("Battery low")
    }
}
