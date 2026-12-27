import Foundation

/// Turns AVPlayer failures into a message that says what actually went wrong.
public enum PlaybackError {
    public static func message(for error: Error?, url: String) -> String {
        let chain = errorChain(error)
        for e in chain {
            if let reason = knownReason(e) { return "\(reason) (error \(e.code))" }
        }
        let path = url.split(separator: "?").first.map(String.init)?.lowercased() ?? ""
        if [".ts", ".mkv", ".flv", ".mpd"].contains(where: { path.hasSuffix($0) }) {
            return "macOS's built-in player can't play this stream format (MPEG-DASH, raw MPEG-TS, MKV or FLV). HLS (.m3u8) and MP4 streams work."
        }
        guard let deepest = chain.last else { return "Can't play this channel, and macOS gave no reason." }
        return "Can't play this channel: \(deepest.localizedDescription) (error \(deepest.code))"
    }

    /// The error followed by its underlying errors. AVFoundation often wraps the useful one.
    private static func errorChain(_ error: Error?) -> [NSError] {
        var chain: [NSError] = []
        var next = error.map { $0 as NSError }
        while let e = next, chain.count < 8 {
            chain.append(e)
            next = (e.userInfo[NSUnderlyingErrorKey] as? Error).map { $0 as NSError }
        }
        return chain
    }

    private static func knownReason(_ error: NSError) -> String? {
        switch error.domain {
        case NSURLErrorDomain, "kCFErrorDomainCFNetwork":
            switch error.code {
            case -1022: return "macOS blocked this channel because it uses an unsecured http:// address. This is an app settings problem, not your network."
            case -1009: return "Your Mac isn't connected to the internet."
            case -1001: return "This channel's server took too long to answer. It may be offline."
            case -1003, -1006: return "This channel's server can't be found. The channel has probably moved or shut down."
            case -1004, -1005: return "Couldn't stay connected to this channel's server. It may be offline."
            case -1204 ... -1200: return "Couldn't make a secure connection to this channel's server. Its security certificate may be invalid."
            default: return nil
            }
        case "CoreMediaErrorDomain":
            switch error.code {
            case -12660: return "This channel's server refused access. It may need a subscription or be limited to certain countries."
            case -12938: return "This channel's stream wasn't found on its server. It has probably moved or shut down."
            default: return nil
            }
        default: return nil
        }
    }
}
