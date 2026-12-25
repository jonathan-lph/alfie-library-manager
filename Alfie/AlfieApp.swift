import MediaCatalogueKit
import SwiftData
import SwiftUI

@main
struct AlfieApp: App {
    @State private var model = AppModel()
    @State private var keyboardNavigation = KeyboardNavigation()

    init() {
        #if DEBUG
        let missingIcons = Icon.missingAssets()
        assert(FontFace.isLoaded, "The bundled font did not load: InterVariable.ttf")
        assert(missingIcons.isEmpty, "Icons without an asset: \(missingIcons.map(\.rawValue))")
        #endif

        // Every UI-test launch starts from the system appearance and the default tag limit, with a window: macOS
        // would otherwise restore none if the last run was stopped after its window was closed.
        if AppearanceMode.store !== UserDefaults.standard {
            UserDefaults.standard.register(defaults: ["ApplePersistenceIgnoreState": true])
            AppearanceMode.store.removeObject(forKey: AppearanceMode.storageKey)
            AppearanceMode.store.removeObject(forKey: LibraryTagLimit.storageKey)
        }
    }

    var body: some Scene {
        // File ▸ New Window is replaced in AppCommands, so this group keeps one main window.
        WindowGroup("Alfie", id: "main") {
            ContentView()
                .environment(model)
                .modelContainer(model.container)
                .frame(minWidth: 820, minHeight: 480)
                .environment(\.showsFocusOutlines, keyboardNavigation.isOn)
                // White, never the system blue. AccentColor is grey: system dialogs draw white text on it.
                .tint(Theme.text)
                .onAppear { AppearanceMode.dark.apply() }
                .task { await model.seedForUITestingIfNeeded() }
                .task { await model.backfillDateCreated() }
        }
        .defaultSize(width: 1100, height: 700)
        // The top bar stands in for the title bar (WindowChrome).
        .windowStyle(.hiddenTitleBar)
        .commands {
            AppCommands(model: model)
            #if DEBUG
            DebugCommands()
            #endif
        }

        #if DEBUG
        Window("Design Gallery", id: DesignGallery.windowID) {
            DesignGallery()
                .environment(\.showsFocusOutlines, true)
                .onAppear { AppearanceMode.dark.apply() }
        }
        .defaultSize(width: 1440, height: 900)
        #endif

        Settings {
            SettingsView()
                .environment(model)
                .environment(\.showsFocusOutlines, keyboardNavigation.isOn)
                .focusEffectDisabled()
                .tint(Theme.text)
        }
    }
}

/// The user's appearance override. Hidden while the app is dark only: `dark` is applied at launch.
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark

    static let storageKey = "appearance"
    /// UI-test runs keep their own appearance so they never change the user's choice.
    nonisolated(unsafe) static let store: UserDefaults = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        ? UserDefaults(suiteName: "ui-testing") ?? .standard
        : .standard

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    @MainActor
    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

/// How many tag chips the Library shows per item before "+N". 0 means all of them.
enum LibraryTagLimit {
    /// Named before Home became the Library; kept so the stored limit carries over.
    static let storageKey = "homeTagLimit"
    static let defaultValue = 3
    static let choices = [1, 2, 3, 5, 0]

    static func label(_ limit: Int) -> String { limit == 0 ? "All" : "\(limit)" }
}

struct AppCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Alfie") { AboutPanel.show() }
        }

        CommandGroup(replacing: .newItem) {
            item(.importMedia)
            Divider()
            Button("New Category…") { model.names.prompt(.newCategory) }
        }

        CommandGroup(replacing: .textEditing) {
            item(.find)
        }

        CommandGroup(after: .toolbar) {
            Button("Back") { model.goBack() }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(!model.history.canGoBack)
            Divider()
            item(.toggleTagPanel, title: model.showsDetails && !model.fullScreen.isFullScreen ? "Hide Details" : "Show Details",
                 disabled: !model.pageHasDetails)
            item(.showQueue, title: model.showsQueue ? "Hide Queue" : "Show Queue")
            Divider()
        }

        CommandMenu("Playback") {
            let playback = model.playback
            item(.playPause, title: playback.isPlaying ? "Pause" : "Play",
                 disabled: !playback.hasItem && model.queue.isEmpty)
            item(.nextItem, disabled: !playback.hasItem)
            item(.previousItem, disabled: !playback.hasItem)
            item(.rewind, disabled: !playback.hasItem)
            item(.fastForward, disabled: !playback.hasItem)
            Button("Stop") { playback.stop() }
                .disabled(!playback.hasItem)
            Divider()
            item(.volumeUp)
            item(.volumeDown)
            item(.mute, title: playback.isMuted ? "Unmute" : "Mute")
            Divider()
            item(.showSubtitles, title: playback.showsCaptions ? "Hide Subtitles" : "Show Subtitles",
                 disabled: !model.hasCaptions)
            item(.largerSubtitles, disabled: !model.canResizeCaptions)
            item(.smallerSubtitles, disabled: !model.canResizeCaptions)
            Button(model.hasCaptions ? "Replace Subtitles…" : "Add Subtitles…") {
                model.chooseCaptions(for: playback.currentItem)
            }
            .disabled(playback.currentItem?.kind != .video)
            Button("Remove Subtitles") { model.removeCaptions(from: playback.currentItem) }
                .disabled(!model.hasCaptions)
            Divider()
            item(.addSelectionToQueue, disabled: model.selection.isEmpty)
            Divider()
            Toggle("Shuffle", isOn: Binding(
                get: { playback.isShuffled },
                set: { _ in playback.toggleShuffle() }
            ))
            Picker("Repeat", selection: Binding(
                get: { playback.repeatMode },
                set: { mode in
                    while playback.repeatMode != mode { playback.cycleRepeatMode() }
                }
            )) {
                Text("Off").tag(RepeatMode.off)
                Text("All").tag(RepeatMode.all)
                Text("One").tag(RepeatMode.one)
            }
        }
    }

    /// A menu item for a configurable action, showing its current binding. Chords with ⌘ or ⌃ become the
    /// item's key equivalent; bare keys (Space, arrows) are named in the title instead, because as key
    /// equivalents they would fire before text fields and the grid see them.
    private func item(_ action: ShortcutAction, title: String? = nil, disabled: Bool = false) -> some View {
        let chord = model.keyboard.chord(for: action)
        let base = title ?? action.title(skipInterval: model.keyboard.skipInterval)
        let text = chord.map { $0.requiresPlayerFocus ? "\(base)  (\($0.displayString))" : base } ?? base
        return Button(text) { model.perform(action) }
            .keyboardShortcut(for: chord)
            .disabled(disabled)
    }
}
