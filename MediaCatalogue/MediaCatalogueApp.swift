import MediaCatalogueKit
import SwiftData
import SwiftUI

@main
struct MediaCatalogueApp: App {
    @State private var model = AppModel()
    @AppStorage(AppearanceMode.storageKey) private var appearance = AppearanceMode.system

    var body: some Scene {
        // File ▸ New Window is replaced in AppCommands, so this group keeps one main window.
        WindowGroup("Media Catalogue", id: "main") {
            ContentView()
                .environment(model)
                .modelContainer(model.container)
                .frame(minWidth: 820, minHeight: 480)
                .onAppear { appearance.apply() }
                .onChange(of: appearance) { _, mode in mode.apply() }
                .task { await model.seedForUITestingIfNeeded() }
        }
        .defaultSize(width: 1100, height: 700)
        .commands {
            SidebarCommands()
            AppCommands(model: model, appearance: $appearance)
        }

        Settings {
            SettingsView()
        }
    }
}

/// The user's appearance override. `system` follows macOS light/dark.
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark

    static let storageKey = "appearance"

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
    @AppStorage(AppearanceMode.storageKey) private var appearance = AppearanceMode.system

    var body: some View {
        Form {
            Picker("Appearance", selection: $appearance) {
                ForEach(AppearanceMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.inline)
            .accessibilityIdentifier("appearance-picker")
        }
        .formStyle(.grouped)
        .frame(width: 360)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct AppCommands: Commands {
    let model: AppModel
    @Binding var appearance: AppearanceMode

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Import Media…") { model.isImporting = true }
                .keyboardShortcut("o")
            Divider()
            Button("New Tag…") { model.prompt(.newTag(categoryID: nil, assignTo: [])) }
                .keyboardShortcut("t")
            Button("New Category…") { model.prompt(.newCategory) }
        }

        CommandGroup(after: .toolbar) {
            Picker("Appearance", selection: $appearance) {
                ForEach(AppearanceMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            Button(model.showTagPanel ? "Hide Tag Panel" : "Show Tag Panel") {
                model.showTagPanel.toggle()
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            Divider()
        }

        CommandMenu("Playback") {
            Button(model.playback.isPlaying ? "Pause" : "Play") { model.playback.togglePlayPause() }
                .keyboardShortcut("p")
                .disabled(!model.playback.hasItem && model.queue.isEmpty)
            Button("Next") { model.playback.next() }
                .keyboardShortcut(.rightArrow)
                .disabled(!model.playback.hasItem)
            Button("Previous") { model.playback.previous() }
                .keyboardShortcut(.leftArrow)
                .disabled(!model.playback.hasItem)
            Button("Stop") { model.playback.stop() }
                .keyboardShortcut(".")
                .disabled(!model.playback.hasItem)
            Divider()
            Toggle("Shuffle", isOn: Binding(
                get: { model.playback.isShuffled },
                set: { _ in model.playback.toggleShuffle() }
            ))
            Picker("Repeat", selection: Binding(
                get: { model.playback.repeatMode },
                set: { mode in
                    while model.playback.repeatMode != mode { model.playback.cycleRepeatMode() }
                }
            )) {
                Text("Off").tag(RepeatMode.off)
                Text("All").tag(RepeatMode.all)
                Text("One").tag(RepeatMode.one)
            }
        }
    }
}
