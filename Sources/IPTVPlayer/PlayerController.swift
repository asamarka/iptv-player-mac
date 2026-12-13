import AVFoundation
import Foundation
import IPTVCore
import Observation

/// Owns the AVPlayer and reports loading / error state for the current channel.
@Observable
@MainActor
final class PlayerController {
    let player = AVPlayer()
    private(set) var isBuffering = false
    private(set) var errorMessage: String?

    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var waitingObservation: NSKeyValueObservation?
    @ObservationIgnored private var failObserver: NSObjectProtocol?

    init() {
        waitingObservation = player.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] player, _ in
            let waiting = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
            Task { @MainActor in self?.isBuffering = waiting }
        }
    }

    func play(_ channel: Channel) {
        errorMessage = nil
        guard let url = URL(string: channel.url) else {
            errorMessage = "This channel's address isn't a valid URL."
            return
        }
        var headers = channel.headers
        if headers["User-Agent"] == nil { headers["User-Agent"] = AppModel.userAgent }
        // Widely used AVURLAsset option for custom request headers (User-Agent, Referer).
        let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 4

        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            guard item.status == .failed else { return }
            let message = Self.describe(item.error, url: channel.url)
            Task { @MainActor in self?.errorMessage = message }
        }
        if let failObserver { NotificationCenter.default.removeObserver(failObserver) }
        failObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self] note in
            let error = note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
            let message = Self.describe(error, url: channel.url)
            Task { @MainActor in self?.errorMessage = message }
        }

        player.replaceCurrentItem(with: item)
        player.play()
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
    }

    private nonisolated static func describe(_ error: Error?, url: String) -> String {
        let path = url.split(separator: "?").first.map(String.init)?.lowercased() ?? ""
        if [".ts", ".mkv", ".flv", ".mpd"].contains(where: { path.hasSuffix($0) }) {
            return "macOS's built-in player can't play this stream format (MPEG-DASH, raw MPEG-TS, MKV or FLV). HLS (.m3u8) and MP4 streams work."
        }
        let detail = error?.localizedDescription ?? "Unknown error"
        return "Can't play this channel: \(detail). It may be offline or blocked in your region."
    }
}
