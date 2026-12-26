// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The middle of everything. The island and every phone show what's in here,
//  and whatever they want done comes through here.

import AppKit
import PerchKit
import SwiftUI

@MainActor @Observable
public final class Brain {
    public static let shared = Brain()

    public package(set) var turns: [Turn] = []
    public package(set) var cards: [Card] = []
    public package(set) var sessions: [Session] = []
    /// The dials, read again whenever somebody can see them.
    public package(set) var state = MacState()
    /// A short word about something that just happened, like a phone connecting.
    public package(set) var notice: String?

    @ObservationIgnored let claude = Claude()
    @ObservationIgnored private var answers: [UUID: (Reply) -> Void] = [:]
    @ObservationIgnored private var working: Task<Void, Never>?
    /// What was already allowed during this one request.
    @ObservationIgnored private var allowed: Set<String> = []
    @ObservationIgnored private var view = CGSize.zero
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var forgetting: Task<Void, Never>?

    public init() { claude.tell = { [weak self] in self?.hear($0) } }

    public var current: Turn? { turns.last }
    public var isWorking: Bool { turns.last?.state == .working }

    // MARK: Asking

    public func ask(_ words: String, fromPhone: Bool = false) {
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        if isWorking { stop() }
        allowed = []
        turns.append(Turn(ask: words, step: "Thinking", fromPhone: fromPhone))
        if turns.count > 30 { turns.removeFirst(turns.count - 30) }
        switch Sentence.read(words, app: Apps.name) {
        case .answer(let answer): end(.done, answer)
        case .ask(let query): end(.done, answer(query))
        case .act(let actions):
            change { $0.step = "On it" }
            let mine = turns.last?.id
            working = Task {
                do {
                    let said = try await carryOut(actions)
                    if turns.last?.id == mine, isWorking { end(.done, said) }
                } catch { if turns.last?.id == mine, isWorking { end(.failed, error.localizedDescription) } }
            }
        case nil: claude.ask(words)
        }
    }
    public func stop() {
        guard isWorking else { return }
        working?.cancel()
        claude.stop()
        for card in cards where card.from == "Claude" { reply(card.id, .no) }
        end(.stopped, turns.last?.answer ?? "")
    }
    /// Starts over with nothing remembered.
    public func fresh() { stop(); claude.forget(); turns = [] }

    /// One action from a button. What went wrong comes back, so the button can say it.
    @discardableResult
    public func act(_ action: Action) async -> String? {
        do { _ = try await carryOut([action]); refresh(); return nil } catch { refresh(); return error.localizedDescription }
    }

    func carryOut(_ actions: [Action]) async throws -> String {
        var said: [String] = []
        for action in actions {
            try Task.checkCancellation()
            if action.needsYes { guard await wants("Empty the Trash?", "Everything in it is gone for good.") != .no else { throw Oops("Left as it was.") } }
            said.append(try await Hands.run(action))
        }
        refresh()
        return said.joined(separator: " ")
    }

    private func answer(_ query: Query) -> String {
        switch query {
        case .time: return "It's \(Date.now.formatted(date: .omitted, time: .shortened))."
        case .date: return "It's \(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))."
        case .battery: return Dials.battery.map { "\($0.percent)%\($0.charging ? ", plugged in" : "")." } ?? "This Mac has no battery."
        case .playing: return Music.shared.now.map { "\($0.title)\($0.artist.isEmpty ? "" : " by \($0.artist)")." } ?? "Nothing is playing in Spotify or Music."
        }
    }

    private func change(_ edit: (inout Turn) -> Void) { if !turns.isEmpty { edit(&turns[turns.count - 1]) } }
    private func end(_ state: Turn.State, _ answer: String) { change { ($0.state, $0.answer, $0.step) = (state, answer, nil) }; allowed = [] }

    private func hear(_ news: Claude.News) {
        guard isWorking else { return }
        switch news {
        case .step(let words): change { $0.step = words; $0.answer = "" }
        case .text(let words): change { $0.answer = words }
        case .done(let words): end(.done, words)
        case .failed(let words): end(.failed, words.contains("/login") ? "Claude Code isn't signed in on this Mac. Open Terminal, type claude, and sign in once. Then ask again." : words)
        }
    }

    // MARK: Asking you

    public func reply(_ id: UUID, _ reply: Reply) {
        cards.removeAll { $0.id == id }
        answers.removeValue(forKey: id)?(reply)
    }
    private func show(_ card: Card, _ answer: @escaping (Reply) -> Void) { answers[card.id] = answer; cards.append(card) }
    package func wants(_ title: String, _ detail: String, from: String = "Claude", always: Bool = false) async -> Reply {
        await withCheckedContinuation { done in show(Card(title: title, detail: detail, from: from, offersAlways: always)) { done.resume(returning: $0) } }
    }
    /// Asks once for each kind of thing during one request.
    private func mayI(_ key: String, _ title: String, _ detail: String) async throws {
        if allowed.contains(key) { return }
        guard await wants(title, detail) != .no else { throw Oops("The user said no. Don't try another way.") }
        allowed.insert(key)
    }

