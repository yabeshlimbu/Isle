import Combine
import Foundation

/// Decides how strongly the notch's edge is tinted when the Mac runs hot (off by default).
final class HeatModel: ObservableObject {
    struct Tint: Equatable {
        let strength: Double   // 0 (hidden) ... 1
        let hot: Bool          // red instead of orange
        static let none = Tint(strength: 0, hot: false)

        /// Fades in from `warmFrom` and turns red at `hotFrom`.
        init(celsius: Double) {
            let raw = (celsius - HeatModel.warmFrom) / (HeatModel.hotFrom - HeatModel.warmFrom)
            // Steps of 0.1, so the view only redraws when there's a visible change.
            strength = (min(max(raw, 0), 1) * 10).rounded() / 10
            hot = celsius >= HeatModel.hotFrom
        }

        private init(strength: Double, hot: Bool) {
            self.strength = strength
            self.hot = hot
        }
    }

    static let warmFrom = 80.0   // °C
    static let hotFrom = 95.0

    @Published private(set) var tint = Tint.none

    private var filter = SteadyTemperature()
    private var cancellables = Set<AnyCancellable>()

    init(stats: SystemStats, settings: Settings = .shared) {
        // SystemStats stores cpuTemp just before gpuTemp, so this fires once per sample with both up to date.
        stats.$gpuTemp.combineLatest(settings.$showHeatTint).sink { [weak self, weak stats] gpu, enabled in
            guard let self else { return }
            var new = Tint.none
            if enabled, let temp = [stats?.cpuTemp, gpu].compactMap({ $0 }).max() {
                new = Tint(celsius: self.filter.add(temp))
            } else {
                self.filter = SteadyTemperature()
            }
            if new != self.tint { self.tint = new }
        }.store(in: &cancellables)
    }
}

/// Follows a temperature only once it has held for about 10 seconds. The hottest sensor
/// jumps around during normal work, and the tint shouldn't flicker along with it.
struct SteadyTemperature {
    static let samples = 6   // one every 2 seconds
    private var recent: [Double] = []
    private var value = 0.0

    mutating func add(_ temp: Double) -> Double {
        recent.append(temp)
        if recent.count > Self.samples { recent.removeFirst() }
        guard recent.count == Self.samples, let low = recent.min(), let high = recent.max() else { return value }
        value = min(max(value, low), high)   // moves only when every recent sample is past it
        return value
    }
}
