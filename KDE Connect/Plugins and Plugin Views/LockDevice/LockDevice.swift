/*
 * SPDX-FileCopyrightText: 2026 LaskyWolf
 *
 * SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL
 */

import SwiftUI

/// Locks and unlocks the screen of the remote device, like the desktop's lockdevice plugin.
@objc class LockDevice: NSObject, ObservablePlugin {
    @objc weak var controlDevice: Device?
    /// nil until the remote device has reported its state
    @Published var isLocked: Bool?
    private let logger = Logger()

    @objc init(controlDevice: Device) {
        self.controlDevice = controlDevice
    }

    @objc func connected() {
        requestState()
    }

    @objc func onDevicePacketReceived(np: NetworkPacket) {
        // The desktop also sends .lockRequest packets to ask about this device, which can't be locked
        guard np.type == .lock else { return }
        if np.bodyHasKey("isLocked") {
            let locked = np.bool(forKey: "isLocked")
            DispatchQueue.main.async { [weak self] in
                self?.isLocked = locked
            }
        }
        if np.bodyHasKey("lockResult") && !np.bool(forKey: "lockResult") {
            logger.error("Remote device failed to lock")
        }
    }

    func requestState() {
        let np = NetworkPacket(type: .lockRequest)
        np.setBool(true, forKey: "requestLocked")
        controlDevice?.send(np, tag: Int(PACKET_TAG_NORMAL))
    }

    func setLocked(_ locked: Bool) {
        let np = NetworkPacket(type: .lockRequest)
        np.setBool(locked, forKey: "setLocked")
        controlDevice?.send(np, tag: Int(PACKET_TAG_NORMAL))
    }
}
