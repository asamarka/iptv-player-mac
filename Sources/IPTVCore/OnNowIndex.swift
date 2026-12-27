import Foundation

/// Each channel's programmes, matched once, so "what's on now" can be searched on every keystroke.
public struct OnNowIndex: Sendable {
    private let entries: [(channel: Channel, programmes: [Programme])]

    public init(channels: [Channel] = [], guide: EPGGuide = EPGGuide()) {
        guard !guide.isEmpty else { entries = []; return }
        entries = channels.compactMap { channel in
            let programmes = guide.programmes(for: channel)
            return programmes.isEmpty ? nil : (channel, programmes)
        }
    }

    /// True when no channel in the playlist has guide data, so there is nothing to search.
    public var isEmpty: Bool { entries.isEmpty }

    /// Channels showing a matching programme at `date`. Every word must appear in the title or
    /// description, ignoring case and accents. Title matches come first.
    public func channels(matching query: String, at date: Date) -> [Channel] {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return [] }
        func matches(_ text: String) -> Bool {
            words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
        var inTitle: [Channel] = [], inDescription: [Channel] = []
        for (channel, programmes) in entries {
            guard let now = programmes.first(where: { $0.isOn(at: date) }) else { continue }
            if matches(now.title) {
                inTitle.append(channel)
            } else if let description = now.description, matches(now.title + " " + description) {
                inDescription.append(channel)
            }
        }
        return inTitle + inDescription
    }
}
