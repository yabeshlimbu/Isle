import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Black notch shape: concave top corners that blend into the bezel, rounded bottom.
struct NotchShape: Shape {
    var flare: CGFloat
    var bottomRadius: CGFloat

    var animatableData: CGFloat {
        get { bottomRadius }
        set { bottomRadius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = edge(in: rect)
        p.closeSubpath()
        return p
    }

    /// The outline without the top side, which touches the edge of the screen.
    func edge(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height, t = flare
        let b = max(0, min(bottomRadius, h - t, (w - 2 * t) / 2))
        var p = Path()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addQuadCurve(to: CGPoint(x: t, y: t), control: CGPoint(x: t, y: 0))
        p.addLine(to: CGPoint(x: t, y: h - b))
        p.addQuadCurve(to: CGPoint(x: t + b, y: h), control: CGPoint(x: t, y: h))
        p.addLine(to: CGPoint(x: w - t - b, y: h))
        p.addQuadCurve(to: CGPoint(x: w - t, y: h - b), control: CGPoint(x: w - t, y: h))
        p.addLine(to: CGPoint(x: w - t, y: t))
        p.addQuadCurve(to: CGPoint(x: w, y: 0), control: CGPoint(x: w - t, y: 0))
        return p
    }
}

/// A thin glowing line along the notch: orange when the Mac is warm, red when it's hot.
struct HeatEdge: View {
    let shape: NotchShape
    let tint: HeatModel.Tint

    var body: some View {
        let color = tint.hot ? Color(red: 1, green: 0.35, blue: 0.32) : Color(red: 1, green: 0.62, blue: 0.27)
        NotchEdge(notch: shape)
            .stroke(color, lineWidth: 3)
            .shadow(color: color.opacity(0.6), radius: 4)
            .opacity(tint.strength)
            .animation(.easeInOut(duration: 1), value: tint)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct IslandView: View {
    @ObservedObject var state: IslandState
    let features: Features
    @ObservedObject private var music: NowPlaying
    @ObservedObject private var lyrics: LyricsModel
    @ObservedObject private var heat: HeatModel
    @ObservedObject private var edge: EdgeModel
    @ObservedObject private var volume: VolumeModel
    @ObservedObject private var reminders: ReminderModel
    @ObservedObject private var activities: ActivityCenter

    init(state: IslandState, features: Features) {
        self.state = state
        self.features = features
        _music = ObservedObject(wrappedValue: features.music)
        _lyrics = ObservedObject(wrappedValue: features.lyrics)
        _heat = ObservedObject(wrappedValue: features.heat)
        _edge = ObservedObject(wrappedValue: features.edge)
        _volume = ObservedObject(wrappedValue: features.volume)
        _reminders = ObservedObject(wrappedValue: features.reminders)
        _activities = ObservedObject(wrappedValue: features.activities)
    }

    private var live: Bool { music.track?.playing ?? false }

    var body: some View {
        let showBanner = !state.expanded && state.banner != nil
        // A reminder borrows the lyric's space for a few seconds, playing or not.
        let note = state.expanded || showBanner ? nil : reminders.note
        let showLyric = note == nil && !state.expanded && !showBanner && live && lyrics.line != nil
        let size = IslandMetrics.size(notch: state.notchSize, expanded: state.expanded, live: live,
                                      banner: showBanner, lyric: showLyric || note != nil)
        let shape = NotchShape(flare: IslandMetrics.flare, bottomRadius: state.expanded ? 24 : showBanner ? 20 : showLyric || note != nil ? 14 : 10)
        let showCircles = !state.expanded && !showBanner

        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                shape.fill(Color.black)

                if state.expanded {
                    ExpandedContent(state: state, features: features)
                        .padding(.horizontal, IslandMetrics.flare + 18)
                        .padding(.bottom, 14)
                        .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
                        .overlay(alignment: .bottom) {
                            if let level = volume.level { VolumeLine(level: level).padding(.bottom, 4) }
                        }
                } else if showBanner, let banner = state.banner {
                    BannerView(banner: banner)
                        .padding(.horizontal, IslandMetrics.flare)
                        .padding(.top, state.notchSize.height)
                        .onTapGesture { state.tapBanner() }
                        .id(banner.id)
                        .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
                } else if live || note != nil {
                    VStack(spacing: 0) {
                        if live {
                            CollapsedContent(music: music, notchWidth: state.notchSize.width)
                                .frame(height: state.notchSize.height)
                        } else {
                            Color.clear.frame(height: state.notchSize.height)
                        }
                        if let note {
                            ReminderLine(note: note)
                                .frame(height: IslandMetrics.lyricHeight)
                                .transition(.opacity)
                        }
                        if showLyric, let line = lyrics.line {
                            LyricLine(line: line)
                                .frame(height: IslandMetrics.lyricHeight)
                                .transition(.opacity)
                        }
                    }
                    .padding(.horizontal, IslandMetrics.flare)
                    .transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipShape(shape)
            .overlay(
                shape.stroke(Color.white.opacity(state.dropTargeted ? 0.5 : 0), lineWidth: 2)
            )
            .shadow(color: .black.opacity(state.expanded || showBanner ? 0.4 : 0), radius: 14, y: 6)
            .overlay {
                // A short signal takes over from the heat tint, so only one edge effect shows.
                // The charge sweep also runs around the open island; the others stay on the notch.
                if let flash = edge.flash, !state.expanded || flash.showsWhenExpanded {
                    FlashEdge(shape: shape, flash: flash).id(flash).transition(.opacity)
                } else if !state.expanded {
                    HeatEdge(shape: shape, tint: heat.tint).transition(.opacity)
                }
            }
            // Sits just past the right-hand circles, outside the hardware notch.
            .overlay(alignment: .topTrailing) {
                if showCircles && edge.lowBattery {
                    let taken = activities.right.isEmpty ? 0 : circlesWidth(activities.right.count) + IslandMetrics.circleGap
                    Ember()
                        .frame(height: state.notchSize.height)
                        .offset(x: taken + 7 + IslandMetrics.circleGap)
                }
            }
            // Activity circles ride beside the notch, so the notch keeps the music.
            .overlay(alignment: .topLeading) {
                if showCircles && !activities.left.isEmpty {
                    circles(activities.left)
                        .offset(x: -(circlesWidth(activities.left.count) + IslandMetrics.circleGap))
                }
            }
            .overlay(alignment: .topTrailing) {
                if showCircles && !activities.right.isEmpty {
                    circles(activities.right)
                        .offset(x: circlesWidth(activities.right.count) + IslandMetrics.circleGap)
                }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: live)
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: showLyric)
        .animation(.easeOut(duration: 0.3), value: edge.flash)
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: reminders.note)
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: state.banner)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: activities.left)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: activities.right)
        .animation(.easeOut(duration: 0.15), value: state.tab)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .colorMultiply(reminders.night ? Color(red: 0.9, green: 0.74, blue: 0.56) : .white)
    }
}

