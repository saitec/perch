// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Waits in the Mac's own room at the meeting place (Web/relay.js), so a
//  browser or a phone far away finds it. Everyone who comes in shares one
//  line. Each message starts with who it's about and what it is.

import CryptoKit
import Foundation
import PerchKit

@MainActor
final class Relay {
    /// Everybody may know the room's name. Only this Mac knows the secret it's made from.
    let site: String, name: String
    private let secret: String
    var met: (any Road) -> Void = { _ in }
    /// A Muse Charm's page lives at Meta. The meeting place only lets such a page knock while this is on.
    var isOpen = false { didSet { if isOpen != oldValue { say() } } }
    private func say() { post(0, 3, Data([isOpen ? 1 : 0])) }
    private var socket: Socket?, waiting: Task<Void, Never>?, guests: [UInt32: Visitor] = [:]

    init(site: String, secret: String) {
        (self.site, self.secret) = (site, secret)
        name = SHA256.hash(data: Data(secret.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func start() { if socket == nil, waiting == nil { call(after: 1) } }
    func stop() {
        waiting?.cancel()
        socket?.close()
        (waiting, socket) = (nil, nil)
        leave()
    }
    private func leave() { let all = guests.values; guests = [:]; for one in all { one.over(false) } }

    private func call(after wait: Double) {
        guard let room = Socket.room(name, at: site) else { return }
        let line = Socket(room, secret: secret), since = Date.now
        socket = line
        line.got = { [weak self] in self?.hear($0) }
        line.over = { [weak self] _ in
            guard let self else { return }
            socket = nil
            leave()
            // Right away after a long call, then slower and slower.
            let next = Date.now.timeIntervalSince(since) > 30 ? 1 : min(wait * 2, 60)
            waiting = Task { try? await Task.sleep(for: .seconds(next)); if !Task.isCancelled { self.waiting = nil; self.call(after: next) } }
        }
        line.start()
        if isOpen { say() }
    }
    private func hear(_ data: Data) {
        guard data.count >= 5 else { return }
        let who = data.prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        switch data[data.startIndex + 4] {
        case 0:
            let guest = Visitor(who, self)
            guests[who] = guest
            met(guest)
        case 1: guests[who]?.got(Data(data.dropFirst(5)))
        case 2: guests.removeValue(forKey: who)?.over(true)
        default: break
        }
    }
    fileprivate func post(_ who: UInt32, _ kind: UInt8, _ body: Data = Data()) { socket?.send(withUnsafeBytes(of: who.bigEndian) { Data($0) } + [kind] + body) }
    fileprivate func gone(_ who: UInt32) { if guests.removeValue(forKey: who) != nil { post(who, 2) } }
}

/// One of them, as if they had a line of their own.
@MainActor
private final class Visitor: Road {
    var opened: () -> Void = {}, got: (Data) -> Void = { _ in }, over: (Bool) -> Void = { _ in }
    private let who: UInt32
    private weak var relay: Relay?
    init(_ who: UInt32, _ relay: Relay) { (self.who, self.relay) = (who, relay) }
    func start() { opened() }
    func send(_ data: Data) { relay?.post(who, 1, data) }
    func close() { relay?.gone(who) }
}
