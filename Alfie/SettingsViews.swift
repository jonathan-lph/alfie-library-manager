import AppKit
import MediaCatalogueKit
import SwiftUI

/// The Settings window (A21): General and Keyboard panes, drawn with the app's tokens and components (no
/// design exists, D4). Appearance stays hidden while the app is dark only (D1).
struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label { Text("General") } icon: { IconView(.settings, size: .medium) } }
            KeyboardSettingsView()
                .tabItem { Label { Text("Keyboard") } icon: { IconView(.keyboard, size: .medium) } }
                .accessibilityIdentifier("settings-keyboard")
        }
        .frame(width: Metrics.settingsWidth)
        .frame(minHeight: Metrics.settingsMinHeight)
        .background(Theme.base)
    }
}

// MARK: - General

struct GeneralSettingsView: View {
    @AppStorage(LibraryTagLimit.storageKey, store: AppearanceMode.store) private var tagLimit = LibraryTagLimit.defaultValue

    var body: some View {
        SettingsPane {
            SettingsSection("Library") {
                SettingsRow("Tags shown per item",
                            detail: "In the subtitle under each title. The rest fold into “+N”.") {
                    ChoiceMenu(value: LibraryTagLimit.label(tagLimit), label: "Tags shown per item",
                               identifier: "tag-limit-picker") {
                        LibraryTagLimit.choices.map { limit in
                            .option(LibraryTagLimit.label(limit), checked: tagLimit == limit) { tagLimit = limit }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Keyboard

struct KeyboardSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var conflict: String?

    var body: some View {
        let keyboard = model.keyboard
        SettingsPane {
            SettingsSection("Shortcuts") {
                ForEach(ShortcutAction.allCases) { action in
                    SettingsRow(action.title(skipInterval: keyboard.skipInterval)) {
                        ShortcutRecorder(action: action, conflict: $conflict)
                    }
                }
            } footer: {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    if let conflict {
                        Text(conflict)
                            .font(FontFace.semibold.font(size: TextStyle.caption.size))
                            .foregroundStyle(Theme.text)
                            .accessibilityIdentifier("shortcut-conflict")
                    }
                    Text("Click a shortcut, then press the new keys. Esc cancels; Delete clears it. "
                         + "Shortcuts without ⌘ or ⌃ work while the player has focus.")
                        .textStyle(.caption)
                        .foregroundStyle(Theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            SettingsSection("Playback") {
                SettingsRow("Skip interval", detail: "How far Rewind and Fast Forward jump.") {
                    ChoiceMenu(value: Self.seconds(keyboard.skipInterval), label: "Skip interval",
                               identifier: "skip-interval") {
                        KeyBindings.skipIntervalChoices.map { seconds in
                            .option(Self.seconds(seconds), checked: keyboard.skipInterval == seconds) {
                                keyboard.skipInterval = seconds
                            }
                        }
                    }
                }
            }

            HStack {
                Spacer()
                OutlineButton(icon: .rotateCcw, label: "Restore Defaults") {
                    keyboard.restoreDefaults()
                    conflict = nil
                }
                .accessibilityIdentifier("restore-defaults")
            }
        }
        .onDisappear { keyboard.recordingAction = nil }
    }

    private static func seconds(_ interval: TimeInterval) -> String { "\(Int(interval)) seconds" }
}

/// Shows an action's shortcut as a key cap; click to record a new one.
private struct ShortcutRecorder: View {
    @Environment(AppModel.self) private var model
    let action: ShortcutAction
    @Binding var conflict: String?
    @State private var monitor: Any?

    var body: some View {
        let keyboard = model.keyboard
        let isRecording = keyboard.recordingAction == action
        let chord = keyboard.chord(for: action)?.displayString
        Button {
            isRecording ? stop() : start()
        } label: {
            Text(isRecording ? "Type shortcut…" : chord ?? "None")
                .font(FontFace.regular.monospacedDigitFont(size: TextStyle.body.size))
                .lineLimit(1)
                .padding(.horizontal, Spacing.md)
                .frame(minWidth: Metrics.shortcutWidth, minHeight: Metrics.pillHeight)
                .contentShape(RoundedRectangle(cornerRadius: Radius.button))
        }
        .buttonStyle(InteractiveButtonStyle(isSelected: isRecording) { label, state in
            label
                .foregroundStyle(chord == nil && !isRecording ? Theme.textMuted : Theme.text)
                .interactiveBackground(
                    StateColors(idle: Theme.surface, hover: Theme.surfaceStrong, selected: Theme.surface),
                    state: state, in: RoundedRectangle(cornerRadius: Radius.button)
                )
                .overlay {
                    // Recording: outlined, so it reads as waiting for keys.
                    if isRecording {
                        RoundedRectangle(cornerRadius: Radius.button)
                            .strokeBorder(Theme.text, lineWidth: Metrics.outline)
                    }
                }
        })
        .accessibilityLabel(action.title(skipInterval: keyboard.skipInterval))
        .accessibilityValue(chord ?? "None")
        .accessibilityIdentifier("shortcut-\(action.rawValue)")
        .onChange(of: keyboard.recordingAction) { _, recording in
            if recording != action { removeMonitor() }
        }
        .onDisappear { removeMonitor() }
    }

    private func start() {
        conflict = nil
        model.keyboard.recordingAction = action
        removeMonitor()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let chord = KeyChord(event: event)
            MainActor.assumeIsolated { record(chord) }
            return nil
        }
    }

    private func record(_ chord: KeyChord?) {
        guard let chord else { return }
        switch chord {
        case KeyChord(.escape):
            break
        case KeyChord(.delete), KeyChord(.forwardDelete):
            model.keyboard.clear(action)
        default:
            do {
                try model.keyboard.set(chord, for: action)
            } catch {
                conflict = error.localizedDescription
            }
        }
        stop()
    }

    private func stop() {
        model.keyboard.recordingAction = nil
        removeMonitor()
    }

    private func removeMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

// MARK: - Parts

/// A pane: its sections stacked, with the pages' insets, scrolling when the window is short.
private struct SettingsPane<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                content
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.vertical, Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.automatic)
        .background(Theme.base)
    }
}

/// A titled group of rows, divided by lines as the regions of the main window are, with an optional note
/// under it.
private struct SettingsSection<Content: View, Footer: View>: View {
    let title: String
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    init(_ title: String, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.title = title
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(title)
                .textStyle(.subheading)
                .foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
            // Each row draws the divider along its top; the section's own line closes the last one.
            VStack(spacing: 0) {
                content
                Rectangle().fill(Theme.surface).frame(height: Metrics.divider)
            }
            footer
        }
    }
}

extension SettingsSection where Footer == EmptyView {
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.init(title, content: content, footer: { EmptyView() })
    }
}

/// One setting: its name (and a muted line about it) on the left, its control on the right.
private struct SettingsRow<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var control: Control

    init(_ title: String, detail: String? = nil, @ViewBuilder control: () -> Control) {
        self.title = title
        self.detail = detail
        self.control = control()
    }

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title)
                    .textStyle(.body)
                    .foregroundStyle(Theme.text)
                if let detail {
                    Text(detail)
                        .textStyle(.caption)
                        .foregroundStyle(Theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control
        }
        .padding(.vertical, Spacing.sm)
        .frame(minHeight: Metrics.settingsRowHeight)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.surface).frame(height: Metrics.divider)
        }
    }
}

/// A value that opens a menu of choices: an outlined, rounded box with the value and a chevron.
private struct ChoiceMenu: View {
    let value: String
    let label: String
    let identifier: String
    let items: () -> [MenuItem]

    var body: some View {
        WithMenuAnchor { anchor in
            Button { anchor.present(items()) } label: {
                HStack(spacing: Spacing.sm) {
                    Text(value).textStyle(.body)
                    IconView(.chevronDown, size: .small)
                }
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, Spacing.md)
                .frame(height: Metrics.pillHeight)
                .contentShape(RoundedRectangle(cornerRadius: Radius.button))
            }
            .buttonStyle(InteractiveButtonStyle { label, state in
                label
                    .foregroundStyle(Theme.text)
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.button)
                            .strokeBorder(Theme.surfaceStrong, lineWidth: Metrics.outline)
                    }
                    .interactiveBackground(StateColors(idle: nil, hover: Theme.surface, selected: Theme.surface),
                                           state: state, in: RoundedRectangle(cornerRadius: Radius.button))
            })
            .accessibilityLabel(label)
            .accessibilityValue(value)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(identifier)
        }
    }
}