extension IslandView {
    private func circlesWidth(_ count: Int) -> CGFloat {
        let d = IslandMetrics.circleDiameter(notch: state.notchSize)
        return CGFloat(count) * d + CGFloat(max(count - 1, 0)) * IslandMetrics.circleGap
    }

    private func circles(_ kinds: [ActivityKind]) -> some View {
        let d = IslandMetrics.circleDiameter(notch: state.notchSize)
        return ActivityCircles(kinds: kinds, diameter: d, features: features) { state.openActivity($0) }
            .frame(height: state.notchSize.height)
            .fixedSize()
    }
}

// MARK: - Collapsed ("live activity") state

struct CollapsedContent: View {
    @ObservedObject var music: NowPlaying
    let notchWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "waveform")
                .symbolEffect(.variableColor.iterative, isActive: true)
                .foregroundStyle(.green)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: IslandMetrics.liveWing)

            Spacer(minLength: notchWidth)

            Group {
                if let img = music.artwork {
                    Image(nsImage: img)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 16, height: 16)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                } else if let id = music.track?.bundleID, !id.isEmpty {
                    AppIcon(bundleID: id).frame(width: 16, height: 16)
                } else {
                    Image(systemName: "music.note").font(.system(size: 12))
                }
            }
            .frame(width: IslandMetrics.liveWing)
        }
    }
}

/// The current lyric under the notch; three dots during instrumental parts.
struct LyricLine: View {
    let line: LyricsModel.Line
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Text(line.text.isEmpty ? "• • •" : line.text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(line.text.isEmpty ? 0.5 : 1))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .truncationMode(.tail)
                .id(line.index)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: reduceMotion ? 0 : 6)),
                                        removal: .opacity))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 12)
        .padding(.bottom, 5)
        .animation(.easeOut(duration: 0.25), value: line)
    }
}

