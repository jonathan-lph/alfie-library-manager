#if DEBUG
import SwiftUI

/// Debug-only window showing every design token and, from M2, every component in every state. It is the
/// visual acceptance for the design system (proposal 0003, M1 and M2). Open it with Debug ▸ Design Gallery.
struct DesignGallery: View {
    static let windowID = "design-gallery"

    private enum Page: Hashable { case tokens, components }
    @State private var page = Page.components

    var body: some View {
        ScrollView([.vertical, .horizontal]) {
            VStack(alignment: .leading, spacing: Spacing.xxxl) {
                PageHeader(title: "Design Gallery") {
                    PillButton(icon: .grid2x2, label: "Tokens", value: page == .tokens ? "shown" : nil) {
                        page = .tokens
                    }
                    PillButton(icon: .rows2, label: "Components", value: page == .components ? "shown" : nil) {
                        page = .components
                    }
                }
                setupChecks
                if page == .tokens {
                    colours
                    typography
                    states
                    spacingAndRadii
                    icons
                } else {
                    ComponentGallery()
                }
            }
            .padding(Spacing.xxl)
            .frame(width: 1400, alignment: .leading)
        }
        .foregroundStyle(Theme.text)
        .background(Theme.base)
        .frame(minWidth: 900, minHeight: 600)
    }

    // MARK: Sections

