// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The phone's end of the line. It tries every way to the Mac at once, takes
//  the first one that proves it's the right Mac, and picks up again by itself.

import Foundation
import ImageIO
import Network
import PerchKit
import SwiftUI

/// The Mac this phone belongs to.
public struct Home: Codable, Equatable, Sendable {
    public var device: String, key: Data, name: String, port: UInt16, hosts: [String]
    /// The key from the picture, until the Mac has shown that it uses the new one.
    var old: Data?
    public init(_ invite: Invite) { (device, key, name, port, hosts) = (invite.device, invite.key, invite.mac, invite.port, invite.hosts) }
}

/// Where the key lives. On a phone that's the keychain.
public struct Vault: Sendable {
    public var load: @Sendable () -> Home?, save: @Sendable (Home?) -> Bool
    public init(load: @escaping @Sendable () -> Home?, save: @escaping @Sendable (Home?) -> Bool) { (self.load, self.save) = (load, save) }

    #if os(iOS)
        public static let keychain = Vault(load: {
            var found: AnyObject?
            guard SecItemCopyMatching(place.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
            return try? JSONDecoder().decode(Home.self, from: data)
        }, save: { home in
            guard let home else { let gone = SecItemDelete(place as CFDictionary); return gone == errSecSuccess || gone == errSecItemNotFound }
            guard let data = try? JSONEncoder().encode(home) else { return false }
            // Never leaves this phone, not even in a backup.
            let fields: [CFString: Any] = [kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
            let changed = SecItemUpdate(place as CFDictionary, fields as CFDictionary)
            return changed == errSecSuccess || (changed == errSecItemNotFound && SecItemAdd(place.merging(fields) { $1 } as CFDictionary, nil) == errSecSuccess)
        })
        private static var place: [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: "perch", kSecAttrAccount: "mac"] }
    #endif
}

@MainActor @Observable
public final class Link {
    public enum Status: Equatable { case none, looking, on, away, refused }
    public private(set) var home: Home?
    public private(set) var status = Status.none
    public internal(set) var state = MacState()
    public internal(set) var screen: CGImage?
    public var trouble: String?
    @ObservationIgnored private let vault: Vault
    @ObservationIgnored private let name: String
    @ObservationIgnored private var isWanted = false
    @ObservationIgnored private var isShow = false
    @ObservationIgnored private var tries: [Attempt] = []
    @ObservationIgnored private var line: Attempt?
    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var refusals = 0
    @ObservationIgnored private var dialing: [String: Action] = [:]
    @ObservationIgnored private var dialer: Task<Void, Never>?

    public init(vault: Vault, name: String) {
        (self.vault, self.name) = (vault, name)
        home = vault.load()
    }
    /// For pictures and previews: looks connected, talks to nobody.
    public init(showing state: MacState, screen: CGImage? = nil) {
        (vault, name, self.state, self.screen) = (Vault(load: { nil }, save: { _ in true }), "", state, screen)
        home = Home(.fresh(mac: state.name, port: 0, hosts: []))
        (status, isShow) = (.on, true)
    }

    // MARK: Pairing

    public func pair(_ invite: Invite) {
        let new = Home(invite)
        guard vault.save(new) else { return trouble = "This phone couldn't store the key." }
        stop()
        (home, state) = (new, MacState())
        start()
    }
    public func forget() {
        stop()
        guard vault.save(nil) else { return trouble = "This phone couldn't delete the key." }
        (home, state, screen, status) = (nil, MacState(), nil, .none)
    }

    // MARK: Staying connected

    public func start() {
        guard home != nil, !isWanted, !isShow else { return }
        (isWanted, refusals) = (true, 0)
        loop = Task { [weak self] in
            var wait = 1.0
            while !Task.isCancelled, let self, isWanted {
                if line == nil {
                    if status != .refused { status = status == .away ? .away : .looking }
                    attempt()
                    // Long enough for a slow network, then everything starts over.
                    for _ in 0..<50 where line == nil && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
                    if line != nil { wait = 1 } else {
                        drop()
                        guard !Task.isCancelled else { return }
                        // Somebody was there and said no, every time: this phone was removed on the Mac.
                        status = refusals >= 4 ? .refused : .away
                        try? await Task.sleep(for: .seconds(wait))
                        wait = min(wait * 1.6, 8)
                    }
                } else { try? await Task.sleep(for: .milliseconds(200)) }
            }
        }
    }
    public func stop() {
        guard !isShow else { return }
        isWanted = false
        loop?.cancel()
        drop()
        line?.close()
        line = nil
        if status == .on || status == .looking { status = .away }
    }
    private func drop() { browser?.cancel(); browser = nil; for one in tries { one.close() }; tries = [] }

    private func attempt() {
        guard let home else { return }
        drop()
        for host in home.hosts { if let port = NWEndpoint.Port(rawValue: home.port) { reach(.hostPort(host: .init(host), port: port)) } }
        let near = NWParameters()
        near.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjour(type: Invite.service, domain: nil), using: near)
        browser.browseResultsChangedHandler = { [weak self] found, _ in MainActor.assumeIsolated { for one in found.prefix(4) { self?.reach(one.endpoint) } } }
        browser.start(queue: .main)
        self.browser = browser
    }
    private func reach(_ place: NWEndpoint) {
        guard let home, line == nil, !tries.contains(where: { $0.place == place }) else { return }
        for key in [home.key, home.old].compactMap({ $0 }) {
            let one = Attempt(place, device: home.device, key: key)
            tries.append(one)
            one.ready = { [weak self] one in self?.won(one) }
            one.heard = { [weak self] parcel, one in if self?.line === one { self?.hear(parcel) } }
            one.ended = { [weak self] one in self?.lost(one) }
            one.start()
        }
    }
    private func won(_ one: Attempt) {
        guard line == nil else { return one.close() }
        line = one
        tries.removeAll { $0 === one }
        drop()
        refusals = 0
        send(.hello(name: name))
    }
    private func lost(_ one: Attempt) {
        if one.wasRefused { refusals += 1 }
        tries.removeAll { $0 === one }
        guard line === one else { return }
        line = nil
        if isWanted { status = .looking }
    }

