import Foundation

/// Guide data matched against playlist channels by tvg-id, falling back to the channel name.
public struct EPGGuide: Sendable {
    public var programmes: [String: [Programme]]
    public var displayNames: [String: String]

    public init(programmes: [String: [Programme]] = [:], displayNames: [String: String] = [:]) {
        self.programmes = programmes
        self.displayNames = displayNames
    }

    public init(_ result: XMLTVParser.Result) {
        self.init(programmes: result.programmes, displayNames: result.displayNames)
    }

    public var isEmpty: Bool { programmes.isEmpty }

    public func programmes(for channel: Channel) -> [Programme] {
        if let id = channel.tvgId, let list = programmes[id] { return list }
        for name in [channel.tvgName, channel.name].compactMap({ $0 }) {
            if let id = displayNames[XMLTVParser.normalize(name)], let list = programmes[id] { return list }
        }
        return []
    }

    /// The programme on now, and the one after it.
    public func nowNext(for channel: Channel, at date: Date) -> (now: Programme?, next: Programme?) {
        let list = programmes(for: channel)
        if let i = list.firstIndex(where: { $0.isOn(at: date) }) {
            return (list[i], i + 1 < list.count ? list[i + 1] : nil)
        }
        return (nil, list.first { $0.start > date })
    }
}
