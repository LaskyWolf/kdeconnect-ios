/*
 * SPDX-FileCopyrightText: 2026 LaskyWolf
 *
 * SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL
 */

import SwiftUI

/// An audio output ("sink") of the remote device
struct Sink: Identifiable, Equatable {
    /// Unique, used to address the sink in packets
    let name: String
    var description: String
    var volume: Int
    /// The volume at 100%: 65536 with PulseAudio, 100 on Windows and macOS
    var maxVolume: Int
    var muted: Bool
    /// Whether this is the default output
    var enabled: Bool

    var id: String { name }
}

/// Controls the volume of the remote device's audio outputs, like the desktop's systemvolume plugin.
@objc class SystemVolume: NSObject, ObservablePlugin {
    @objc weak var controlDevice: Device?
    @Published var sinks: [Sink] = []
    private let logger = Logger()

    @objc init(controlDevice: Device) {
        self.controlDevice = controlDevice
    }

    @objc func connected() {
        requestSinks()
    }

    @objc func onDevicePacketReceived(np: NetworkPacket) {
        guard np.type == .systemVolume else { return }
        if let sinkList = np.object(forKey: "sinkList") as? [[String: Any]] {
            let newSinks = sinkList.compactMap(Self.sink(from:))
            DispatchQueue.main.async { [weak self] in
                self?.sinks = newSinks
            }
            return
        }
        // A change to a single sink
        guard let name = np.object(forKey: "name") as? String else {
            logger.info("SystemVolume packet with neither sinkList nor name, ignoring")
            return
        }
        let volume = np.bodyHasKey("volume") ? np.integer(forKey: "volume") : nil
        let muted = np.bodyHasKey("muted") ? np.bool(forKey: "muted") : nil
        let enabled = np.bodyHasKey("enabled") ? np.bool(forKey: "enabled") : nil
        DispatchQueue.main.async { [weak self] in
            guard let self, let index = self.sinks.firstIndex(where: { $0.name == name }) else { return }
            if let volume { self.sinks[index].volume = volume }
            if let muted { self.sinks[index].muted = muted }
            if let enabled { self.sinks[index].enabled = enabled }
        }
    }

    private static func sink(from dict: [String: Any]) -> Sink? {
        guard let name = dict["name"] as? String else { return nil }
        return Sink(name: name,
                    description: dict["description"] as? String ?? name,
                    volume: dict["volume"] as? Int ?? 0,
                    maxVolume: max(dict["maxVolume"] as? Int ?? 100, 1),
                    muted: dict["muted"] as? Bool ?? false,
                    enabled: dict["enabled"] as? Bool ?? false)
    }

    func requestSinks() {
        let np = NetworkPacket(type: .systemVolumeRequest)
        np.setBool(true, forKey: "requestSinks")
        controlDevice?.send(np, tag: Int(PACKET_TAG_NORMAL))
    }

    func setVolume(_ volume: Int, of sink: Sink) {
        update(sink) { $0.volume = volume }
        let np = NetworkPacket(type: .systemVolumeRequest)
        np.setObject(sink.name, forKey: "name")
        np.setInteger(volume, forKey: "volume")
        controlDevice?.send(np, tag: Int(PACKET_TAG_NORMAL))
    }

    func setMuted(_ muted: Bool, of sink: Sink) {
        update(sink) { $0.muted = muted }
        let np = NetworkPacket(type: .systemVolumeRequest)
        np.setObject(sink.name, forKey: "name")
        np.setBool(muted, forKey: "muted")
        controlDevice?.send(np, tag: Int(PACKET_TAG_NORMAL))
    }

    func makeDefault(_ sink: Sink) {
        for index in sinks.indices {
            sinks[index].enabled = sinks[index].name == sink.name
        }
        let np = NetworkPacket(type: .systemVolumeRequest)
        np.setObject(sink.name, forKey: "name")
        np.setBool(true, forKey: "enabled")
        controlDevice?.send(np, tag: Int(PACKET_TAG_NORMAL))
    }

    /// Show the change right away instead of waiting for the remote device to confirm it
    private func update(_ sink: Sink, _ change: (inout Sink) -> Void) {
        guard let index = sinks.firstIndex(where: { $0.name == sink.name }) else { return }
        change(&sinks[index])
    }
}