/// The thin level line shown while scrolling to change the volume.
struct VolumeLine: View {
    let level: Double

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 9))
                .frame(width: 16)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.18))
                Capsule().fill(.white).frame(width: 120 * level)
            }
            .frame(width: 120, height: 3)
        }
        .accessibilityElement()
        .accessibilityLabel("Volume")
        .accessibilityValue("\(Int((level * 100).rounded())) percent")
    }
}

// MARK: - Expanded state

struct ExpandedContent: View {
    @ObservedObject var state: IslandState
    let features: Features

    var body: some View {
        VStack(spacing: 0) {
            Header(state: state, keepAwake: features.keepAwake, battery: features.battery)
                .frame(height: state.notchSize.height)
            Group {
                if state.dragging {
                    DropZonesView(state: state) { zone, providers in handleDrop(zone, providers) }
                } else {
                    tabContent
                        .onDrop(of: [.fileURL], isTargeted: Binding(get: { state.dropTargeted },
                                                                    set: { state.dropTargeted = $0 })) { providers in
                            handleDrop(.shelf, providers)
                            return true
                        }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, 6)
        }
    }

    @ViewBuilder private var tabContent: some View {
        switch state.tab {
        case .home: HomeTab(features: features)
        case .calendar: CalendarPanel(model: features.calendar)
        case .timer: TimerPanel(timer: features.timer, pomodoro: features.pomodoro)
        case .clipboard: ClipboardPanel(model: features.clipboard)
        case .shelf: ShelfPanel(shelf: features.shelf, converter: features.converter, state: state)
        case .notes: NotesPanel(notes: features.notes)
        case .camera: CameraPanel(camera: features.camera)
        }
    }

    private func handleDrop(_ zone: DropZone, _ providers: [NSItemProvider]) {
        let fallback = state.dragFiles
        loadFileURLs(providers) { loaded in
            let urls = loaded.isEmpty ? fallback : loaded
            switch zone {
            case .shelf: urls.forEach { features.shelf.add($0) }
            case .compress:
                let photos = urls.filter(Converter.isCompressible)
                if photos.isEmpty { features.converter.compress(urls) }   // shows why
                else { state.compressFiles = photos }
            case .pdf: features.converter.makePDF(urls)
            case .jpg, .heic, .png:
                if let format = zone.format { features.converter.convert(urls, to: format) }
            }
            state.tab = .shelf
            state.dragging = false
            state.hoveredZone = nil
            state.dropTargeted = false
        }
    }
}

/// Tabs on the left of the notch, quick toggles on the right.
struct Header: View {
    @ObservedObject var state: IslandState
    @ObservedObject var keepAwake: KeepAwake
    @ObservedObject var battery: BatteryMonitor

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(IslandTab.allCases) { tab in
                    let selected = state.tab == tab
                    Button { state.tab = tab } label: {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 24, height: 22)
                            .foregroundStyle(Color.white.opacity(selected ? 1 : 0.45))
                            .background(Capsule().fill(Color.white.opacity(selected ? 0.16 : 0)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    .help(tab.title)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Keep everything clear of the camera housing, which has no pixels.
            Color.clear.frame(width: state.notchSize.width + 16)
            HStack(spacing: 8) {
                Button {
                    NotificationCenter.default.post(name: .openIsleSettings, object: nil)
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help("Settings")

                Button { keepAwake.toggle() } label: {
                    Image(systemName: keepAwake.isOn ? "cup.and.saucer.fill" : "cup.and.saucer")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(keepAwake.isOn ? Color.yellow : Color.white.opacity(0.5))
                        .frame(width: 22, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help(keepAwake.isOn ? "Keep awake is ON (click to turn off)" : "Keep your Mac awake")

                if let level = battery.level {
                    HStack(spacing: 3) {
                        Text("\(level)%").monospacedDigit()
                        Image(systemName: battery.symbol)
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(battery.charging ? Color.green : Color.white.opacity(0.7))
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

struct HomeTab: View {
    let features: Features
    var body: some View {
        HStack(spacing: 18) {
            QuotePanel(quotes: features.quotes).frame(width: 165)
            Separator()
            MusicPanel(music: features.music).frame(maxWidth: .infinity)
            Separator()
            StatsPanel(stats: features.stats).frame(width: 140)
        }
    }
}

struct Separator: View {
    var body: some View {
        Rectangle().fill(.white.opacity(0.12)).frame(width: 1).padding(.vertical, 10)
    }
}

struct QuotePanel: View {
    @ObservedObject var quotes: QuoteModel

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: "quote.opening")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.orange)
            Text(quotes.current.text)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .lineLimit(5)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
            Text("— \(quotes.current.author)")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .id(quotes.current.text)
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.4), value: quotes.current)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeInOut(duration: 0.4)) { quotes.next() } }
        .help("A new quote every 5 minutes · click for another")
    }
}

struct MusicPanel: View {
    @ObservedObject var music: NowPlaying
    @ObservedObject private var settings = Settings.shared

    var body: some View {
        if let t = music.track {
            HStack(spacing: 12) {
                MediaArtworkView(track: t, artwork: music.artwork)
                    .frame(width: 48, height: 48)
                    .onTapGesture { music.openApp() }
                    .help("Click to open app")
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                            Text(t.artist.isEmpty ? "Unknown" : t.artist)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { music.openApp() }
                        .help("Click to open app")
                        if LyricsModel.players.contains(t.bundleID) { lyricsButton }
                    }

                    SeekBar(position: t.position, duration: t.duration) { music.seek(toFraction: $0) }
                    HStack(spacing: 20) {
                        IconButton(symbol: "backward.fill") { music.previous() }
                        IconButton(symbol: t.playing ? "pause.fill" : "play.fill", size: 18) { music.playPause() }
                        IconButton(symbol: "forward.fill") { music.next() }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        } else if music.permissionDenied {
            VStack(spacing: 8) {
                Text("Allow Isle to control Music / Spotify to see what's playing")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                PillButton(title: "Open Privacy Settings") { openPrivacySettings("Privacy_Automation") }
            }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "music.note").font(.system(size: 20))
                Text("Nothing playing right now")
                    .font(.system(size: 11))
                    .multilineTextAlignment(.center)
                if music.needsDeveloperTools {
                    Text("To see Safari, YouTube and other apps, install Apple's Command Line Tools, then reopen Isle")
                        .font(.system(size: 10))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(.secondary)
        }
    }

    private var lyricsButton: some View {
        Button { settings.showLyrics.toggle() } label: {
            Image(systemName: settings.showLyrics ? "quote.bubble.fill" : "quote.bubble")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(settings.showLyrics ? Color.green : Color.white.opacity(0.5))
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Lyrics")
        .accessibilityValue(settings.showLyrics ? "On" : "Off")
        .help(settings.showLyrics ? "Lyrics are ON (click to turn off)"
                                  : "Show lyrics under the notch (looks songs up on LRCLIB)")
    }
}

struct MediaArtworkView: View {
    let track: NowPlaying.Track
    let artwork: NSImage?

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if let img = artwork {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
                    )
            } else if !track.bundleID.isEmpty {
                AppIcon(bundleID: track.bundleID)
                    .frame(width: 48, height: 48)
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.white.opacity(0.1))
                    .overlay(Image(systemName: "music.note").font(.system(size: 20)))
                    .frame(width: 48, height: 48)
            }
        }
    }
}

// MARK: - Small building blocks

struct IconButton: View {
    let symbol: String
    var size: CGFloat = 14
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: 28, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

/// Song progress that can be clicked or dragged to jump to another point.
struct SeekBar: View {
    let position: Double
    let duration: Double
    let onSeek: (Double) -> Void

