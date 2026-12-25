import AppKit
import MediaCatalogueKit
import Observation
import SwiftUI

// MARK: - Bindings and skip interval

/// The user's key bindings and skip interval, persisted in UserDefaults (in memory only for UI tests).
@MainActor
@Observable
final class KeyboardSettings {
    private(set) var bindings: KeyBindings
    var skipInterval: TimeInterval {
        didSet { persist() }
    }
    /// The action whose shortcut the Settings pane is recording; the router stands aside meanwhile.
    var recordingAction: ShortcutAction?

    @ObservationIgnored private let defaults: UserDefaults?
    private static let bindingsKey = "keyBindings"
    private static let skipKey = "skipInterval"

    init(persistent: Bool) {
        defaults = persistent ? .standard : nil
        if let data = defaults?.data(forKey: Self.bindingsKey),
           let stored = try? JSONDecoder().decode(KeyBindings.self, from: data) {
            bindings = stored
        } else {
            bindings = .defaults
        }
        let skip = defaults?.double(forKey: Self.skipKey) ?? 0
        skipInterval = KeyBindings.skipIntervalChoices.contains(skip) ? skip : KeyBindings.defaultSkipInterval
    }

    func chord(for action: ShortcutAction) -> KeyChord? { bindings.chord(for: action) }

    func set(_ chord: KeyChord, for action: ShortcutAction) throws {
        try bindings.set(chord, for: action)
        persist()
    }

    func clear(_ action: ShortcutAction) {
        bindings.clear(action)
        persist()
    }

    func restoreDefaults() {
        bindings.restoreDefaults()
        skipInterval = KeyBindings.defaultSkipInterval
        persist()
    }

    private func persist() {
        guard let defaults else { return }
        if let data = try? JSONEncoder().encode(bindings) {
            defaults.set(data, forKey: Self.bindingsKey)
        }
        defaults.set(skipInterval, forKey: Self.skipKey)
    }
}

// MARK: - AppKit and SwiftUI bridges

extension KeyChord {
    /// The chord an AppKit key-down represents, or nil for a lone modifier or an unmappable key.
    init?(event: NSEvent) {
        let key: Key
        switch event.keyCode {
        case 49: key = .space
        case 123: key = .leftArrow
        case 124: key = .rightArrow
        case 125: key = .downArrow
        case 126: key = .upArrow
        case 36, 76: key = .returnKey
        case 53: key = .escape
        case 51: key = .delete
        case 117: key = .forwardDelete
        case 48: key = .tab
        case 115: key = .home
        case 119: key = .end
        case 116: key = .pageUp
        case 121: key = .pageDown
        default:
            guard let characters = event.charactersIgnoringModifiers?.lowercased(), characters.count == 1,
                  let scalar = characters.unicodeScalars.first, !CharacterSet.controlCharacters.contains(scalar)
            else { return nil }
            key = .character(characters)
        }
        var modifiers: Modifiers = []
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        self.init(key, modifiers)
    }

    /// A SwiftUI shortcut for menus, only for chords with ⌘ or ⌃. Bare keys must not become menu key
    /// equivalents: AppKit would fire them before text fields and the grid see the key.
    var menuShortcut: KeyboardShortcut? {
        guard !requiresPlayerFocus else { return nil }
        let equivalent: KeyEquivalent
        switch key {
        case .character(let value):
            guard let character = value.first else { return nil }
            equivalent = KeyEquivalent(character)
        case .space: equivalent = .space
        case .leftArrow: equivalent = .leftArrow
        case .rightArrow: equivalent = .rightArrow
        case .upArrow: equivalent = .upArrow
        case .downArrow: equivalent = .downArrow
        case .returnKey: equivalent = .return
        case .escape: equivalent = .escape
        case .delete: equivalent = .delete
        case .forwardDelete: equivalent = .deleteForward
        case .tab: equivalent = .tab
        case .home: equivalent = .home
        case .end: equivalent = .end
        case .pageUp: equivalent = .pageUp
        case .pageDown: equivalent = .pageDown
        }
        var eventModifiers: EventModifiers = []
        if modifiers.contains(.command) { eventModifiers.insert(.command) }
        if modifiers.contains(.option) { eventModifiers.insert(.option) }
        if modifiers.contains(.control) { eventModifiers.insert(.control) }
        if modifiers.contains(.shift) { eventModifiers.insert(.shift) }
        return KeyboardShortcut(equivalent, modifiers: eventModifiers)
    }
}

extension View {
    @ViewBuilder
    func keyboardShortcut(for chord: KeyChord?) -> some View {
        if let shortcut = chord?.menuShortcut {
            keyboardShortcut(shortcut)
        } else {
            self
        }
    }
}

