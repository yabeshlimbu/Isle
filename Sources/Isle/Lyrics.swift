import Combine
import Foundation

/// Time-synced lyrics for the current song, one line at a time (off by default).
///
/// Lyrics come from LRCLIB (https://lrclib.net). Only songs in Music and Spotify are
/// looked up, so titles of web pages and videos are never sent anywhere.
final class LyricsModel: ObservableObject {
    struct Line: Equatable {
        let index: Int      // -1 before the first line
        let text: String    // empty during instrumental parts
    }

    /// The line to show now; nil when there's nothing to show.
    @Published private(set) var line: Line?

    /// Apps whose songs get lyrics.
    static let players: Set<String> = ["com.apple.Music", "com.spotify.client"]
    private static let lead = 0.2   // show lines slightly early, so the animation lands on time
    private static let maxCached = 50

    private struct Song: Hashable {
        let title: String
        let artist: String
        let seconds: Int
    }

    private var enabled = false
    private var track: NowPlaying.Track?
    private var anchor = Date()            // when `track.position` was true
    private var song: Song?
    private var lines: [LRC.Line] = []
    private var cache: [Song: [LRC.Line]] = [:]   // an empty list means "no lyrics exist"
    private var fetchWork: DispatchWorkItem?
    private var lineWork: DispatchWorkItem?
    private var cancellables = Set<AnyCancellable>()

    init(music: NowPlaying, settings: Settings = .shared) {
        // @Published emits before the value is stored, so use the emitted values.
        settings.$showLyrics.sink { [weak self] on in
            self?.enabled = on
            self?.update()
        }.store(in: &cancellables)
        music.$track.sink { [weak self] track in
            self?.track = track
            self?.anchor = Date()
            self?.update()
        }.store(in: &cancellables)
    }

    private func update() {
        var current: Song?
        if enabled, let t = track, t.duration > 0, !t.title.isEmpty, Self.players.contains(t.bundleID) {
            current = Song(title: t.title, artist: t.artist, seconds: Int(t.duration.rounded()))
        }
        if current != song {
            song = current
            lines = []
            line = nil   // its index belongs to the previous song
            fetchWork?.cancel()
            fetchWork = nil
            if let current {
                if let known = cache[current] { lines = known } else { scheduleFetch(current, after: 0.8) }
            }
        }
        showLine()
    }

    // MARK: Following the song

    private func showLine() {
        lineWork?.cancel()
        lineWork = nil
        guard let track, track.playing, !lines.isEmpty else {
            if line != nil { line = nil }
            return
        }
        let now = track.position + Date().timeIntervalSince(anchor) + Self.lead
        var index = (lines.firstIndex { $0.time > now } ?? lines.count) - 1
        // Reported positions wobble a little; don't flick back to the line that just ended.
        if let shown = line?.index, shown == index + 1, shown < lines.count, lines[shown].time - now < 0.5 { index = shown }

        let new = Line(index: index, text: index >= 0 ? lines[index].text : "")
        if new != line { line = new }

        if index + 1 < lines.count {
            let work = DispatchWorkItem { [weak self] in self?.showLine() }
            lineWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.02, lines[index + 1].time - now), execute: work)
        }
    }

    // MARK: Fetching

    /// Waits a moment first, so skipping through songs doesn't look up each one.
    private func scheduleFetch(_ target: Song, after delay: TimeInterval) {
        let work = DispatchWorkItem { [weak self] in self?.fetch(target, title: target.title) }
        fetchWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func fetch(_ target: Song, title: String) {
        guard song == target, let url = LRC.searchURL(title: title, artist: target.artist) else { return }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("Isle", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            let found = ok ? data.flatMap { LRC.bestMatch(in: $0, seconds: Double(target.seconds)) } : nil
            DispatchQueue.main.async {
                guard let self else { return }
                guard let found else {   // offline or server trouble: try again later
                    if self.song == target { self.scheduleFetch(target, after: 30) }
                    return
                }
                let plain = LRC.plainTitle(target.title)
                if found.isEmpty, title != plain { return self.fetch(target, title: plain) }
                if self.cache.count >= Self.maxCached { self.cache.removeAll() }
                self.cache[target] = found
                if self.song == target {
                    self.lines = found
                    self.showLine()
                }
            }
        }.resume()
    }
}

/// The LRC lyrics format ("[01:23.45] words") and LRCLIB search results.
enum LRC {
    struct Line: Equatable {
        let time: Double
        let text: String
    }

    private struct Result: Decodable {
        let duration: Double?
        let syncedLyrics: String?
    }

    static func searchURL(title: String, artist: String) -> URL? {
        var c = URLComponents(string: "https://lrclib.net/api/search")
        c?.queryItems = [URLQueryItem(name: "track_name", value: title),
                         URLQueryItem(name: "artist_name", value: artist)]
        // URLComponents leaves "+" alone, but servers read it as a space.
        let query = c?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        c?.percentEncodedQuery = query
        return c?.url
    }

    /// The title without "(feat. …)", "[Live]" or "- Remastered 2011".
    static func plainTitle(_ title: String) -> String {
        let plain = title
            .replacingOccurrences(of: #"\s*[(\[][^)\]]*[)\]]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+-\s.*$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return plain.isEmpty ? title : plain
    }

    /// Lyrics of the recording closest in length. Other versions would drift out of sync,
    /// so anything more than 3 seconds off is ignored. nil if the data isn't valid.
    static func bestMatch(in data: Data, seconds: Double) -> [Line]? {
        guard let results = try? JSONDecoder().decode([Result].self, from: data) else { return nil }
        return results
            .compactMap { r -> (off: Double, lines: [Line])? in
                guard let d = r.duration, let synced = r.syncedLyrics, abs(d - seconds) <= 3 else { return nil }
                let lines = parse(synced)
                return lines.contains { !$0.text.isEmpty } ? (abs(d - seconds), lines) : nil
            }
            .min { $0.off < $1.off }?.lines ?? []
    }

    static func parse(_ text: String) -> [Line] {
        let tag = #/\s*\[(\d+):(\d+(?:\.\d+)?)\]/#
        var lines: [Line] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            var rest = raw[...]
            var times: [Double] = []   // a repeated line can carry several times
            while let m = rest.prefixMatch(of: tag) {
                times.append((Double(m.1) ?? 0) * 60 + (Double(m.2) ?? 0))
                rest = rest[m.range.upperBound...]
            }
            let words = rest.trimmingCharacters(in: .whitespaces)
            let text = words.allSatisfy { "♪♫ ".contains($0) } ? "" : words
            lines += times.map { Line(time: $0, text: text) }
        }
        return lines.sorted { $0.time < $1.time }
    }
}
