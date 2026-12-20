import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Combine
import SwiftUI

// MARK: - Persistent settings

final class Settings: ObservableObject {
    static let shared = Settings()

    // Clipboard
    @Published var clipboardLimit: Int {
        didSet { UserDefaults.standard.set(clipboardLimit, forKey: "clipboardLimit") }
    }
    @Published var clipboardPersist: Bool {
        didSet { UserDefaults.standard.set(clipboardPersist, forKey: "clipboardPersist") }
    }

    // Appearance
    @Published var showInFullscreen: Bool {
        didSet { UserDefaults.standard.set(showInFullscreen, forKey: "showInFullscreen") }
    }

    @Published var showHeatTint: Bool {
        didSet { UserDefaults.standard.set(showHeatTint, forKey: "showHeatTint") }
    }

    // Music
    @Published var showLyrics: Bool {
        didSet { UserDefaults.standard.set(showLyrics, forKey: "showLyrics") }
    }

    // Glows & reminders
    @Published var nightMode: Bool {
        didSet { UserDefaults.standard.set(nightMode, forKey: "nightMode") }
    }
    @Published var hourChime: Bool {
        didSet { UserDefaults.standard.set(hourChime, forKey: "hourChime") }
    }
    @Published var eyeRest: Bool {
        didSet { UserDefaults.standard.set(eyeRest, forKey: "eyeRest") }
    }
    @Published var scrollVolume: Bool {
        didSet { UserDefaults.standard.set(scrollVolume, forKey: "scrollVolume") }
    }
    @Published var copyBlink: Bool {
        didSet { UserDefaults.standard.set(copyBlink, forKey: "copyBlink") }
    }
    @Published var lowBatteryEmber: Bool {
        didSet { UserDefaults.standard.set(lowBatteryEmber, forKey: "lowBatteryEmber") }
    }
    @Published var chargeSweep: Bool {
        didSet { UserDefaults.standard.set(chargeSweep, forKey: "chargeSweep") }
    }

    // Pomodoro (lengths in minutes)
    @Published var pomodoroFocus: Int {
        didSet { UserDefaults.standard.set(pomodoroFocus, forKey: "pomodoroFocus") }
    }
    @Published var pomodoroShortBreak: Int {
        didSet { UserDefaults.standard.set(pomodoroShortBreak, forKey: "pomodoroShortBreak") }
    }
    @Published var pomodoroLongBreak: Int {
        didSet { UserDefaults.standard.set(pomodoroLongBreak, forKey: "pomodoroLongBreak") }
    }
    @Published var pomodoroRounds: Int {
        didSet { UserDefaults.standard.set(pomodoroRounds, forKey: "pomodoroRounds") }
    }
    @Published var pomodoroAutoFocus: Bool {
        didSet { UserDefaults.standard.set(pomodoroAutoFocus, forKey: "pomodoroAutoFocus") }
    }

    private init() {
        let d = UserDefaults.standard
        clipboardLimit = d.object(forKey: "clipboardLimit") as? Int ?? 30
        clipboardPersist = d.object(forKey: "clipboardPersist") as? Bool ?? true
        showInFullscreen = d.object(forKey: "showInFullscreen") as? Bool ?? false
        showHeatTint = d.object(forKey: "showHeatTint") as? Bool ?? false
        showLyrics = d.object(forKey: "showLyrics") as? Bool ?? false
        // Glows & reminders defaults
        nightMode = d.object(forKey: "nightMode") as? Bool ?? false
        hourChime = d.object(forKey: "hourChime") as? Bool ?? false
        eyeRest = d.object(forKey: "eyeRest") as? Bool ?? false
        scrollVolume = d.object(forKey: "scrollVolume") as? Bool ?? false
        copyBlink = d.object(forKey: "copyBlink") as? Bool ?? false
        lowBatteryEmber = d.object(forKey: "lowBatteryEmber") as? Bool ?? false
        chargeSweep = d.object(forKey: "chargeSweep") as? Bool ?? false
        pomodoroFocus = d.object(forKey: "pomodoroFocus") as? Int ?? 25
        pomodoroShortBreak = d.object(forKey: "pomodoroShortBreak") as? Int ?? 5
        pomodoroLongBreak = d.object(forKey: "pomodoroLongBreak") as? Int ?? 15
        pomodoroRounds = d.object(forKey: "pomodoroRounds") as? Int ?? 4
        pomodoroAutoFocus = d.object(forKey: "pomodoroAutoFocus") as? Bool ?? false
    }
}

// MARK: - Settings window