    // MARK: Talking

    public func send(_ words: FromPhone) { if let body = try? JSONEncoder().encode(words) { line?.send(.words(body)) } }

    private func hear(_ parcel: Parcel) {
        switch parcel {
        case .words(let body):
            guard let words = try? JSONDecoder().decode(FromMac.self, from: body) else { return }
            switch words {
            case .welcome(let key):
                guard var new = home, key.count == 32 else { return }
                (new.old, new.key) = (new.key, key)
                // Only say it's kept when it really is.
                guard vault.save(new) else { return trouble = "This phone couldn't store the key." }
                home = new
                send(.kept)
            case .state(let new):
                (state, status) = (new, .on)
                if home?.old != nil || home?.name != new.name { home?.old = nil; home?.name = new.name; if let home { _ = vault.save(home) } }
            case .trouble(let words): trouble = words
            }
        case .screen(let picture):
            if let source = CGImageSourceCreateWithData(picture as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) { screen = image }
            send(.seen)
        }
    }

    public func act(_ action: Action) { send(.act(action)) }
    /// For sliders: shows the new value at once and sends only the latest, a few times a second.
    public func dial(_ action: Action) {
        switch action {
        case .volume(.to(let level)): (state.volume, state.muted) = (level, false); dialing["volume"] = action
        case .brightness(.to(let level)): state.brightness = level; dialing["brightness"] = action
        default: return act(action)
        }
        guard dialer == nil else { return }
        dialer = Task { [weak self] in
            while let self, !dialing.isEmpty { for one in dialing.values { act(one) }; dialing = [:]; try? await Task.sleep(for: .milliseconds(60)) }
            self?.dialer = nil
        }
    }

    /// One question and its answer, for Siri and Shortcuts.
    public func answer(_ words: String) async -> String {
        guard home != nil else { return "Connect this phone to your Mac first." }
        start()
        for _ in 0..<80 where status != .on { try? await Task.sleep(for: .milliseconds(100)) }
        guard status == .on else { return "Your Mac isn't answering." }
        let before = Set(state.turns.map(\.id))
        send(.ask(words))
        for _ in 0..<220 {
            try? await Task.sleep(for: .milliseconds(100))
            if !state.cards.isEmpty { return "It needs a yes. Open Perch to answer." }
            if let turn = state.turns.last(where: { !before.contains($0.id) }), turn.state != .working { return turn.answer.isEmpty ? "Done." : turn.answer }
        }
        return "It's still working on it."
    }
}

/// One way to the Mac, from knocking to talking.
@MainActor
private final class Attempt {
    let place: NWEndpoint
    private let line: NWConnection, hand: Handshake.Phone
    private var framer = Framer(limit: 2048), sealed: Line?, isClosed = false, said = false
    private(set) var wasRefused = false
    var ready: (Attempt) -> Void = { _ in }, heard: (Parcel, Attempt) -> Void = { _, _ in }, ended: (Attempt) -> Void = { _ in }

    init(_ place: NWEndpoint, device: String, key: Data) {
        let tcp = NWProtocolTCP.Options()
        (tcp.noDelay, tcp.enableKeepalive, tcp.keepaliveIdle, tcp.keepaliveInterval, tcp.keepaliveCount, tcp.connectionTimeout) = (true, true, 5, 3, 3, 5)
        let settings = NWParameters(tls: nil, tcp: tcp)
        settings.includePeerToPeer = true
        (self.place, line, hand) = (place, NWConnection(to: place, using: settings), .init(device: device, key: key))
    }
    func start() {
        line.stateUpdateHandler = { [weak self] state in MainActor.assumeIsolated { self?.changed(state) } }
        line.start(queue: .main)
    }
    private func changed(_ state: NWConnection.State) {
        switch state {
        case .ready:
            guard !said, let hello = try? JSONEncoder().encode(hand.hello) else { return }
            said = true
            line.send(content: Framer.frame(hello), completion: .idempotent)
            read()
        case .failed, .cancelled: close()
        default: break
        }
    }
    private func read() {
        line.receive(minimumIncompleteLength: 1, maximumLength: 256 << 10) { [weak self] data, _, isOver, error in
            let isOver = isOver || error != nil
            MainActor.assumeIsolated { self?.got(data, isOver) }
        }
    }
    private func got(_ data: Data?, _ isOver: Bool) {
        guard !isClosed else { return }
        do { if let data { framer.add(data); while !isClosed, let next = try framer.next() { try take(next) } } } catch { return close() }
        guard isOver else { return read() }
        wasRefused = sealed == nil
        close()
    }
    private func take(_ data: Data) throws {
        if sealed == nil {
            sealed = try hand.finish(JSONDecoder().decode(Hello.self, from: data))
            framer.limit = 16 << 20
            return ready(self)
        }
        guard let clear = try sealed?.open(data), let parcel = Parcel(clear) else { throw Trouble.broken }
        heard(parcel, self)
    }
    func send(_ parcel: Parcel) {
        guard !isClosed, let data = try? sealed?.seal(parcel.data) else { return }
        line.send(content: Framer.frame(data), completion: .contentProcessed { [weak self] error in if error != nil { MainActor.assumeIsolated { self?.close() } } })
    }
    func close() {
        guard !isClosed else { return }
        isClosed = true
        line.cancel()
        ended(self)
    }
}
