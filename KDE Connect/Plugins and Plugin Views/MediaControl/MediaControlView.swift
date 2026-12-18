/*
 * SPDX-FileCopyrightText: 2026 LaskyWolf
 *
 * SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL
 */

#if !os(macOS)

import SwiftUI

struct MediaControlView: View {
    @ObservedObject var mediaControlPlugin: MediaControl
    /// While dragging the seek bar, the position the finger is at
    @State private var scrubPosition: Double?

    private var nowPlaying: NowPlaying { mediaControlPlugin.nowPlaying }

    var body: some View {
        ScrollView {
            if mediaControlPlugin.players.isEmpty {
                Text("No media players are open")
                    .foregroundColor(.secondary)
                    .padding(.top, 80)
            } else {
                VStack(spacing: 24) {
                    albumArt
                    titles
                    if let length = nowPlaying.length {
                        seekBar(length: length)
                    }
                    controls
                    if let volume = nowPlaying.volume {
                        volumeSlider(volume: volume)
                    }
                }
                .padding()
                .frame(maxWidth: 500)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Media Control")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if mediaControlPlugin.players.count > 1 {
                    Picker("Player", selection: Binding {
                        mediaControlPlugin.selectedPlayer ?? ""
                    } set: { player in
                        mediaControlPlugin.select(player)
                    }) {
                        ForEach(mediaControlPlugin.players, id: \.self) { player in
                            Text(player).tag(player)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }
        }
        .refreshable {
            mediaControlPlugin.requestPlayerList()
        }
        .onAppear {
            mediaControlPlugin.requestPlayerList()
        }
    }

    private var albumArt: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color(.secondarySystemFill))
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 300)
            .overlay {
                if let url = URL(string: nowPlaying.albumArtUrl),
                   url.scheme == "http" || url.scheme == "https" {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        placeholderIcon
                    }
                } else {
                    placeholderIcon
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityHidden(true)
    }

    private var placeholderIcon: some View {
        Image(systemName: "music.note")
            .font(.system(size: 64))
            .foregroundColor(.secondary)
    }

    private var titles: some View {
        VStack(spacing: 4) {
            Text(nowPlaying.title.isEmpty ? mediaControlPlugin.selectedPlayer ?? "" : nowPlaying.title)
                .font(.title2.bold())
            let subtitle = [nowPlaying.artist, nowPlaying.album].filter { !$0.isEmpty }.joined(separator: " — ")
            if !subtitle.isEmpty {
                Text(subtitle)
                    .foregroundColor(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .lineLimit(2)
    }

    private func seekBar(length: Int) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let position = scrubPosition ?? Double(nowPlaying.position(at: context.date))
            VStack(spacing: 4) {
                Slider(value: Binding {
                    position
                } set: { newValue in
                    scrubPosition = newValue
                }, in: 0...Double(length), onEditingChanged: { isEditing in
                    if !isEditing, let scrubPosition {
                        mediaControlPlugin.seek(to: Int(scrubPosition))
                        self.scrubPosition = nil
                    }
                })
                .disabled(!nowPlaying.canSeek)
                .accessibilityLabel("Position")
                .accessibilityValue(formatTime(Int(position)))

                HStack {
                    Text(formatTime(Int(position)))
                    Spacer()
                    Text("-" + formatTime(length - Int(position)))
                }
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
                .accessibilityHidden(true)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 48) {
            Button {
                mediaControlPlugin.sendAction("Previous")
            } label: {
                Image(systemName: "backward.fill")
                    .font(.title)
                    .frame(width: 56, height: 56)
            }
            .disabled(!nowPlaying.canGoPrevious)
            .accessibilityLabel("Previous")

            Button {
                mediaControlPlugin.sendAction("PlayPause")
            } label: {
                Image(systemName: nowPlaying.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 44))
                    .frame(width: 64, height: 64)
            }
            .disabled(!(nowPlaying.isPlaying ? nowPlaying.canPause : nowPlaying.canPlay))
            .accessibilityLabel(nowPlaying.isPlaying ? "Pause" : "Play")

            Button {
                mediaControlPlugin.sendAction("Next")
            } label: {
                Image(systemName: "forward.fill")
                    .font(.title)
                    .frame(width: 56, height: 56)
            }
            .disabled(!nowPlaying.canGoNext)
            .accessibilityLabel("Next")
        }
    }

    private func volumeSlider(volume: Int) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "speaker.fill")
            Slider(value: Binding {
                Double(volume)
            } set: { newValue in
                mediaControlPlugin.setVolume(Int(newValue))
            }, in: 0...100)
            .accessibilityLabel("Player Volume")
            .accessibilityValue("\(volume) percent")
            Image(systemName: "speaker.wave.3.fill")
        }
        .foregroundColor(.secondary)
    }

    /// "3:07", or "1:02:03" past an hour
    private func formatTime(_ milliseconds: Int) -> String {
        let seconds = max(milliseconds, 0) / 1000
        let (hours, minutes, secs) = (seconds / 3600, seconds / 60 % 60, seconds % 60)
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }
}

#endif