    @State private var dragFraction: Double?
    @State private var hovering = false

    private var fraction: Double {
        let f = dragFraction ?? (duration > 0 ? position / duration : 0)
        return f.isFinite ? max(0, min(f, 1)) : 0
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.18))
                Capsule().fill(.white).frame(width: geo.size.width * fraction)
            }
            .frame(height: hovering || dragFraction != nil ? 6 : 3)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())   // the whole row is clickable, not just the thin line
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { dragFraction = max(0, min($0.location.x / max(geo.size.width, 1), 1)) }
                    .onEnded {
                        onSeek(max(0, min($0.location.x / max(geo.size.width, 1), 1)))
                        dragFraction = nil
                    }
            )
        }
        .frame(height: 13)
        .padding(.vertical, -4)   // bigger click area without changing the layout
        .padding(.top, 1)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .allowsHitTesting(duration > 0)
        .help("Click or drag to skip to another part of the song")
    }
}

struct AppIcon: View {
    let bundleID: String
    private static var cache: [String: NSImage] = [:]   // main thread only (views)

    private static func icon(for id: String) -> NSImage? {
        if let cached = cache[id] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        let img = NSWorkspace.shared.icon(forFile: url.path)
        cache[id] = img
        return img
    }

    var body: some View {
        if let img = Self.icon(for: bundleID) {
            Image(nsImage: img).resizable().scaledToFit()
        } else {
            Image(systemName: "music.note")
        }
    }
}
