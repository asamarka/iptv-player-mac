import IPTVCore
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView(columnVisibility: $model.columnVisibility) {
            Sidebar()
                .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 320)
        } content: {
            ChannelList()
                .navigationSplitViewColumnWidth(min: 260, ideal: 340, max: 520)
        } detail: {
            if model.hasPlaylist {
                PlayerPane()
            } else {
                SetupView(isOnboarding: true)
                    .frame(maxWidth: 640)
                    .padding(32)
            }
        }
        .toolbar {
            ToolbarItemGroup {
                if model.isLoadingPlaylist || model.isLoadingGuide {
                    ProgressView().controlSize(.small)
                        .help(model.isLoadingPlaylist ? "Loading playlist" : "Loading guide")
                }
                Button { Task { await model.reload() } } label: { Label("Reload", systemImage: "arrow.clockwise") }
                    .help("Reload playlist and guide (⌘R)")
                    .disabled(!model.hasPlaylist)
                SettingsLink { Label("Settings", systemImage: "gearshape") }
                    .help("Playlist and guide settings (⌘,)")
            }
        }
    }
}

private struct Sidebar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List(selection: $model.sidebarSelection) {
            Section("Library") {
                Label("All Channels", systemImage: "tv")
                    .badge(model.playlist.channels.count)
                    .tag(SidebarItem.all)
                Label("Favorites", systemImage: "star")
                    .badge(model.favoriteCount)
                    .tag(SidebarItem.favorites)
            }
            let groups = model.playlist.groups
            if !groups.isEmpty {
                Section("Groups") {
                    ForEach(groups, id: \.self) { group in
                        Label(group, systemImage: "folder")
                            .lineLimit(1)
                            .tag(SidebarItem.group(group))
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }
}

private struct ChannelList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let channels = model.visibleChannels
        VStack(spacing: 0) {
            if let error = model.errorMessage {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(.red.opacity(0.08))
            }
            ScrollViewReader { proxy in
                List(channels, selection: $model.selectedChannelID) { channel in
                    ChannelRow(channel: channel)
                        .tag(channel.id)
                        .id(channel.id)
                        .contextMenu {
                            Button(model.isFavorite(channel) ? "Remove from Favorites" : "Add to Favorites") {
                                model.toggleFavorite(channel)
                            }
                            Button("Copy Stream URL") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(channel.url, forType: .string)
                            }
                        }
                }
                .onChange(of: model.selectedChannelID) { _, id in
                    if let id { withAnimation { proxy.scrollTo(id) } }
                }
            }
            .overlay {
                if channels.isEmpty && !model.isLoadingPlaylist {
                    emptyState
                }
            }
        }
        .searchable(text: $model.searchText, placement: .toolbar, prompt: "Search channels")
        .navigationTitle(title)
    }

    private var title: String {
        switch model.sidebarSelection ?? .all {
        case .all: "All Channels"
        case .favorites: "Favorites"
        case .group(let g): g
        }
    }

    @ViewBuilder private var emptyState: some View {
        if !model.hasPlaylist {
            ContentUnavailableView("No playlist yet", systemImage: "list.bullet.rectangle",
                                   description: Text("Add a playlist to see channels."))
        } else if !model.searchText.isEmpty {
            ContentUnavailableView.search(text: model.searchText)
        } else if model.sidebarSelection == .favorites {
            ContentUnavailableView("No favorites", systemImage: "star",
                                   description: Text("Right-click a channel, or press ⌘D while watching, to add it."))
        } else {
            ContentUnavailableView("No channels", systemImage: "tv.slash")
        }
    }
}

private struct ChannelRow: View {
    @Environment(AppModel.self) private var model
    let channel: Channel

    var body: some View {
        HStack(spacing: 10) {
            ChannelLogo(channel: channel, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(channel.name).lineLimit(1)
                if let now = model.guide.nowNext(for: channel, at: model.now).now {
                    Text(now.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                } else if !channel.group.isEmpty, model.sidebarSelection != .group(channel.group) {
                    Text(channel.group).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button {
                model.toggleFavorite(channel)
            } label: {
                Image(systemName: model.isFavorite(channel) ? "star.fill" : "star")
                    .foregroundStyle(model.isFavorite(channel) ? Color.yellow : Color.secondary.opacity(0.5))
            }
            .buttonStyle(.plain)
            .help(model.isFavorite(channel) ? "Remove from Favorites" : "Add to Favorites")
        }
        .padding(.vertical, 2)
    }
}

struct ChannelLogo: View {
    let channel: Channel
    var height: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4).fill(.quaternary)
            if let logo = channel.logo, let url = URL(string: logo) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFit().padding(2)
                } placeholder: {
                    initials
                }
            } else {
                initials
            }
        }
        .frame(width: height * 1.6, height: height)
    }

    private var initials: some View {
        Text(channel.name.prefix(2).uppercased())
            .font(.system(size: height * 0.4, weight: .semibold))
            .foregroundStyle(.secondary)
    }
}
