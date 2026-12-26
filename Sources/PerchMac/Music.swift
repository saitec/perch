// SPDX-License-Identifier: GPL-3.0-or-later
//
//  What's playing in Spotify or Apple Music. Both tell the whole Mac when a
//  song starts or stops, so Perch only has to listen. The buttons press the
//  keyboard's own media keys, so they work for any player.

import AppKit
import PerchKit

@MainActor @Observable
final class Music {
    static let shared = Music()
    enum Key: Int { case playPause = 16, next = 17, previous = 18 }

    private(set) var now: Playing?
    /// The player's own icon.
    private(set) var icon: NSImage?
    @ObservationIgnored private var ears: [NSObjectProtocol] = []

    func start() {
        guard ears.isEmpty else { return }
        for (news, id) in [("com.spotify.client.PlaybackStateChanged", "com.spotify.client"), ("com.apple.Music.playerInfo", "com.apple.Music")] {
            ears.append(DistributedNotificationCenter.default().addObserver(forName: .init(news), object: nil, queue: .main) { note in
                let facts = note.userInfo ?? [:]
                let title = facts["Name"] as? String ?? "", artist = facts["Artist"] as? String ?? "", state = facts["Player State"] as? String ?? ""
                MainActor.assumeIsolated { Music.shared.heard(title, artist, state, id) }
            })
        }
        ears.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { note in
            let name = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleURL?.deletingPathExtension().lastPathComponent
            MainActor.assumeIsolated { if let name, name == Music.shared.now?.app { Music.shared.now = nil } }
        })
    }

    private func heard(_ title: String, _ artist: String, _ state: String, _ id: String) {
        guard !title.isEmpty, state != "Stopped" else { return now = nil }
        // A paused player doesn't take over from one that's playing.
        let place = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id), app = place?.deletingPathExtension().lastPathComponent ?? ""
        if state != "Playing", let now, now.isPlaying, now.app != app { return }
        now = Playing(title: title, artist: artist, app: app, isPlaying: state == "Playing")
        icon = place.map { NSWorkspace.shared.icon(forFile: $0.path) }
    }

    func press(_ key: Key) throws {
        guard Hands.isAllowed else { Hands.ask(); throw Oops("Perch needs Accessibility for the media keys. It's in Settings, under Privacy & Security.") }
        for down in [true, false] {
            let state = down ? 0xA : 0xB
            let event = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)), timestamp: 0, windowNumber: 0, context: nil,
                                           subtype: 8, data1: key.rawValue << 16 | state << 8, data2: -1)
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
    /// The key flips between the two, so only press it when that helps.
    func play(_ wanted: Bool) throws { if now?.isPlaying != wanted { try press(.playPause) } }
}

/// Cuts what a program prints into lines, away from the main thread.
enum Lines {
    static func read(_ file: FileHandle, _ take: @escaping @Sendable (Data) -> Void) {
        final class Rest: @unchecked Sendable { var data = Data() }
        let rest = Rest()
        file.readabilityHandler = { file in
            let more = file.availableData
            if more.isEmpty { file.readabilityHandler = nil; if !rest.data.isEmpty { take(rest.data) }; return }
            rest.data.append(more)
            while let end = rest.data.firstIndex(of: 10) {
                let line = Data(rest.data[rest.data.startIndex..<end])
                rest.data = Data(rest.data[(end + 1)...])
                if !line.isEmpty { take(line) }
            }
        }
    }
}
