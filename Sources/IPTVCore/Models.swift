import Foundation

/// One playable entry from an M3U playlist.
public struct Channel: Identifiable, Hashable, Sendable {
    /// Unique within a playlist (position + URL), so duplicate URLs still get their own row.
    public let id: String
    public let name: String
    public let url: String
    public let group: String
    public let logo: String?
    /// `tvg-id`, used to match XMLTV guide data.
    public let tvgId: String?
    /// `tvg-name`, used as a fallback when matching guide data.
    public let tvgName: String?
    /// Extra HTTP headers (User-Agent, Referer) from `#EXTVLCOPT` lines or attributes.
    public let headers: [String: String]

    /// Stable key for favorites. The URL is the most stable thing a playlist gives us.
    public var favoriteKey: String { url }

    public init(id: String, name: String, url: String, group: String = "", logo: String? = nil,
                tvgId: String? = nil, tvgName: String? = nil, headers: [String: String] = [:]) {
        self.id = id
        self.name = name
        self.url = url
        self.group = group
        self.logo = logo
        self.tvgId = tvgId
        self.tvgName = tvgName
        self.headers = headers
    }
}

public struct Playlist: Sendable {
    public var channels: [Channel]
    /// Guide URL advertised in the playlist header (`url-tvg` / `x-tvg-url`), if any.
    public var epgURL: String?

    public init(channels: [Channel] = [], epgURL: String? = nil) {
        self.channels = channels
        self.epgURL = epgURL
    }

    /// Group names in first-seen order, without blanks.
    public var groups: [String] {
        var seen = Set<String>()
        return channels.compactMap { c in
            guard !c.group.isEmpty, seen.insert(c.group).inserted else { return nil }
            return c.group
        }
    }
}

public struct Programme: Hashable, Sendable {
    public let channelId: String
    public let start: Date
    public let stop: Date
    public let title: String
    public let description: String?

    public init(channelId: String, start: Date, stop: Date, title: String, description: String? = nil) {
        self.channelId = channelId
        self.start = start
        self.stop = stop
        self.title = title
        self.description = description
    }

    public func isOn(at date: Date) -> Bool { start <= date && date < stop }

    public func progress(at date: Date) -> Double {
        let total = stop.timeIntervalSince(start)
        guard total > 0 else { return 0 }
        return min(max(date.timeIntervalSince(start) / total, 0), 1)
    }
}
