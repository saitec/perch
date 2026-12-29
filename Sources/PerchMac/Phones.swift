// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Lets your phones, browsers, glasses, Charms and ESP32s in: straight over your own
//  network, or through the meeting place when a site is set (Relay). With nobody added,
//  nothing listens and nothing calls out.

import AppKit
import Network
import PerchKit

package struct Phone: Codable, Identifiable, Equatable {
    /// The device's own number, picked by this Mac.
    package var id: String
    package var name: String
    package var key: Data
    var seen: Date
    /// Nil on the ones from before.
    var isCharm: Bool?, isGlasses: Bool?, isBoard: Bool?
    package var kind: Kind { isCharm == true ? .charm : isGlasses == true ? .glasses : isBoard == true ? .board : .phone }
}
/// What you can connect. A new one starts here.
public enum Kind: String, CaseIterable, Identifiable, Sendable {
    case phone = "Phone", glasses = "Glasses", charm = "Charm", board = "ESP32"
    public var id: String { rawValue }
}

@MainActor @Observable
public final class Phones {
    public static let shared = Phones(brain: .shared, file: URL.applicationSupportDirectory.appending(path: "Perch/phones.json"))

    package private(set) var all: [Phone] = []
    /// The code on screen right now. It works once, for ten minutes.
    public private(set) var invite: Invite?
    /// Whose turn it is. Glasses and a Charm show a code of their own, and this Mac waits for them to knock.
    public private(set) var expected = Kind.phone
    public var isExpecting: Bool { invite != nil && expected != .phone }
    package private(set) var trouble: String?
    public private(set) var online: Set<String> = []
    @ObservationIgnored private let brain: Brain
    @ObservationIgnored private let file: URL
    @ObservationIgnored private let door: UInt16
    @ObservationIgnored private var relay: Relay?
    /// The web app this Mac waits at.
    public private(set) var site: String?
    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var guests: [ObjectIdentifier: Guest] = [:]
    @ObservationIgnored private var closing: Task<Void, Never>?
    @ObservationIgnored private var pushing: Task<Void, Never>?
    @ObservationIgnored public private(set) var port: UInt16 = 0
    /// An ESP32 talks with this Mac's ears: yes starts, no sends it, nil forgets it. The notch does the listening.
    @ObservationIgnored package var listen: (Bool?) -> Void = { _ in }
    @ObservationIgnored package var hearing: () -> String? = { nil }
    @ObservationIgnored private weak var talker: Guest?
    @ObservationIgnored private var hushing: Task<Void, Never>?

    /// The web app's address: this build's, or your own with `defaults write studio.perch.mac web https://…`.
    public nonisolated static var site: String? {
        Invite.site(UserDefaults.standard.string(forKey: "web") ?? Bundle.main.object(forInfoDictionaryKey: "PerchWeb") as? String ?? "")
    }

