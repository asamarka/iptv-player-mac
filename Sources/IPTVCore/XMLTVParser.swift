import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// Streaming XMLTV parser. Keeps only programmes for `wantedIds` that overlap `window`,
/// so large guides don't use much memory.
public final class XMLTVParser: NSObject, XMLParserDelegate {

    public struct Result: Sendable {
        public var programmes: [String: [Programme]]
        /// Normalized display name -> XMLTV channel id, for matching playlist entries without tvg-id.
        public var displayNames: [String: String]
    }

    public static func parse(data: Data, wantedIds: Set<String>?, window: ClosedRange<Date>) throws -> Result {
        let delegate = XMLTVParser(wantedIds: wantedIds, window: window)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldResolveExternalEntities = false
        if !parser.parse(), delegate.programmes.isEmpty, delegate.displayNames.isEmpty {
            throw parser.parserError ?? CocoaError(.fileReadCorruptFile)
        }
        for key in delegate.programmes.keys {
            delegate.programmes[key]?.sort { $0.start < $1.start }
        }
        return Result(programmes: delegate.programmes, displayNames: delegate.displayNames)
    }

    public static func normalize(_ name: String) -> String {
        String(name.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    // MARK: - Delegate state

    private let wantedIds: Set<String>?
    private let window: ClosedRange<Date>
    private var programmes: [String: [Programme]] = [:]
    private var displayNames: [String: String] = [:]

    private var channelId: String?          // inside <channel id=...>
    private var progChannel: String?        // inside a wanted <programme>
    private var progStart: Date?
    private var progStop: Date?
    private var progTitle: String?
    private var progDesc: String?
    private var text = ""
    private var capturing = false

    private init(wantedIds: Set<String>?, window: ClosedRange<Date>) {
        self.wantedIds = wantedIds
        self.window = window
    }

    public func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                       qualifiedName: String?, attributes attrs: [String: String] = [:]) {
        switch name {
        case "channel":
            channelId = attrs["id"]
        case "display-name" where channelId != nil:
            text = ""; capturing = true
        case "programme":
            guard let ch = attrs["channel"], wantedIds?.contains(ch) ?? true,
                  let start = Self.parseTime(attrs["start"]) else { return }
            let stop = Self.parseTime(attrs["stop"]) ?? start.addingTimeInterval(3600)
            guard stop > window.lowerBound, start < window.upperBound else { return }
            progChannel = ch; progStart = start; progStop = stop; progTitle = nil; progDesc = nil
        case "title" where progChannel != nil && progTitle == nil,
             "desc" where progChannel != nil && progDesc == nil:
            text = ""; capturing = true
        default:
            break
        }
    }

    public func parser(_ parser: XMLParser, foundCharacters string: String) {
        if capturing { text += string }
    }

    public func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "display-name" where capturing:
            if let id = channelId, !value.isEmpty {
                let key = Self.normalize(value)
                if displayNames[key] == nil { displayNames[key] = id }
            }
        case "channel":
            channelId = nil
        case "title" where capturing:
            progTitle = value
        case "desc" where capturing:
            progDesc = value
        case "programme":
            if let ch = progChannel, let start = progStart, let stop = progStop {
                programmes[ch, default: []].append(
                    Programme(channelId: ch, start: start, stop: stop, title: progTitle ?? "", description: progDesc))
            }
            progChannel = nil
        default:
            break
        }
        capturing = false
        text = ""
    }

    /// XMLTV times look like `20241213193000 +0100`. Seconds and the offset are optional (UTC assumed).
    public static func parseTime(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let v = Array(raw.trimmingCharacters(in: .whitespaces).utf8)
        func digits(_ from: Int, _ len: Int) -> Int? {
            guard from + len <= v.count else { return nil }
            var n = 0
            for b in v[from..<(from + len)] {
                guard b >= 48, b <= 57 else { return nil }
                n = n * 10 + Int(b - 48)
            }
            return n
        }
        guard let year = digits(0, 4), let month = digits(4, 2), let day = digits(6, 2),
              let hour = digits(8, 2), let minute = digits(10, 2) else { return nil }
        let second = digits(12, 2)
        var rest = v.count > (second != nil ? 14 : 12) ? Array(v[(second != nil ? 14 : 12)...]) : []
        while rest.first == 32 { rest.removeFirst() }

        var offset = 0
        if rest.count >= 5, rest[0] == 43 || rest[0] == 45 {   // '+' or '-'
            let s = String(decoding: rest[1..<5], as: UTF8.self)
            if let hhmm = Int(s) {
                offset = (hhmm / 100 * 60 + hhmm % 100) * 60 * (rest[0] == 45 ? -1 : 1)
            }
        }
        let days = daysFromCivil(year, month, day)
        let secs = days * 86400 + hour * 3600 + minute * 60 + (second ?? 0) - offset
        return Date(timeIntervalSince1970: TimeInterval(secs))
    }

    /// Days since 1970-01-01 (Howard Hinnant's algorithm).
    private static func daysFromCivil(_ y0: Int, _ m: Int, _ d: Int) -> Int {
        let y = m <= 2 ? y0 - 1 : y0
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (m > 2 ? m - 3 : m + 9) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }
}
