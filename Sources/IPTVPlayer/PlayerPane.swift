import AVKit
import IPTVCore
import SwiftUI

struct PlayerPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.black
                if model.selectedChannel != nil {
                    VideoView(player: model.player.player)
                } else {
                    ContentUnavailableView("Pick a channel", systemImage: "play.tv",
                                           description: Text("Choose a channel from the list. Use ⌘↑ / ⌘↓ to switch channels and ⌘L to hide the list."))
                        .foregroundStyle(.white)
                }
                if model.selectedChannel != nil, model.player.isBuffering, model.player.errorMessage == nil {
                    ProgressView().controlSize(.large).tint(.white)
                }
                if let error = model.player.errorMessage {
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle").font(.largeTitle)
                        Text(error).multilineTextAlignment(.center)
                        Text("⌘↓ for the next channel").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(24)
                    .frame(maxWidth: 520)
                    .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(.white)
                }
            }
            if model.showInfoBar, let channel = model.selectedChannel {
                InfoBar(channel: channel)
            }
        }
        .navigationTitle(model.selectedChannel?.name ?? "IPTV Player")
    }
}

private struct InfoBar: View {
    @Environment(AppModel.self) private var model
    let channel: Channel

    var body: some View {
        let (now, next) = model.guide.nowNext(for: channel, at: model.now)
        HStack(alignment: .center, spacing: 14) {
            ChannelLogo(channel: channel, height: 40)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(channel.name).font(.headline).lineLimit(1)
                    if model.isFavorite(channel) {
                        Image(systemName: "star.fill").foregroundStyle(.yellow).font(.caption)
                    }
                    if !channel.group.isEmpty {
                        Text(channel.group).font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let now {
                    HStack(spacing: 8) {
                        Text("\(now.start.formatted(date: .omitted, time: .shortened))–\(now.stop.formatted(date: .omitted, time: .shortened))")
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        Text(now.title).font(.subheadline).lineLimit(1)
                    }
                    ProgressView(value: now.progress(at: model.now))
                        .frame(maxWidth: 360)
                        .controlSize(.mini)
                } else if model.isLoadingGuide {
                    Text("Loading guide…").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("No guide info").font(.caption).foregroundStyle(.secondary)
                }
                if let next {
                    Text("Next \(next.start.formatted(date: .omitted, time: .shortened))  \(next.title)")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            if let desc = now?.description, !desc.isEmpty {
                Text(desc)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .frame(maxWidth: 420, alignment: .leading)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

/// AppKit's AVPlayerView: native controls, full screen and Picture in Picture.
private struct VideoView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .floating
        view.showsFullScreenToggleButton = true
        view.allowsPictureInPicturePlayback = true
        view.videoGravity = .resizeAspect
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}
