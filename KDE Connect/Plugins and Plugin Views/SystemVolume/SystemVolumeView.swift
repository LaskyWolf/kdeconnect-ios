/*
 * SPDX-FileCopyrightText: 2026 LaskyWolf
 *
 * SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL
 */

#if !os(macOS)

import SwiftUI

struct SystemVolumeView: View {
    @ObservedObject var systemVolumePlugin: SystemVolume

    var body: some View {
        List {
            ForEach(systemVolumePlugin.sinks) { sink in
                Section {
                    SinkRow(sink: sink, plugin: systemVolumePlugin)
                }
            }
        }
        .overlay {
            if systemVolumePlugin.sinks.isEmpty {
                Text("No audio outputs found")
                    .foregroundColor(.secondary)
                    .padding()
            }
        }
        .navigationTitle("PC Volume")
        .refreshable {
            systemVolumePlugin.requestSinks()
        }
        .onAppear {
            systemVolumePlugin.requestSinks()
        }
    }
}

private struct SinkRow: View {
    let sink: Sink
    let plugin: SystemVolume

    var body: some View {
        Button {
            plugin.makeDefault(sink)
        } label: {
            HStack {
                Text(sink.description)
                    .foregroundColor(.primary)
                Spacer()
                if sink.enabled {
                    Image(systemName: "checkmark")
                        .foregroundColor(.accentColor)
                }
            }
        }
        .accessibilityLabel(sink.description)
        .accessibilityHint("Makes this the default output")
        .accessibilityAddTraits(sink.enabled ? .isSelected : [])

        HStack(spacing: 12) {
            Button {
                plugin.setMuted(!sink.muted, of: sink)
            } label: {
                Image(systemName: sink.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .foregroundColor(sink.muted ? .red : .accentColor)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(sink.muted ? "Unmute" : "Mute")

            Slider(value: Binding {
                Double(sink.volume)
            } set: { newValue in
                plugin.setVolume(Int(newValue), of: sink)
            }, in: 0...Double(sink.maxVolume))
            .accessibilityLabel("Volume")
            .accessibilityValue("\(percent(of: sink)) percent")

            Text("\(percent(of: sink))%")
                .font(.body.monospacedDigit())
                .foregroundColor(.secondary)
                .frame(minWidth: 44, alignment: .trailing)
        }
    }

    private func percent(of sink: Sink) -> Int {
        sink.volume * 100 / sink.maxVolume
    }
}

#endif
