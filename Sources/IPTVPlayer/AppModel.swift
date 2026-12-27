import AppKit
import Foundation
import IPTVCore
import Observation
import SwiftUI

enum SidebarItem: Hashable {
    case all
    case favorites
    case group(String)
}

@Observable
@MainActor
final class AppModel {

    // MARK: Settings (persisted in UserDefaults)

    var playlistSource: String = UserDefaults.standard.string(forKey: Keys.playlist) ?? "" {
        didSet { UserDefaults.standard.set(playlistSource, forKey: Keys.playlist) }
    }
    var epgSource: String = UserDefaults.standard.string(forKey: Keys.epg) ?? "" {
        didSet { UserDefaults.standard.set(epgSource, forKey: Keys.epg) }
    }
    private(set) var favorites: Set<String> = Set(UserDefaults.standard.stringArray(forKey: Keys.favorites) ?? []) {
        didSet { UserDefaults.standard.set(Array(favorites), forKey: Keys.favorites) }
    }
    private var lastChannelURL: String? = UserDefaults.standard.string(forKey: Keys.lastChannel) {
        didSet { UserDefaults.standard.set(lastChannelURL, forKey: Keys.lastChannel) }
    }

    // MARK: Data

    private(set) var playlist = Playlist()
    private(set) var guide = EPGGuide()
    private(set) var onNow = OnNowIndex()
    private(set) var isLoadingPlaylist = false
    private(set) var isLoadingGuide = false
    var errorMessage: String?

    // MARK: UI state

    var sidebarSelection: SidebarItem? = .all {
        didSet { if sidebarSelection != oldValue { onNowSearchText = "" } }
    }
    var searchText = ""
    /// Searches the programmes on now, across every channel.
    var onNowSearchText = ""
    var isSearchingOnNow: Bool { !onNowSearchText.trimmingCharacters(in: .whitespaces).isEmpty }
    var columnVisibility: NavigationSplitViewVisibility = .all
    var showInfoBar = true
    var selectedChannelID: Channel.ID? {
        didSet {
            guard selectedChannelID != oldValue, let channel = selectedChannel else { return }
            lastChannelURL = channel.url
            player.play(channel)
        }
    }
    /// Ticks every 30 seconds so "now playing" stays current.
    private(set) var now = Date()

    let player = PlayerController()

    var hasPlaylist: Bool { !playlistSource.trimmingCharacters(in: .whitespaces).isEmpty }

    var selectedChannel: Channel? {
        guard let id = selectedChannelID else { return nil }
        return playlist.channels.first { $0.id == id }
    }

