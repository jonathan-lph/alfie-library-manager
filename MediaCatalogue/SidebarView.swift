import MediaCatalogueKit
import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    let tags: [Tag]
    let playlists: [Playlist]
    let totalCount: Int

    var body: some View {
        List(selection: Binding(
            get: { model.sidebarSelection },
            set: { model.selectSidebar($0) }
        )) {
            Section("Library") {
                Label("All Media", systemImage: "square.stack")
                    .badge(totalCount)
                    .tag(SidebarItem.all)
                    .accessibilityIdentifier("sidebar-all")
                Label("Audio", systemImage: "music.note")
                    .tag(SidebarItem.audio)
                    .accessibilityIdentifier("sidebar-audio")
                Label("Video", systemImage: "film")
                    .tag(SidebarItem.video)
                    .accessibilityIdentifier("sidebar-video")
            }

            Section {
                ForEach(tags) { tag in
                    Label {
                        Text(tag.name)
                    } icon: {
                        Image(systemName: "tag.fill")
                            .foregroundStyle(tag.color.color)
                    }
                    .badge(tag.items.count)
                    .tag(SidebarItem.tag(tag.id))
                    .accessibilityIdentifier("sidebar-tag-\(tag.name)")
                    .contextMenu { tagMenu(tag) }
                }
            } header: {
                SectionHeader(title: "Tags", help: "New Tag", identifier: "new-tag") {
                    model.prompt(.newTag(assignTo: []))
                }
            }

            Section {
                ForEach(playlists) { playlist in
                    Label(playlist.name, systemImage: "music.note.list")
                        .badge(playlist.entries.count)
                        .tag(SidebarItem.playlist(playlist.id))
                        .accessibilityIdentifier("sidebar-playlist-\(playlist.name)")
                        .contextMenu { playlistMenu(playlist) }
                }
            } header: {
                SectionHeader(title: "Playlists", help: "New Playlist", identifier: "new-playlist") {
                    model.prompt(.newPlaylist(adding: []))
                }
            }
        }
        .listStyle(.sidebar)
        .accessibilityIdentifier("sidebar")
    }

    @ViewBuilder
    private func tagMenu(_ tag: Tag) -> some View {
        Button("Play") { model.playback.play(tag.items.sorted { $0.title < $1.title }) }
            .disabled(tag.items.isEmpty)
        Divider()
        Button("Rename…") { model.prompt(.renameTag(tag.id), initialText: tag.name) }
        Picker("Colour", selection: Binding(
            get: { tag.color },
            set: { model.store.setColor($0, for: tag) }
        )) {
            ForEach(TagColor.allCases, id: \.self) { color in
                Label(color.rawValue.capitalized, systemImage: "circle.fill")
                    .tint(color.color)
                    .tag(color)
            }
        }
        Divider()
        Button("Delete Tag", role: .destructive) { model.delete(tag) }
    }

    @ViewBuilder
    private func playlistMenu(_ playlist: Playlist) -> some View {
        Button("Play") { model.playback.play(playlist.orderedItems) }
            .disabled(playlist.entries.isEmpty)
        Divider()
        Button("Rename…") { model.prompt(.renamePlaylist(playlist.id), initialText: playlist.name) }
        Button("Delete Playlist", role: .destructive) { model.delete(playlist) }
    }
}

private struct SectionHeader: View {
    let title: String
    let help: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Button(action: action) {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderless)
            .help(help)
            .accessibilityLabel(help)
            .accessibilityIdentifier(identifier)
        }
    }
}