final class SettingsWindowController {
    private var window: NSWindow?

    func show() {
        if let window, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        let view = SettingsView()
        let host = NSHostingController(rootView: view)
        let w = NSWindow(contentViewController: host)
        w.title = "Isle Settings"
        w.styleMask = [.titled, .closable]
        w.setContentSize(NSSize(width: 500, height: 420))
        w.center()
        w.isReleasedWhenClosed = false
        w.makeKeyAndOrderFront(nil)
        NSApp.activate()
        window = w
    }
}

struct SettingsView: View {
    @ObservedObject private var settings = Settings.shared

    var body: some View {
        TabView {
            GeneralSettingsTab(settings: settings)
                .tabItem { Label("General", systemImage: "gear") }
            GlowsSettingsTab(settings: settings)
                .tabItem { Label("Glows & reminders", systemImage: "sparkles") }
            PomodoroSettingsTab(settings: settings)
                .tabItem { Label("Pomodoro", systemImage: "timer") }
            ClipboardSettingsTab(settings: settings)
                .tabItem { Label("Clipboard", systemImage: "doc.on.clipboard") }
            ShortcutsSettingsTab()
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
        }
        .padding(20)
        .frame(width: 500, height: 420)
    }
}

struct GeneralSettingsTab: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section {
                Toggle("Show island in fullscreen apps", isOn: $settings.showInFullscreen)
                Toggle("Tint the notch when your Mac runs hot", isOn: $settings.showHeatTint)
            } header: {
                Text("Appearance").font(.headline)
            }
            Section {
                Text("Some quotes are provided by [ZenQuotes API](https://zenquotes.io/).")
                    .foregroundStyle(.secondary)
                Text("Lyrics are provided by [LRCLIB](https://lrclib.net). While lyrics are on, song titles and artists are sent there to find them.")
                    .foregroundStyle(.secondary)
            } header: {
                Text("Credits").font(.headline)
            }
        }
        .formStyle(.grouped)
    }
}

struct GlowsSettingsTab: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section {
                Toggle("Sweep the notch when you plug in", isOn: $settings.chargeSweep)
                Toggle("Pulse a red dot when the battery is low", isOn: $settings.lowBatteryEmber)
                Toggle("Blink the notch when you copy text", isOn: $settings.copyBlink)
                Toggle("Scroll on the top bar or Home to change the volume", isOn: $settings.scrollVolume)
                Toggle("Remind me to rest my eyes every 20 minutes", isOn: $settings.eyeRest)
                Toggle("Show the time on the hour (silent)", isOn: $settings.hourChime)
                Toggle("Warm and dim the island from 9 PM to 7 AM", isOn: $settings.nightMode)
            } header: {
                Text("Glows & reminders").font(.headline)
            }
        }
        .formStyle(.grouped)
    }
}

struct PomodoroSettingsTab: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section {
                Stepper("Focus: \(settings.pomodoroFocus) min", value: $settings.pomodoroFocus, in: 5...120, step: 5)
                Stepper("Short break: \(settings.pomodoroShortBreak) min", value: $settings.pomodoroShortBreak, in: 1...30)
                Stepper("Long break: \(settings.pomodoroLongBreak) min", value: $settings.pomodoroLongBreak, in: 5...60, step: 5)
                Stepper("Long break after \(settings.pomodoroRounds) sessions", value: $settings.pomodoroRounds, in: 2...8)
                Toggle("Start focus automatically after a break", isOn: $settings.pomodoroAutoFocus)
            } header: {
                Text("Pomodoro").font(.headline)
            } footer: {
                Text("New lengths apply from the next session or break.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct ClipboardSettingsTab: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("History size")
                    Spacer()
                    Picker("", selection: $settings.clipboardLimit) {
                        ForEach([10, 20, 30, 50, 100], id: \.self) { n in
                            Text("\(n) items").tag(n)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 100)
                }
                Toggle("Persist clipboard history across restarts", isOn: $settings.clipboardPersist)
            } header: {
                Text("Clipboard History").font(.headline)
            }
        }
        .formStyle(.grouped)
    }
}

struct ShortcutsSettingsTab: View {
    var body: some View {
        Form {
            Section {
                ShortcutRow(label: "Toggle island", key: "⌃ Space")
            } header: {
                Text("Global Keyboard Shortcuts").font(.headline)
            }
            Section {
                Text("Shortcuts are built-in and always active.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct ShortcutRow: View {
    let label: String
    let key: String

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(key)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.secondary.opacity(0.15)))
        }
    }
}