    var visibleChannels: [Channel] {
        let base: [Channel]
        if isSearchingOnNow {
            base = onNow.channels(matching: onNowSearchText, at: now)
        } else {
            switch sidebarSelection ?? .all {
            case .all: base = playlist.channels
            case .favorites: base = playlist.channels.filter { favorites.contains($0.favoriteKey) }
            case .group(let g): base = playlist.channels.filter { $0.group == g }
            }
        }
        let q = searchText.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return base }
        return base.filter { $0.name.localizedCaseInsensitiveContains(q) || $0.group.localizedCaseInsensitiveContains(q) }
    }

    var favoriteCount: Int { playlist.channels.filter { favorites.contains($0.favoriteKey) }.count }

    // MARK: Lifecycle

    init() {
        if let cached = try? String(contentsOf: Self.cacheURL, encoding: .utf8) {
            playlist = M3UParser.parse(cached)
        }
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                self?.now = Date()
            }
        }
        if hasPlaylist {
            Task { await reload() }
        }
    }

    // MARK: Actions

    func saveSources(playlist: String, epg: String) {
        playlistSource = playlist.trimmingCharacters(in: .whitespacesAndNewlines)
        epgSource = epg.trimmingCharacters(in: .whitespacesAndNewlines)
        Task { await reload() }
    }

    func reload() async {
        guard hasPlaylist, !isLoadingPlaylist else { return }
        isLoadingPlaylist = true
        errorMessage = nil
        defer { isLoadingPlaylist = false }

        do {
            let data = try await Self.load(playlistSource)
            let text = String(decoding: data, as: UTF8.self)
            let parsed = await Task.detached { M3UParser.parse(text) }.value
            guard !parsed.channels.isEmpty else {
                throw LoadError("No channels found. Is this an M3U playlist?")
            }
            playlist = parsed
            // Channel ids can change with the playlist, so rematch the guide we already have.
            let currentGuide = guide
            onNow = await Task.detached { OnNowIndex(channels: parsed.channels, guide: currentGuide) }.value
            try? FileManager.default.createDirectory(at: Self.cacheURL.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            try? data.write(to: Self.cacheURL)
        } catch {
            errorMessage = "Couldn't load playlist: \(error.localizedDescription)"
        }

        if selectedChannelID == nil, let last = lastChannelURL,
           let channel = playlist.channels.first(where: { $0.url == last }) {
            selectedChannelID = channel.id
        }

        let epg = epgSource.isEmpty ? (playlist.epgURL ?? "") : epgSource
        if !epg.isEmpty, !playlist.channels.isEmpty {
            await loadGuide(from: epg)
        }
    }

    private func loadGuide(from source: String) async {
        isLoadingGuide = true
        defer { isLoadingGuide = false }
        let channels = playlist.channels
        do {
            let data = try await Self.load(source)
            (guide, onNow) = try await Task.detached(priority: .utility) { () throws -> (EPGGuide, OnNowIndex) in
                let xml = Gzip.isGzipped(data) ? try Gzip.decompress(data) : data
                // Channels without a tvg-id are matched by name, so only pre-filter when every channel has one.
                let ids: Set<String>? = channels.allSatisfy { $0.tvgId != nil }
                    ? Set(channels.compactMap(\.tvgId)) : nil
                let now = Date()
                let guide = EPGGuide(try XMLTVParser.parse(
                    data: xml, wantedIds: ids,
                    window: now.addingTimeInterval(-3 * 3600)...now.addingTimeInterval(36 * 3600)))
                return (guide, OnNowIndex(channels: channels, guide: guide))
            }.value
        } catch {
            if errorMessage == nil { errorMessage = "Couldn't load guide: \(error.localizedDescription)" }
        }
    }

    func toggleFavorite(_ channel: Channel) {
        if favorites.contains(channel.favoriteKey) {
            favorites.remove(channel.favoriteKey)
        } else {
            favorites.insert(channel.favoriteKey)
        }
    }

    func isFavorite(_ channel: Channel) -> Bool { favorites.contains(channel.favoriteKey) }

    /// Moves to the next (+1) or previous (-1) channel in the current list, wrapping around.
    func zap(_ delta: Int) {
        let list = visibleChannels
        guard !list.isEmpty else { return }
        let current = list.firstIndex { $0.id == selectedChannelID } ?? (delta > 0 ? -1 : 0)
        let next = ((current + delta) % list.count + list.count) % list.count
        selectedChannelID = list[next].id
    }

    func toggleChannelList() {
        columnVisibility = columnVisibility == .detailOnly ? .all : .detailOnly
    }

    // MARK: Loading helpers

    struct LoadError: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    static let userAgent = "IPTVPlayer/1.0 (Macintosh)"

    /// Loads an http(s) URL, a file:// URL or a plain file path.
    static func load(_ source: String) async throws -> Data {
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
            var request = URLRequest(url: url, timeoutInterval: 60)
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw LoadError("HTTP \(http.statusCode) from \(url.host() ?? trimmed)")
            }
            return data
        }
        let fileURL = trimmed.hasPrefix("file://")
            ? URL(string: trimmed)!
            : URL(fileURLWithPath: (trimmed as NSString).expandingTildeInPath)
        return try await Task.detached { try Data(contentsOf: fileURL) }.value
    }

    private static var cacheURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("IPTVPlayer", isDirectory: true)
            .appendingPathComponent("playlist-cache.m3u")
    }

    private enum Keys {
        static let playlist = "playlistSource"
        static let epg = "epgSource"
        static let favorites = "favorites"
        static let lastChannel = "lastChannelURL"
    }
}