    // MARK: What comes through the door

    /// A hook of Claude Code, a tool of our own Claude, or the `perch` command.
    func knock(_ words: [String: Any], _ caller: Door.Caller) {
        if words["hook_event_name"] is String { return hook(words, caller) }
        switch words["perch"] as? String {
        case "tool":
            Task {
                var out: [String: Any] = [:]
                do {
                    // Tools only work while somebody's request is running, so another program can't borrow Perch's hands.
                    guard isWorking else { throw Oops("Nobody asked Perch for anything.") }
                    let (text, picture) = try await use(words["name"] as? String ?? "", words["input"] as? [String: Any] ?? [:])
                    out["text"] = text
                    out["picture"] = picture?.base64EncodedString()
                } catch { out = ["text": error.localizedDescription, "failed": true] }
                caller.answer((try? JSONSerialization.data(withJSONObject: out)) ?? Data())
            }
        case "ask":
            ask(words["text"] as? String ?? "")
            let id = current?.id
            Task {
                while let turn = turns.first(where: { $0.id == id }), turn.state == .working, !caller.isGone { try? await Task.sleep(for: .milliseconds(80)) }
                let turn = turns.first { $0.id == id }
                caller.answer((try? JSONSerialization.data(withJSONObject: ["text": turn?.answer ?? "", "failed": turn?.state != .done])) ?? Data())
            }
        default: caller.answer()
        }
    }

    func use(_ name: String, _ input: [String: Any]) async throws -> (String, Data?) {
        let text = { (key: String) in input[key] as? String ?? "" }
        let number = { (key: String) in (input[key] as? NSNumber)?.doubleValue }
        func spot() throws -> CGPoint {
            guard let x = number("x"), let y = number("y"), view.width > 0 else { throw Oops("Use `look` first, then give x and y from that picture.") }
            let screen = CGDisplayBounds(CGMainDisplayID())
            return CGPoint(x: screen.minX + x / view.width * screen.width, y: screen.minY + y / view.height * screen.height)
        }
        func hands() async throws {
            guard Hands.isAllowed else { Hands.ask(); throw Oops("Perch has no Accessibility permission yet. Tell the user to turn it on in System Settings.") }
            try await mayI("hands", "Use your mouse and keyboard?", current?.ask ?? "")
        }
        switch name {
        case "do":
            let sentence = text("sentence")
            // A file can be a program in disguise. The person decides.
            if let link = Self.track(sentence) { return (try await Hands.run(.open(link)), nil) }
            if ["/", "~"].contains(where: { sentence.lowercased().hasPrefix("open " + $0) }) {
                let path = String(sentence.dropFirst(5))
                if ["app", "terminal", "command", "tool", "workflow", "scpt", "pkg", "mpkg", "jar"].contains((path as NSString).pathExtension.lowercased()) { try await mayI(path, "Open this?", path) }
                return (try await Hands.run(.open(path)), nil)
            }
            switch Sentence.read(sentence, app: Apps.name) {
            case .act(let actions): return (try await carryOut(actions), nil)
            case .answer(let answer): return (answer, nil)
            case .ask(let query): return (answer(query), nil)
            case nil: throw Oops("Not one of the simple sentences. Try another tool.")
            }
        case "arrange":
            let places = (input["windows"] as? [[String: Any]] ?? []).compactMap { one -> Placement? in
                guard let spot = (one["spot"] as? String).flatMap(Spot.init) else { return nil }
                return Placement(app: (one["app"] as? String).map { Apps.name($0) ?? $0 }, spot: spot, display: (one["display"] as? String).flatMap(Display.init))
            }
            guard !places.isEmpty else { throw Oops("Say which app goes to which spot.") }
            return (try await Hands.run(.place(places)), nil)
        case "windows": return (Hands.windows(), nil)
        case "look":
            let picture = try await Eyes.look(width: 1400)
            view = CGSize(width: picture.width, height: picture.height)
            return ("The main screen, \(picture.width)×\(picture.height). In front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "nothing").", Eyes.jpeg(picture, 0.7))
        case "click": try await hands(); Hands.click(right: input["right"] as? Bool ?? false, count: Int(number("count") ?? 1), at: try spot()); try await Task.sleep(for: .milliseconds(250)); return ("Clicked.", nil)
        case "type": try await hands(); try Hands.type(text("text")); return ("Typed.", nil)
        case "press": try await hands(); try Hands.press(text("key"), with: input["with"] as? [String] ?? []); return ("Pressed.", nil)
        case "scroll": try await hands(); Hands.move(to: try spot()); Hands.scroll(dx: 0, dy: -(number("down") ?? 300)); return ("Scrolled.", nil)
        case "point": Pointer.shared.show(at: try spot(), text("label")); return ("They can see it.", nil)
        case "ask": return (await wants(text("question"), text("detail")) == .no ? "They said no. Stop here." : "They said yes.", nil)
        case "permission":
            let tool = text("tool_name"), asked = input["input"] as? [String: Any] ?? [:]
            // One yes covers a website for the rest of the request. Commands are asked for one by one.
            let key = tool == "WebFetch" ? (asked["url"] as? String).flatMap { URL(string: $0)?.host() } : nil
            let yes = key.map { allowed.contains($0) } == true ? true : await wants(Hooks.title(tool), Hooks.detail(asked)) != .no
            if yes, let key { allowed.insert(key) }
            let out: [String: Any] = yes ? ["behavior": "allow", "updatedInput": asked] : ["behavior": "deny", "message": "The user said no. Don't try another way."]
            return (String(data: try JSONSerialization.data(withJSONObject: out), encoding: .utf8) ?? "", nil)
        default: throw Oops("There's no tool called \(name).")
        }
    }
    /// A track link opens in Spotify itself, which starts it.
    static func track(_ sentence: String) -> String? {
        guard let match = sentence.firstMatch(of: #/open\.spotify\.com/(?:intl-[a-z]+/)?(track|album|playlist|artist)/([A-Za-z0-9]+)/#), Apps.url("spotify") != nil else { return nil }
        return "spotify:\(match.1):\(match.2)"
    }

    // MARK: Claude Code in the terminals

    private func hook(_ words: [String: Any], _ caller: Door.Caller) {
        guard let id = words["session_id"] as? String, let event = words["hook_event_name"] as? String else { return caller.answer() }
        let folder = ((words["cwd"] as? String ?? "") as NSString).lastPathComponent
        func note(_ state: Session.State, _ last: String? = nil) {
            var session = sessions.first { $0.id == id } ?? Session(id: id, folder: folder)
            (session.state, session.seen) = (state, .now)
            if let last { session.last = String(last.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160)) }
            sessions.removeAll { $0.id == id }
            sessions.insert(session, at: 0)
            if sessions.count > 12 { sessions.removeLast() }
        }
        switch event {
        case "SessionStart": note(.idle)
        case "SessionEnd": sessions.removeAll { $0.id == id }
        case "UserPromptSubmit": note(.working, words["prompt"] as? String)
        case "PostToolUse": note(.working)
        case "Stop": note(.done, words["last_assistant_message"] as? String)
        case "Notification": if ["permission_prompt", "elicitation_dialog"].contains(words["notification_type"] as? String) { note(.waiting) }
        case "PermissionRequest":
            let tool = words["tool_name"] as? String ?? "Tool"
            note(.waiting)
            // A question with choices belongs in the terminal, where the choices are.
            if tool == "AskUserQuestion" { break }
            let offered = (words["permission_suggestions"] as? [Any]).flatMap { $0.isEmpty ? nil : $0 }
            let card = Card(title: Hooks.title(tool), detail: Hooks.detail(words["tool_input"] as? [String: Any] ?? [:]), from: folder, offersAlways: offered != nil)
            show(card) { [weak self] reply in
                caller.answer(Hooks.answer(reply, suggestions: offered))
                if let self, let at = sessions.firstIndex(where: { $0.id == id }) { sessions[at].state = .working }
            }
            // Answered in the terminal instead? Then the hook is gone, and so is the card.
            Task {
                while cards.contains(where: { $0.id == card.id }) {
                    if caller.isGone { cards.removeAll { $0.id == card.id }; answers[card.id] = nil; caller.answer(); break }
                    try? await Task.sleep(for: .milliseconds(400))
                }
            }
            return
        default: break
        }
        caller.answer()
    }