    public init(brain: Brain, file: URL, door: UInt16 = Invite.port, site: String? = Phones.site) {
        (self.brain, self.file, self.door) = (brain, file, door)
        all = (try? JSONDecoder().decode([Phone].self, from: Data(contentsOf: file))) ?? []
        wait(at: site.flatMap(Invite.site))
    }
    private func wait(at site: String?) {
        relay?.stop()
        relay = site.map { Relay(site: $0, secret: Self.secret(beside: file)) }
        relay?.met = { [weak self] in self?.greet($0) }
        self.site = site
        knock()
    }
    /// Pages from elsewhere may only knock when there's a Charm to let in.
    private func knock() { relay?.isOpen = isExpecting && expected == .charm || all.contains { $0.isCharm == true } }
    /// Starts waiting at another web app, once that has answered as one.
    public func move(to words: String) async -> Bool {
        guard let site = Invite.site(words), let page = URL(string: site + "/manifest.webmanifest"),
              let (data, answer) = try? await URLSession.shared.data(for: URLRequest(url: page, timeoutInterval: 10)), (answer as? HTTPURLResponse)?.statusCode == 200,
              (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["name"] as? String == "Perch" else { return false }
        withdraw()
        wait(at: site)
        start()
        return true
    }
    /// What this Mac's room is made from. It stays the same, so everybody finds it again.
    private static func secret(beside file: URL) -> String {
        let place = file.deletingLastPathComponent().appending(path: "room")
        if let old = try? String(contentsOf: place, encoding: .utf8), !old.isEmpty { return old }
        let new = Invite.fresh(mac: "", port: 0, hosts: []).key.base64EncodedString()
        keep(Data(new.utf8), place)
        return new
    }
    private func save() { if let data = try? JSONEncoder().encode(all) { Self.keep(data, file) } }
    /// Made for the owner alone from the start: these hold keys.
    private static func keep(_ data: Data, _ file: URL) {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let fresh = file.appendingPathExtension("new")
        try? FileManager.default.removeItem(at: fresh)
        guard FileManager.default.createFile(atPath: fresh.path, contents: data, attributes: [.posixPermissions: 0o600]) else { return }
        rename(fresh.path, file.path)
    }

    var isWatched: Bool { !online.isEmpty }

    public func start() { start(port: door) }
    private func start(port wanted: UInt16) {
        guard !all.isEmpty || invite != nil else { return }
        relay?.start()
        if pushing == nil { pushing = Task { [weak self] in while !Task.isCancelled { self?.push(); try? await Task.sleep(for: .milliseconds(120)) } } }
        guard listener == nil else { return }
        let tcp = NWProtocolTCP.Options()
        (tcp.noDelay, tcp.enableKeepalive, tcp.keepaliveIdle) = (true, true, 20)
        let settings = NWParameters(tls: nil, tcp: tcp)
        settings.allowLocalEndpointReuse = true
        settings.includePeerToPeer = true
        guard let line = (try? NWListener(using: settings, on: NWEndpoint.Port(rawValue: wanted) ?? .any)) ?? (try? NWListener(using: settings)) else { return trouble = "Nothing can connect right now." }
        line.service = NWListener.Service(name: Host.current().localizedName ?? "Mac", type: Invite.service)
        line.stateUpdateHandler = { [weak self] state in MainActor.assumeIsolated { self?.changed(state, wanted) } }
        line.newConnectionHandler = { [weak self] line in MainActor.assumeIsolated { self?.greet(Cable(line)) } }
        line.start(queue: .main)
        listener = line
    }
    private func changed(_ state: NWListener.State, _ wanted: UInt16) {
        switch state {
        case .ready: (trouble, port) = (nil, listener?.port?.rawValue ?? wanted)
        case .failed:
            listener?.cancel()
            listener = nil
            // Something else has that door. Any other one works too, and the phone finds it by name.
            if wanted != 0 { start(port: 0) } else { trouble = "Nothing can connect right now." }
        default: break
        }
    }
    public func stop() {
        listener?.cancel()
        relay?.stop()
        pushing?.cancel()
        (listener, pushing) = (nil, nil)
        for guest in guests.values { guest.close() }
    }

    // MARK: Adding and removing

    /// With twelve signs somebody read off their glasses or a Charm, those are the one that's welcome.
    public func offer(_ kind: Kind = .phone, code: String? = nil) {
        closing?.cancel()
        expected = kind
        // Listen first, so the code can say which door.
        invite = .fresh(mac: Host.current().localizedName ?? "Mac", port: port == 0 ? Invite.port : port, hosts: Self.addresses, site: relay?.site, room: relay?.name)
        if kind == .board, invite?.site == nil { return withdraw() }
        if kind == .glasses || kind == .charm {
            invite = relay.flatMap { relay in Invite.code(code ?? "").flatMap { Invite.typed($0, mac: "Mac", port: Invite.port, hosts: [], site: relay.site, room: relay.name) } }
            guard invite != nil else { return withdraw() }
        }
        knock()
        start()
        closing = Task { [weak self] in
            // The door may have ended up with another number.
            for _ in 0..<20 where self?.port == 0 { try? await Task.sleep(for: .milliseconds(50)) }
            if let self, port != 0 { invite?.port = port }
            try? await Task.sleep(for: .seconds(600))
            if !Task.isCancelled { self?.withdraw() }
        }
    }
    /// The Charm's page, told where this Mac waits. Knowing the room opens nothing, and there's no key in it.
    package nonisolated static func page(_ blank: String, site: String, room: String, mac: String) -> String? {
        let empty = #"data-site="" data-room="" data-mac="""#
        let name = String(mac.filter { $0.isLetter || $0.isNumber || " -’".contains($0) }.prefix(40))
        guard blank.contains(empty), Invite.site(site) == site, room.count == 64, room.allSatisfy(\.isHexDigit) else { return nil }
        return blank.replacing(empty, with: #"data-site="\#(site)" data-room="\#(room)" data-mac="\#(name)""#, maxReplacements: 1)
    }
    /// What glasses look at to put Perch on their lens. There's no key in it either: they show a code, and you type it here.
    public nonisolated static func lens(site: String, room: String) -> String {
        "fb-viewapp://web_app_deep_link?appName=Perch&appUrl=" + "\(site)/glasses/?r=\(room)".addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "-._~")))!
    }
    /// The page that puts Perch on an ESP32. It gets the invitation behind the #, which browsers never send anywhere.
    package nonisolated static func setup(_ invite: Invite) -> URL? {
        guard let site = invite.site, let facts = invite.link.fragment(percentEncoded: true), let place = site.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return nil }
        return URL(string: "https://saitec.github.io/perch/esp32/#\(facts)&s=\(place)")
    }
    public var setup: URL? { expected == .board ? invite.flatMap(Self.setup) : nil }
    public var lens: String? { relay.map { Self.lens(site: $0.site, room: $0.name) } }
    /// Puts it beside Perch's own files, for somebody to hand to their Muse.
    public func page() -> URL? {
        guard let relay, let blank = Bundle.main.url(forResource: "Charm", withExtension: "html"), let text = try? String(contentsOf: blank, encoding: .utf8),
              let mine = Self.page(text, site: relay.site, room: relay.name, mac: Host.current().localizedName ?? "Mac") else { return nil }
        let place = file.deletingLastPathComponent().appending(path: "Perch for Muse Charm.html")
        do { try mine.write(to: place, atomically: true, encoding: .utf8) } catch { return nil }
        return place
    }
    public func withdraw() { closing?.cancel(); (invite, expected) = (nil, .phone); knock(); if all.isEmpty { stop() } }

    public func remove(_ id: String) {
        all.removeAll { $0.id == id }
        save()
        knock()
        for guest in guests.values where guest.device == id { guest.close() }
        if all.isEmpty, invite == nil { stop() }
    }

    /// Every way to reach this Mac: its name, home network, and Tailscale if it's there.
    static var addresses: [String] {
        var found: [String] = [], list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        for entry in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let one = entry?.pointee, let raw = one.ifa_addr, raw.pointee.sa_family == UInt8(AF_INET), one.ifa_flags & UInt32(IFF_LOOPBACK) == 0, one.ifa_flags & UInt32(IFF_UP) != 0 else { continue }
            var name = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(raw, socklen_t(raw.pointee.sa_len), &name, socklen_t(name.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let address = String(cString: name)
            if !address.hasPrefix("169.254."), !found.contains(address) { found.append(address) }
        }
        return Array(found.prefix(5))
    }

    // MARK: Guests

    private func greet(_ line: any Road) {
        // Strangers can't fill the room.
        guard guests.values.filter({ $0.device == nil }).count < 12 else { return line.close() }
        let guest = Guest(line, self)
        guests[ObjectIdentifier(guest)] = guest
        guest.start()
    }
    fileprivate func left(_ guest: Guest) {
        guests[ObjectIdentifier(guest)] = nil
        // Nobody's holding it any more. What was said so far isn't sent.
        if talker === guest { hush(nil) }
        if let device = guest.device, !guests.values.contains(where: { $0.device == device }) { online.remove(device) }
    }
    fileprivate func key(for device: String) -> Data? { all.first { $0.id == device }?.key ?? (invite?.device == device ? invite?.key : nil) }

    /// The line is sealed and the phone has said its name.
    fileprivate func came(_ guest: Guest, _ name: String) {
        guard let device = guest.device else { return }
        let name = String(name.filter { !$0.isNewline }.prefix(40))
        if let at = all.firstIndex(where: { $0.id == device }) { (all[at].name, all[at].seen) = (name, .now); save() } else if let invite, invite.device == device {
            // The key in the picture could have been photographed, so it's swapped for one nobody saw.
            let fresh = Invite.fresh(mac: "", port: 0, hosts: []).key
            guest.pending = Phone(id: device, name: name, key: fresh, seen: .now, isCharm: expected == .charm ? true : nil, isGlasses: expected == .glasses ? true : nil, isBoard: expected == .board ? true : nil)
            guest.send(.welcome(key: fresh))
            return
        } else { return guest.close() }
        enter(guest, name)
    }
    fileprivate func kept(_ guest: Guest) {
        // Only the first phone to finish gets in with a code.
        guard let phone = guest.pending, invite?.device == phone.id else { return guest.close() }
        guest.pending = nil
        all.append(phone)
        save()
        closing?.cancel()
        (invite, expected) = (nil, .phone)
        knock()
        // Nobody gets in quietly.
        brain.tell("Connect a device", "\(phone.name.words(3)) added\n\nNot you? Remove it in Settings, under Devices. That ends it at once.")
        enter(guest, phone.name)
    }
    private func enter(_ guest: Guest, _ name: String) {
        guest.isIn = true
        guest.isBoard = all.first { $0.id == guest.device }?.isBoard == true
        online.insert(guest.device ?? "")
        brain.refresh()
        guest.send(.state(news(guest)))
    }
    private func news(_ guest: Guest) -> MacState { guest.isBoard ? Self.brief(brain.full, hearing: talker === guest ? hearing() : nil) : brain.full }
    /// What an ESP32 gets: the one job and the one question that matter, short enough for its memory, and nothing else about this Mac.
    package nonisolated static func brief(_ full: MacState, hearing: String? = nil) -> MacState {
        var out = MacState()
        (out.name, out.hearing) = (String(full.name.prefix(40)), hearing.map { String($0.suffix(200)) })
        if let turn = full.turns.last(where: { $0.state == .working }) ?? full.turns.last {
            let answer = [String(turn.headline.prefix(60)), turn.more.map { String($0.prefix(240)) }].compactMap(\.self).joined(separator: "\n\n")
            out.turns = [Turn(id: turn.id, ask: "", step: turn.step.map { String($0.prefix(60)) }, answer: turn.state == .working ? "" : answer, state: turn.state)]
        }
        // Half a command is no command: then it only says to look at the Mac.
        out.cards = full.cards.prefix(1).map { $0.isSmall ? $0 : Card(id: $0.id, title: String($0.title.prefix(40)) + "…", detail: "", from: "") }
        return out
    }
    /// An ESP32 is one button, so that's all it may be. Anything else from it isn't ours.
    private func press(_ words: FromPhone, _ guest: Guest) {
        switch words {
        case .stop(let turn): brain.stop(turn)
        case .reply(let card, .no): brain.reply(card, .no)
        // Only a yes to the question it really has on its screen, whole.
        case .reply(let card, .yes): if let shown = guest.last?.cards.first, shown.id == card, shown.isSmall, brain.cards.contains(shown) { brain.reply(card, .yes) }
        case .listen(true): if talker == nil { talker = guest; listen(true); hushing = Task { [weak self] in try? await Task.sleep(for: .seconds(65)); if !Task.isCancelled { self?.hush(nil) } } }
        case .listen(false): if talker === guest { hush(false) }
        default: guest.close()
        }
    }
    private func hush(_ isSent: Bool?) { hushing?.cancel(); (talker, hushing) = (nil, nil); listen(isSent) }

    fileprivate func hear(_ words: FromPhone, _ guest: Guest) {
        switch words {
        case .hello(let name): if !guest.isIn, guest.pending == nil { came(guest, name) }
        case .kept: kept(guest)
        case _ where !guest.isIn: guest.close()
        case _ where guest.isBoard: press(words, guest)
        // Everybody else has ears of their own.
        case .listen: guest.close()
        case .ask(let text): brain.ask(String(text.prefix(4000)), fromPhone: true)
        case .stop(let turn): brain.stop(turn)
        case .fresh: brain.fresh()
        case .tidy(let turn, let what): Task { if let problem = await brain.tidy(turn, what) { guest.send(.trouble(problem)) } }
        case .act(let action): Task { if let problem = await brain.act(action) { guest.send(.trouble(problem)) } }
        case .reply(let card, let reply): brain.reply(card, reply)
        case .touch(let touch): attempt(guest) { try Hands.touch(touch) }
        case .type(let text): attempt(guest) { try Hands.type(String(text.prefix(4000))) }
        case .press(let key, let with): attempt(guest) { try Hands.press(key, with: with) }
        case .watch(let width): guest.watch(width)
        case .seen: guest.watcher?.seen()
        }
    }
    private func attempt(_ guest: Guest, _ work: () throws -> Void) { do { try work() } catch { guest.send(.trouble(error.localizedDescription)) } }

    /// Sends what changed, and only to those who are in.
    private func push() {
        guard isWatched else { return }
        for guest in guests.values where guest.isIn { let state = news(guest); if guest.last != state { guest.send(.state(state)) } }
    }
}