// MARK: - Router

/// One local key-down monitor that turns bound chords into actions.
///
/// Chords with ⌘ or ⌃ act wherever focus is. Chords without act only while the player has focus and
/// something is loaded, and never while text is being edited or a sheet is up; otherwise the key is
/// returned untouched, so Space and the arrows keep their normal meaning. Arrows with ⌘ also stay with the text
/// being edited.
/// It also tracks player focus: a click inside the player gives it focus, a click anywhere else takes it.
@MainActor
final class ShortcutRouter {
    private unowned let model: AppModel
    private var keyMonitor: Any?
    private var mouseMonitor: Any?

    init(model: AppModel) {
        self.model = model
    }

    func start() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let chord = KeyChord(event: event) else { return event }
            let editor = event.window?.firstResponder as? NSText
            let isTextEditing = editor != nil
            let isMainWindow = event.window != nil && event.window === NSApp.mainWindow && event.window?.attachedSheet == nil
            // In macOS full screen the window's title bar lives in a window of its own, so while a video is full
            // screen any of the app's windows counts except Settings, one showing a sheet, and an open menu.
            let isVideoWindow = event.window.map {
                $0.attachedSheet == nil && $0.sheetParent == nil && !($0 is MenuWindow)
                    && $0.identifier?.rawValue != "com_apple_SwiftUI_Settings_window"
            } ?? false
            let handled = MainActor.assumeIsolated {
                if let self, let editor, self.isCaretMove(chord) {
                    // Straight to the text: returned, the menu's key equivalent would take it first.
                    editor.keyDown(with: event)
                    return true
                }
                return self?.handle(chord, isTextEditing: isTextEditing, isMainWindow: isMainWindow,
                             isVideoWindow: isVideoWindow) ?? false
            }
            return handled ? nil : event
        }
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let window = event.window, window === NSApp.mainWindow else { return event }
            let point = window.globalPoint(fromWindow: event.locationInWindow)
            MainActor.assumeIsolated { self?.mouseDown(at: point) }
            return event
        }
    }

    private func isCaretMove(_ chord: KeyChord) -> Bool {
        model.keyboard.recordingAction == nil && chord.movesCaret && !chord.requiresPlayerFocus
            && model.keyboard.bindings.action(for: chord) != nil
    }

    private func handle(_ chord: KeyChord, isTextEditing: Bool, isMainWindow: Bool, isVideoWindow: Bool) -> Bool {
        if model.keyboard.recordingAction != nil { return false }
        if model.fullScreen.isFullScreen, isVideoWindow {
            if chord == KeyChord(.escape) {
                model.fullScreen.exit()
                return true
            }
            // A full-screen video has nothing else to give the keys to, so the player always has them: wherever
            // the user clicked (video or player bar), Space and the arrows control playback.
            guard !isTextEditing, let action = model.keyboard.bindings.action(for: chord) else { return false }
            model.playerHasFocus = true
            model.perform(action)
            return true
        }
        if chord == KeyChord(.tab) || chord == KeyChord(.tab, .shift) {
            // Tabbing moves keyboard focus elsewhere, so the player loses it.
            model.playerHasFocus = false
            return false
        }
        guard let action = model.keyboard.bindings.action(for: chord) else { return false }
        if chord.requiresPlayerFocus {
            guard isMainWindow, !isTextEditing, model.playerHasFocus, model.playback.hasItem else { return false }
        }
        model.perform(action)
        return true
    }

    private func mouseDown(at point: CGPoint) {
        model.fullScreen.playerBar.clicked()
        // While a video is full screen, a click anywhere keeps the player's focus.
        model.playerHasFocus = model.fullScreen.isFullScreen || model.playerFrames.values.contains { $0.contains(point) }
    }
}

/// Records where the player (video surface, player bar) is, for the router's focus tracking. By view, as full
/// screen has a bar and a video of its own, which go after the window's have come back.
struct PlayerFrameReporter: ViewModifier {
    @Environment(AppModel.self) private var model
    @State private var key = UUID()

    func body(content: Content) -> some View {
        content.background(GeometryReader { geometry in
            Color.clear
                .onAppear { model.playerFrames[key] = geometry.frame(in: .global) }
                .onChange(of: geometry.frame(in: .global)) { _, frame in model.playerFrames[key] = frame }
                .onDisappear { model.playerFrames[key] = nil }
        })
    }
}

extension View {
    func reportsPlayerFrame() -> some View {
        modifier(PlayerFrameReporter())
    }
}

