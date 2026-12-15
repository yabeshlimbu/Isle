import SwiftUI

/// Shown on the Shelf after photos are dropped on "Compress": pick how small
/// each photo should be, then compress.
struct CompressPicker: View {
    @ObservedObject var state: IslandState
    let converter: Converter
    /// nil = "Same look" (smallest with no visible change).
    @State private var target: Int?

    private static let minBytes = 50_000
    private static let presetSizes = [10_000_000, 5_000_000, 2_000_000, 1_000_000, 500_000, 200_000, 100_000]

    private var photos: [URL] { state.compressFiles }

    var body: some View {
        let sizes = photos.map(Converter.fileSize)
        let largest = sizes.max() ?? 0
        let total = sizes.reduce(0, +)

        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                Text("Compress \(plural(photos.count, "photo"))").fontWeight(.bold)
                Text("· \(Converter.bytes(total)) now\(photos.count > 1 ? " · largest \(Converter.bytes(largest))" : "")")
                    .foregroundStyle(.secondary)
                Spacer()
                Button { state.compressFiles = [] } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.white.opacity(0.6))
                }
                .buttonStyle(PressStyle())
                .help("Cancel")
            }
            .font(.system(size: 12))

            HStack(spacing: 6) {
                SizeChip(title: "Same look", selected: target == nil) { target = nil }
                ForEach(presets(below: largest), id: \.self) { size in
                    SizeChip(title: Converter.bytes(size), selected: target == size) { target = size }
                }
            }

            if largest > Self.minBytes * 2 {
                HStack(spacing: 8) {
                    Text(photos.count > 1 ? "Max size each" : "Max size")
                        .foregroundStyle(.secondary)
                    Slider(value: Binding(
                        get: { position(of: target ?? largest, largest: largest) },
                        set: { target = Self.rounded(size(at: $0, largest: largest)) }
                    ), in: 0...1)
                    .controlSize(.mini)
                    Text(target.map(Converter.bytes) ?? "Same look")
                        .monospacedDigit()
                        .fontWeight(.semibold)
                        .frame(width: 66, alignment: .trailing)
                }
                .font(.system(size: 11))
            }

            HStack(spacing: 8) {
                Text(hint(largest: largest))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Button {
                    converter.compress(photos, target: target.map { .maxBytes($0) } ?? .sameLook)
                    state.compressFiles = []
                } label: {
                    Text("Compress")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.accentColor))
                        .foregroundStyle(.white)
                }
                .buttonStyle(PressStyle())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
    }

    private func hint(largest: Int) -> String {
        guard let target else { return "Smallest file with no visible change · full resolution kept" }
        if largest <= target { return "Already under \(Converter.bytes(target)) · only lossless savings" }
        return "Highest quality that fits · resolution lowered only if it must"
    }

    /// Up to four handy sizes smaller than the biggest photo.
    private func presets(below largest: Int) -> [Int] {
        Array(Self.presetSizes.filter { $0 < Int(Double(largest) * 0.9) }.prefix(4))
    }

    // Log scale, so small sizes get as much slider travel as big ones.
    private func position(of bytes: Int, largest: Int) -> Double {
        let lo = log(Double(Self.minBytes)), hi = log(Double(largest))
        return hi > lo ? min(1, max(0, (log(Double(max(bytes, 1))) - lo) / (hi - lo))) : 1
    }

    private func size(at position: Double, largest: Int) -> Int {
        let lo = log(Double(Self.minBytes)), hi = log(Double(largest))
        return Int(exp(lo + (hi - lo) * position))
    }

    /// 0.1 MB steps above 1 MB, 10 KB steps below.
    private static func rounded(_ bytes: Int) -> Int {
        let step = bytes >= 1_000_000 ? 100_000 : 10_000
        return max(step, (bytes + step / 2) / step * step)
    }
}

private struct SizeChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.white.opacity(selected ? 0.9 : 0.12)))
                .foregroundStyle(selected ? Color.black : Color.white)
        }
        .buttonStyle(PressStyle())
    }
}
