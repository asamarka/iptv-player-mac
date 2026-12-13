import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Playlist and guide settings. Shown on first launch and in the Settings window (⌘,).
struct SetupView: View {
    @Environment(AppModel.self) private var model
    let isOnboarding: Bool

    @State private var playlist = ""
    @State private var epg = ""
    @State private var saved = false

    static let examplePlaylist = "https://iptv-org.github.io/iptv/index.m3u"

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if isOnboarding {
                Text("Welcome to IPTV Player").font(.largeTitle.bold())
            }
            Text("Add an M3U / M3U8 playlist from your IPTV provider or any source you're allowed to watch. A guide (XMLTV, .xml or .xml.gz) is optional; if the playlist names one, it's used automatically.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 6) {
                Text("Playlist URL or file").font(.headline)
                HStack {
                    TextField("http://example.com/playlist.m3u", text: $playlist)
                        .textFieldStyle(.roundedBorder)
                    Button("Choose File…") { if let path = pickFile() { playlist = path } }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Guide (EPG) URL or file, optional").font(.headline)
                HStack {
                    TextField("http://example.com/guide.xml.gz", text: $epg)
                        .textFieldStyle(.roundedBorder)
                    Button("Choose File…") { if let path = pickFile() { epg = path } }
                }
            }

            HStack {
                Button(isOnboarding ? "Load Channels" : "Save and Reload") {
                    model.saveSources(playlist: playlist, epg: epg)
                    saved = true
                }
                .keyboardShortcut(.defaultAction)
                .disabled(playlist.trimmingCharacters(in: .whitespaces).isEmpty)

                Button("Try Free Public Channels (iptv-org)") { playlist = Self.examplePlaylist }

                if saved && !isOnboarding {
                    Label("Saved", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                }
            }

            Text("iptv-org is a community-maintained list of publicly available free-to-air streams. It has thousands of channels and some will be offline. Country and language lists are at github.com/iptv-org/iptv.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear {
            playlist = model.playlistSource
            epg = model.epgSource
        }
    }

    private func pickFile() -> String? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.data]
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
}
