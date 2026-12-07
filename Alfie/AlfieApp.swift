import MediaCatalogueKit
import SwiftData
import SwiftUI

@main
struct AlfieApp: App {
    @State private var model = AppModel()

    init() {
        FontRegistration.registerBundledFonts()
        #if DEBUG
        let missingFonts = FontRegistration.missingFaces()
        let missingIcons = Icon.missingAssets()
        assert(missingFonts.isEmpty, "Bundled fonts did not load: \(missingFonts.map(\.rawValue))")
        assert(missingIcons.isEmpty, "Icons without an asset: \(missingIcons.map(\.rawValue))")
        #endif

        // Every UI-test launch starts from the system appearance and the default tag limit.
        if AppearanceMode.store !== UserDefaults.standard {
            AppearanceMode.store.removeObject(forKey: AppearanceMode.storageKey)
            AppearanceMode.store.removeObject(forKey: HomeTagLimit.storageKey)
        }
    }

    var body: some Scene {
        // File ▸ New Window is replaced in AppCommands, so this group keeps one main window.
        WindowGroup("Alfie", id: "main") {
            ContentView()
                .environment(model)
                .modelContainer(model.container)
                .frame(minWidth: 820, minHeight: 480)
                .onAppear { AppearanceMode.dark.apply() }
                .task { await model.seedForUITestingIfNeeded() }
                .task { await model.backfillDateCreated() }
        }
        .defaultSize(width: 1100, height: 700)
        .commands {
            SidebarCommands()
            AppCommands(model: model)
            #if DEBUG
            DebugCommands()
            #endif
        }

        #if DEBUG
        Window("Design Gallery", id: DesignGallery.windowID) {
            DesignGallery()
                .onAppear { AppearanceMode.dark.apply() }
        }
        .defaultSize(width: 1440, height: 900)
        #endif

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

/// The user's appearance override. `system` follows macOS light/dark. The app is dark only for now (D1 in
/// proposal 0003): the setting is hidden and `dark` is applied at launch; a light theme brings it back.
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

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gearshape") }
            KeyboardSettingsView()
                .tabItem { Label("Keyboard", systemImage: "keyboard") }
                .accessibilityIdentifier("settings-keyboard")
        }
        .frame(width: 520)
        .frame(minHeight: 420)
    }
}

/// How many tag chips Home shows per item before "+N". 0 means all of them.
enum HomeTagLimit {
    static let storageKey = "homeTagLimit"
    static let defaultValue = 3
    static let choices = [1, 2, 3, 5, 0]

    static func label(_ limit: Int) -> String { limit == 0 ? "All" : "\(limit)" }
}

struct GeneralSettingsView: View {
    @AppStorage(HomeTagLimit.storageKey, store: AppearanceMode.store) private var tagLimit = HomeTagLimit.defaultValue

    var body: some View {
        Form {
            Picker("Tags shown per item on Home", selection: $tagLimit) {
                ForEach(HomeTagLimit.choices, id: \.self) { limit in
                    Text(HomeTagLimit.label(limit)).tag(limit)
                }
            }
            .accessibilityIdentifier("tag-limit-picker")
        }
        .formStyle(.grouped)
    }
}

struct AppCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            item(.importMedia)
            Divider()
            Button("New Tag…") { model.names.prompt(.newTag(categoryID: nil, assignTo: [])) }
            Button("New Category…") { model.names.prompt(.newCategory) }
            Button("New Playlist…") { model.names.prompt(.newPlaylist(adding: [])) }
        }

        CommandGroup(replacing: .textEditing) {
            item(.find)
        }

        CommandGroup(after: .toolbar) {
            item(.toggleTagPanel, title: model.showTagPanel ? "Hide Tag Panel" : "Show Tag Panel")
            item(.showQueue)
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
