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
            if model.hasPlaylist {
                OnNowSearchField(text: $model.onNowSearchText)
                    .padding(8)
            }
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
        if model.isSearchingOnNow { return "On Now" }
        switch model.sidebarSelection ?? .all {
        case .all: return "All Channels"
        case .favorites: return "Favorites"
        case .group(let g): return g
        }
    }

    @ViewBuilder private var emptyState: some View {
        if !model.hasPlaylist {
            ContentUnavailableView("No playlist yet", systemImage: "list.bullet.rectangle",
                                   description: Text("Add a playlist to see channels."))
        } else if model.isSearchingOnNow, model.onNow.isEmpty {
            if model.isLoadingGuide {
                ContentUnavailableView("Loading the TV guide…", systemImage: "clock",
                                       description: Text("Results will appear when it's ready."))
            } else {
                ContentUnavailableView {
                    Label("No TV guide", systemImage: "calendar.badge.exclamationmark")
                } description: {
                    Text("Searching what's on now needs a guide (XMLTV) that covers your channels, and none is loaded. You can add a guide link in Settings.")
                } actions: {
                    SettingsLink { Text("Open Settings") }
                }
            }
        } else if model.isSearchingOnNow {
            ContentUnavailableView("Nothing on now matches", systemImage: "magnifyingglass",
                                   description: Text("Only channels covered by your TV guide are searched."))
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

private struct OnNowSearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search what's on now", text: $text)
                .textFieldStyle(.plain)
                .onExitCommand { text = "" }
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Clear")
                    .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 7))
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