@MainActor
private final class Guest {
    private let line: any Road
    private weak var home: Phones?
    private var framer = Framer(limit: 2048), sealed: Line?
    private(set) var device: String?
    var isIn = false, isBoard = false, pending: Phone?, last: MacState?, watcher: Watcher?
    private var isClosed = false

    init(_ line: any Road, _ home: Phones) { (self.line, self.home) = (line, home) }

    func start() {
        line.got = { [weak self] in self?.got($0) }
        line.over = { [weak self] _ in self?.close() }
        line.start()
        // Six seconds to prove who you are.
        Task { [weak self] in try? await Task.sleep(for: .seconds(6)); if let self, !isIn { close() } }
    }
    func close() {
        guard !isClosed else { return }
        isClosed = true
        watcher?.stop()
        // A finger that was holding something down has gone.
        if isIn, !isBoard { Hands.hold(false) }
        line.close()
        home?.left(self)
    }
    private func got(_ data: Data) {
        do { framer.add(data); while !isClosed, let next = try framer.next() { try take(next) } } catch { close() }
    }
    private func take(_ data: Data) throws {
        if sealed == nil {
            let hello = try JSONDecoder().decode(Hello.self, from: data)
            guard let key = home?.key(for: hello.device) else { throw Trouble.refused }
            let (answer, made) = try Handshake.answer(hello, key: key)
            (sealed, device) = (made, hello.device)
            framer.limit = 256 << 10
            line.send(Framer.frame(try JSONEncoder().encode(answer)))
            return
        }
        // One message that doesn't open ends the line.
        guard let clear = try sealed?.open(data), case .words(let body)? = Parcel(clear) else { throw Trouble.broken }
        home?.hear(try JSONDecoder().decode(FromPhone.self, from: body), self)
    }
    func send(_ words: FromMac) {
        if case .state(let state) = words { last = state }
        if let body = try? JSONEncoder().encode(words) { send(.words(body)) }
    }
    private func send(_ parcel: Parcel) {
        guard !isClosed, let data = try? sealed?.seal(parcel.data) else { return }
        line.send(Framer.frame(data))
    }
    func watch(_ width: Int?) {
        watcher?.stop()
        watcher = nil
        guard let width else { return }
        let new = Watcher(send: { [weak self] data in Task { @MainActor in self?.send(.screen(data)) } }, ended: { [weak self] words in Task { @MainActor in self?.send(.trouble(words)) } })
        watcher = new
        Task { do { try await new.start(width: width); if watcher !== new { new.stop() } } catch { send(.trouble(error.localizedDescription)) } }
    }
}