    private var setupChecks: some View {
        let fonts = FontRegistration.missingFaces()
        let icons = Icon.missingAssets()
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(fonts.isEmpty ? "Fonts: all \(FontFace.allCases.count) faces loaded"
                 : "Fonts missing: \(fonts.map(\.rawValue).joined(separator: ", "))")
            Text(icons.isEmpty ? "Icons: all \(Icon.allCases.count) assets present"
                 : "Icons missing: \(icons.map(\.rawValue).joined(separator: ", "))")
        }
        .textStyle(.body)
        .foregroundStyle(fonts.isEmpty && icons.isEmpty ? Theme.textMuted : Theme.text)
    }

    private var colours: some View {
        section("Colour roles") {
            HStack(alignment: .top, spacing: Spacing.lg) {
                ForEach(Theme.all, id: \.name) { role in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        RoundedRectangle(cornerRadius: Radius.thumbnail)
                            .fill(role.color)
                            .frame(width: 96, height: 64)
                            .overlay {
                                RoundedRectangle(cornerRadius: Radius.thumbnail)
                                    .strokeBorder(Theme.surfaceStrong, lineWidth: Metrics.divider)
                            }
                        Text(role.name).textStyle(.body)
                        Text(String(format: "#%06X", role.hex))
                            .textStyle(.caption)
                            .foregroundStyle(Theme.textMuted)
                    }
                }
            }
        }
    }

    private var typography: some View {
        section("Typography (PP Mori)") {
            VStack(alignment: .leading, spacing: Spacing.md) {
                ForEach(TextStyle.allCases, id: \.self) { style in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.lg) {
                        Text("\(style.name) · \(Int(style.size)) \(style.weight == .semibold ? "SemiBold" : "Regular")")
                            .textStyle(.caption)
                            .foregroundStyle(Theme.textMuted)
                            .frame(width: 160, alignment: .leading)
                        Text(sample(for: style)).textStyle(style)
                    }
                }
            }
        }
    }

    private var states: some View {
        section("States (pressed, focused and disabled are proposed)") {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                stateRow("Row") { state in
                    sampleRow.interactiveBackground(.row, state: state, in: RoundedRectangle(cornerRadius: Radius.row))
                }
                stateRow("Menu row (on surface)") { state in
                    sampleRow
                        .interactiveBackground(.menuRow, state: state, in: RoundedRectangle(cornerRadius: Radius.row))
                        .padding(Spacing.xs)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.row))
                }
                stateRow("Icon button") { state in
                    IconView(.arrowDownUp, size: .medium)
                        .frame(width: IconButtonSize.medium.rawValue, height: IconButtonSize.medium.rawValue)
                        .foregroundStyle(state.isSelected || state.isHovered ? Theme.text : Theme.textMuted)
                        .interactiveBackground(.row, state: state, in: RoundedRectangle(cornerRadius: Radius.button))
                }
                stateRow("Over a thumbnail") { state in
                    IconView(.play, size: .large)
                        .frame(width: IconButtonSize.large.rawValue, height: IconButtonSize.large.rawValue)
                        .foregroundStyle(Theme.text)
                        .interactiveBackground(.overlay, state: state, in: RoundedRectangle(cornerRadius: Radius.button))
                        .padding(Spacing.sm)
                        .background(Theme.placeholder, in: RoundedRectangle(cornerRadius: Radius.thumbnail))
                }
                HStack(spacing: Spacing.lg) {
                    Text("Try it")
                        .textStyle(.caption)
                        .foregroundStyle(Theme.textMuted)
                        .frame(width: 160, alignment: .leading)
                    LiveStateSample()
                }
            }
        }
    }

    private var spacingAndRadii: some View {
        section("Spacing, radii, icon and button sizes") {
            HStack(alignment: .top, spacing: Spacing.xxxl) {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    ForEach(Spacing.all, id: \.name) { step in
                        HStack(spacing: Spacing.sm) {
                            Text("\(step.name) \(Int(step.value))")
                                .textStyle(.caption)
                                .foregroundStyle(Theme.textMuted)
                                .frame(width: 56, alignment: .leading)
                            Rectangle().fill(Theme.textMuted).frame(width: step.value, height: Spacing.sm)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    ForEach(Radius.all, id: \.name) { radius in
                        HStack(spacing: Spacing.sm) {
                            RoundedRectangle(cornerRadius: radius.value)
                                .fill(Theme.surfaceStrong)
                                .frame(width: 48, height: 32)
                            Text("\(radius.name) \(Int(radius.value))").textStyle(.caption)
                        }
                    }
                    HStack(spacing: Spacing.sm) {
                        Capsule().fill(Theme.surfaceStrong).frame(width: 48, height: 32)
                        Text("pill (capsule)").textStyle(.caption)
                    }
                }
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    HStack(alignment: .bottom, spacing: Spacing.lg) {
                        ForEach(IconSize.allCases, id: \.self) { size in
                            VStack(spacing: Spacing.xs) {
                                IconView(.library, size: size)
                                Text("\(Int(size.rawValue))").textStyle(.caption).foregroundStyle(Theme.textMuted)
                            }
                        }
                    }
                    HStack(alignment: .bottom, spacing: Spacing.lg) {
                        ForEach(IconButtonSize.allCases, id: \.self) { size in
                            VStack(spacing: Spacing.xs) {
                                IconView(.library, size: size.glyph)
                                    .frame(width: size.rawValue, height: size.rawValue)
                                    .background(Theme.surfaceStrong, in: RoundedRectangle(cornerRadius: Radius.button))
                                Text("\(Int(size.rawValue))").textStyle(.caption).foregroundStyle(Theme.textMuted)
                            }
                        }
                    }
                }
            }
        }
    }

    private var icons: some View {
        section("Icons (Lucide)") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: Spacing.sm)],
                      alignment: .leading, spacing: Spacing.lg) {
                ForEach(Icon.allCases, id: \.self) { icon in
                    VStack(spacing: Spacing.xs) {
                        IconView(icon, size: .large)
                        Text(icon.rawValue)
                            .textStyle(.caption)
                            .foregroundStyle(Theme.textMuted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    // MARK: Parts

    private var sampleRow: some View {
        HStack(spacing: Spacing.sm) {
            IconView(.film, size: .small).foregroundStyle(Theme.textMuted)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("season-1-episode-5.mp4").textStyle(.body)
                Text("Actor X, Actor Y, Actor Z, +3").textStyle(.caption).foregroundStyle(Theme.textMuted)
            }
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.xs)
        .frame(width: 200, alignment: .leading)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            Text(title).textStyle(.heading)
            content()
        }
    }

    private func stateRow<Content: View>(_ title: String, @ViewBuilder content: @escaping (InteractionState) -> Content) -> some View {
        let samples: [(String, InteractionState)] = [
            ("idle", .idle),
            ("hover", InteractionState(isHovered: true)),
            ("pressed", InteractionState(isHovered: true, isPressed: true)),
            ("selected", InteractionState(isSelected: true)),
            ("focused", InteractionState(isFocused: true)),
            ("disabled", InteractionState(isEnabled: false)),
        ]
        return HStack(alignment: .center, spacing: Spacing.lg) {
            Text(title)
                .textStyle(.caption)
                .foregroundStyle(Theme.textMuted)
                .frame(width: 160, alignment: .leading)
            ForEach(samples, id: \.0) { name, state in
                VStack(spacing: Spacing.xs) {
                    content(state)
                    Text(name).textStyle(.caption).foregroundStyle(Theme.textMuted)
                }
            }
        }
    }

    private func sample(for style: TextStyle) -> String {
        switch style {
        case .display: return "Library"
        case .title: return "season-1-episode-5.mp4"
        case .heading: return "Production House A"
        case .subheading: return "Playing next"
        case .body: return "season-1-ep-5.mp4 · Grouped by: Publisher"
        case .caption: return "Actor X, Actor Y, Actor Z, +3 · 1:03:20"
        }
    }
}

/// A row that tracks real hover, press, click-to-select and keyboard focus.
private struct LiveStateSample: View {
    @State private var state = InteractionState()
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: Spacing.sm) {
            IconView(.audioLines, size: .small).foregroundStyle(Theme.textMuted)
            Text(state.isSelected ? "Selected (click to deselect)" : "Hover, press, click or Tab here")
                .textStyle(.body)
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.sm)
        .frame(width: 280, alignment: .leading)
        .contentShape(Rectangle())
        .interactiveBackground(.row, state: state, in: RoundedRectangle(cornerRadius: Radius.row))
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onChange(of: focused) { _, value in state.isFocused = value }
        .onHover { state.isHovered = $0 }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in state.isPressed = true }
                .onEnded { _ in
                    state.isPressed = false
                    state.isSelected.toggle()
                }
        )
    }
}

/// Debug ▸ Design Gallery.
struct DebugCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandMenu("Debug") {
            Button("Design Gallery") { openWindow(id: DesignGallery.windowID) }
        }
    }
}
#endif
