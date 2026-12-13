import Foundation

/// Parser for "extended M3U" IPTV playlists.
///
/// Supports `#EXTM3U url-tvg="..."`, `#EXTINF` with tvg-id / tvg-name / tvg-logo / group-title
/// attributes, `#EXTGRP`, and `#EXTVLCOPT:http-user-agent=` / `http-referrer=` options.
public enum M3UParser {

    public static func parse(_ text: String) -> Playlist {
        var channels: [Channel] = []
        var epgURL: String?

        var pendingName: String?
        var pendingAttrs: [String: String] = [:]
        var pendingGroup: String?
        var pendingHeaders: [String: String] = [:]

        text.enumerateLines { rawLine, _ in
            var line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("\u{FEFF}") { line.removeFirst() }
            guard !line.isEmpty else { return }
            let upper = line.uppercased()

            if upper.hasPrefix("#EXTM3U") {
                let attrs = attributes(in: line)
                let raw = attrs["url-tvg"] ?? attrs["x-tvg-url"]
                epgURL = raw?.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) }
                if epgURL?.isEmpty == true { epgURL = nil }
            } else if upper.hasPrefix("#EXTINF") {
                pendingAttrs = attributes(in: line)
                pendingName = title(of: line)
            } else if upper.hasPrefix("#EXTGRP:") {
                pendingGroup = String(line.dropFirst("#EXTGRP:".count)).trimmingCharacters(in: .whitespaces)
            } else if upper.hasPrefix("#EXTVLCOPT:") {
                let opt = line.dropFirst("#EXTVLCOPT:".count)
                let parts = opt.split(separator: "=", maxSplits: 1).map(String.init)
                let key = parts.first?.trimmingCharacters(in: .whitespaces).lowercased() ?? ""
                let value = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
                switch key {
                case "http-user-agent": pendingHeaders["User-Agent"] = value
                case "http-referrer", "http-referer": pendingHeaders["Referer"] = value
                default: break
                }
            } else if line.hasPrefix("#") {
                // Other directives and comments.
            } else {
                // A URL line closes the current entry.
                var headers = pendingHeaders
                if let ua = pendingAttrs["http-user-agent"] { headers["User-Agent"] = ua }
                if let ref = pendingAttrs["http-referrer"] { headers["Referer"] = ref }

                let fallbackName = line.split(separator: "?").first.map { String($0.split(separator: "/").last ?? "") } ?? line
                let name = nonEmpty(pendingName) ?? nonEmpty(pendingAttrs["tvg-name"]) ?? fallbackName
                channels.append(Channel(
                    id: "\(channels.count)|\(line)",
                    name: name,
                    url: line,
                    group: (pendingAttrs["group-title"] ?? pendingGroup ?? "").trimmingCharacters(in: .whitespaces),
                    logo: nonEmpty(pendingAttrs["tvg-logo"]),
                    tvgId: nonEmpty(pendingAttrs["tvg-id"]),
                    tvgName: nonEmpty(pendingAttrs["tvg-name"]),
                    headers: headers
                ))
                pendingName = nil
                pendingAttrs = [:]
                pendingGroup = nil
                pendingHeaders = [:]
            }
        }
        return Playlist(channels: channels, epgURL: epgURL)
    }

    private static func nonEmpty(_ s: String?) -> String? {
        guard let s, !s.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return s
    }

    /// Parses `key="value"` pairs. Keys are lower-cased.
    static func attributes(in line: String) -> [String: String] {
        var result: [String: String] = [:]
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            // Find `="`
            guard chars[i] == "=", i + 1 < chars.count, chars[i + 1] == "\"" else { i += 1; continue }
            // Key: run of [A-Za-z0-9_-] before '='
            var k = i - 1
            while k >= 0, chars[k].isLetter || chars[k].isNumber || chars[k] == "-" || chars[k] == "_" { k -= 1 }
            let key = String(chars[(k + 1)..<i]).lowercased()
            // Value: up to the closing quote
            var j = i + 2
            while j < chars.count, chars[j] != "\"" { j += 1 }
            if !key.isEmpty, j <= chars.count {
                result[key] = String(chars[(i + 2)..<min(j, chars.count)])
            }
            i = j + 1
        }
        return result
    }

    /// The display title is everything after the first comma that is outside quotes.
    static func title(of line: String) -> String {
        var inQuotes = false
        for (idx, ch) in zip(line.indices, line) {
            if ch == "\"" { inQuotes.toggle() }
            else if ch == ",", !inQuotes {
                return String(line[line.index(after: idx)...]).trimmingCharacters(in: .whitespaces)
            }
        }
        return ""
    }
}
