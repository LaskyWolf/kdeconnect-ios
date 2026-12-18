/*
 * SPDX-FileCopyrightText: 2026 LaskyWolf
 *
 * SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL
 */

import SwiftUI

/// What a media player on the remote device is playing
struct NowPlaying {
    var title = ""
    var artist = ""
    var album = ""
    var albumArtUrl = ""
    /// In milliseconds, nil if unknown
    var length: Int?
    /// In milliseconds, as of `positionDate`
    var position = 0
    var positionDate = Date()
    var isPlaying = false
    var canPlay = false
    var canPause = false
    var canGoNext = false
    var canGoPrevious = false
    var canSeek = false
    /// 0 to 100, nil if the player has no volume
    var volume: Int?

    /// The position now, counting the time played since the remote device last reported it
    func position(at date: Date) -> Int {
        guard isPlaying else { return position }
        let estimate = position + Int(date.timeIntervalSince(positionDate) * 1000)
        if let length {
            return min(estimate, length)
        }
        return estimate
    }
}

/// Controls the media players of the remote device, like Android's MprisPlugin.
@objc class MediaControl: NSObject, ObservablePlugin {
    @objc weak var controlDevice: Device?
    @Published var players: [String] = []
    @Published var selectedPlayer: String?
    @Published var nowPlaying = NowPlaying()

    @objc init(controlDevice: Device) {
        self.controlDevice = controlDevice
    }

    @objc func connected() {
        requestPlayerList()
    }

    @objc func onDevicePacketReceived(np: NetworkPacket) {
        guard np.type == .MPRIS else { return }
        DispatchQueue.main.async { [weak self] in
            self?.apply(np)
        }
    }

    private func apply(_ np: NetworkPacket) {
        if let playerList = np.object(forKey: "playerList") as? [String] {
            players = playerList
            if let selectedPlayer, playerList.contains(selectedPlayer) {
                requestNowPlaying()
            } else {
                select(playerList.first)
            }
            return
        }
        // Updates come for every player, keep only the shown one's
        guard let player = np.object(forKey: "player") as? String, player == selectedPlayer else { return }
        // ponytail: album art is shown only for http(s) URLs. Art from local files comes as a payload,
        // and every payload goes through the Share plugin's file saving; separate them to support it
        if np.bodyHasKey("transferringAlbumArt") { return }

        if np.bodyHasKey("title") { nowPlaying.title = np.object(forKey: "title") as? String ?? "" }
        if np.bodyHasKey("artist") { nowPlaying.artist = np.object(forKey: "artist") as? String ?? "" }
        if np.bodyHasKey("album") { nowPlaying.album = np.object(forKey: "album") as? String ?? "" }
        if np.bodyHasKey("albumArtUrl") { nowPlaying.albumArtUrl = np.object(forKey: "albumArtUrl") as? String ?? "" }
        if np.bodyHasKey("length") {
            let length = np.integer(forKey: "length")
            nowPlaying.length = length > 0 ? length : nil
        }
        if np.bodyHasKey("isPlaying") {
            // Freeze or restart the estimate from where it is now
            nowPlaying.position = nowPlaying.position(at: Date())
            nowPlaying.positionDate = Date()
            nowPlaying.isPlaying = np.bool(forKey: "isPlaying")
        }
        if np.bodyHasKey("pos") {
            nowPlaying.position = np.integer(forKey: "pos")
            nowPlaying.positionDate = Date()
        }
        if np.bodyHasKey("canPlay") { nowPlaying.canPlay = np.bool(forKey: "canPlay") }
        if np.bodyHasKey("canPause") { nowPlaying.canPause = np.bool(forKey: "canPause") }
        if np.bodyHasKey("canGoNext") { nowPlaying.canGoNext = np.bool(forKey: "canGoNext") }
        if np.bodyHasKey("canGoPrevious") { nowPlaying.canGoPrevious = np.bool(forKey: "canGoPrevious") }
        if np.bodyHasKey("canSeek") { nowPlaying.canSeek = np.bool(forKey: "canSeek") }
        if np.bodyHasKey("volume") { nowPlaying.volume = np.integer(forKey: "volume") }
    }

    func select(_ player: String?) {
        selectedPlayer = player
        nowPlaying = NowPlaying()
        requestNowPlaying()
    }

    func requestPlayerList() {
        let np = NetworkPacket(type: .mprisRequest)
        np.setBool(true, forKey: "requestPlayerList")
        send(np)
    }

    func requestNowPlaying() {
        guard let selectedPlayer else { return }
        let np = NetworkPacket(type: .mprisRequest)
        np.setObject(selectedPlayer, forKey: "player")
        np.setBool(true, forKey: "requestNowPlaying")
        np.setBool(true, forKey: "requestVolume")
        send(np)
    }

    /// `action` is the name of an MPRIS method, like "PlayPause", "Next" or "Previous"
    func sendAction(_ action: String) {
        guard let selectedPlayer else { return }
        let np = NetworkPacket(type: .mprisRequest)
        np.setObject(selectedPlayer, forKey: "player")
        np.setObject(action, forKey: "action")
        send(np)
    }

    /// `position` is in milliseconds
    func seek(to position: Int) {
        guard let selectedPlayer else { return }
        nowPlaying.position = position
        nowPlaying.positionDate = Date()
        let np = NetworkPacket(type: .mprisRequest)
        np.setObject(selectedPlayer, forKey: "player")
        np.setInteger(position, forKey: "SetPosition")
        send(np)
    }

    /// `volume` is 0 to 100
    func setVolume(_ volume: Int) {
        guard let selectedPlayer else { return }
        nowPlaying.volume = volume
        let np = NetworkPacket(type: .mprisRequest)
        np.setObject(selectedPlayer, forKey: "player")
        np.setInteger(volume, forKey: "setVolume")
        send(np)
    }

    private func send(_ np: NetworkPacket) {
        controlDevice?.send(np, tag: Int(PACKET_TAG_MPRIS))
    }
}