    // MARK: Reading the dials

    /// Reads every second while somebody is looking, and not at all otherwise.
    public func watch(_ isSeen: @escaping @MainActor () -> Bool) {
        reading?.cancel()
        reading = Task { while !Task.isCancelled { if isSeen() { refresh() }; try? await Task.sleep(for: .seconds(1)) } }
    }
    public func refresh() {
        var next = MacState()
        next.name = Host.current().localizedName ?? "Mac"
        (next.battery, next.charging) = (Dials.battery?.percent, Dials.battery?.charging ?? false)
        // Below zero means this speaker keeps its own volume, like a television.
        (next.volume, next.muted, next.brightness) = (Dials.volume ?? -1, Dials.muted, Dials.brightness)
        (next.dark, next.awake, next.playing) = (Dials.dark, Dials.awake, Music.shared.now)
        (next.apps, next.timerEnds) = (Apps.open, Clock.shared.ends)
        (next.canTouch, next.canSee) = (Hands.isAllowed, Eyes.isAllowed)
        if next != state { state = next }
    }
    /// Everything a phone shows.
    public var full: MacState {
        var all = state
        (all.turns, all.cards, all.sessions) = (Array(turns.suffix(12)), cards, sessions)
        return all
    }

    package func say(_ words: String) {
        notice = words
        forgetting?.cancel()
        forgetting = Task { try? await Task.sleep(for: .seconds(3)); if !Task.isCancelled { notice = nil } }
    }
}

public enum Tools {
    /// These never need a yes of their own: they show things, or ask by themselves.
    static let free = ["do", "arrange", "windows", "look", "click", "type", "press", "scroll", "point", "ask"]
}
