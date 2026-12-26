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

    /// The turn the island shows. Nil is home.
    public package(set) var shown: UUID?
    /// Finished while nobody was looking.
    public package(set) var unseen: Set<UUID> = []
    /// Goes up when a job finishes, so the island can open with the result.
    public private(set) var landed = 0

    @ObservationIgnored private var jobs: [UUID: Job] = [:]
    @ObservationIgnored private var answers: [UUID: (Reply) -> Void] = [:]
    @ObservationIgnored private var acting: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var awake: NSObjectProtocol?
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var forgetting: Task<Void, Never>?

    /// One worker and what it was allowed. A follow-up is a new turn for the same job.
    @MainActor final class Job {
        let claude = Claude(), number: Int
        var turn: UUID, began = Date.now
        var allowed: Set<String> = [], isTrusted = false
        /// Its last picture: how big it was, and of which window.
        var view = CGSize.zero, target: Target?
        var cards: Set<UUID> = []
        init(_ number: Int, _ turn: UUID) { (self.number, self.turn) = (number, turn) }
    }
    @ObservationIgnored private var count = 0

    public init() {}

    public var current: Turn? { turns.first { $0.id == shown } }
    public var working: [Turn] { turns.filter { $0.state == .working } }
    public var isWorking: Bool { turns.contains { $0.state == .working } }
    /// What else is going on beside the turn on show, newest first. At home, the last jobs too.
    public var others: [Turn] {
        let recent = current == nil ? Set(turns.filter { jobs[$0.id] != nil }.suffix(3).map(\.id)) : []
        return turns.reversed().filter { $0.id != shown && ($0.state == .working || unseen.contains($0.id) || recent.contains($0.id)) }
    }
    public func isJob(_ id: UUID) -> Bool { jobs[id] != nil }

    // MARK: Asking

    /// Simple things happen right here. Everything else becomes a job that runs by
    /// itself, beside the ones already running. `following` goes on with that turn.
    public func ask(_ words: String, fromPhone: Bool = false, following: UUID? = nil) {
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        let read = Sentence.read(words, app: Apps.name)
        if read == nil, let following, let job = jobs[following] {
            guard edit(following, { if $0.state == .working { $0.ask += "\n" + words; $0.step = "Got it" } }), turns.first(where: { $0.id == following })?.state != .working else { return job.claude.ask(words) }
            begin(Turn(ask: words, step: "Thinking", fromPhone: fromPhone))
            (job.turn, job.began, job.allowed, job.isTrusted) = (turns.last!.id, .now, [], false)
            jobs[following] = nil
            unseen.remove(following)
            jobs[job.turn] = job
            return job.claude.ask(words)
        }
        begin(Turn(ask: words, step: "Thinking", fromPhone: fromPhone))
        let id = turns.last!.id
        switch read {
        case .answer(let answer): end(id, .done, answer)
        case .ask(let query): end(id, .done, answer(query))
        case .act(let actions):
            edit(id) { $0.step = "On it" }
            acting[id] = Task {
                do { end(id, .done, try await carryOut(actions)) } catch { end(id, .failed, error.localizedDescription) }
                acting[id] = nil
            }
        case nil:
            guard working.count <= 6 else { return end(id, .failed, "Six jobs are running already. Stop one, or wait for one to finish.") }
            count += 1
            let notes = notes(), job = Job(count, id)
            jobs[id] = job
            job.claude.tell = { [weak self, weak job] news in if let job { self?.hear(news, job) } }
            job.claude.ask(notes + words)
        }
    }
    private func begin(_ turn: Turn) {
        turns.append(turn)
        shown = turn.id
        while turns.count > 30, let old = turns.firstIndex(where: { $0.state != .working }) { drop(turns[old].id) }
        rouse()
    }
    /// What a new job hears about the others, so "make it shorter" and "tell the hotel one" make sense.
    private func notes() -> String {
        let lines = turns.dropLast().suffix(8).map { turn -> String in
            let name = jobs[turn.id].map { "Job \($0.number), \(turn.state == .working ? "working now" : turn.state.rawValue)" } ?? "Earlier"
            return "- \(name): “\(turn.ask.prefix(200))”\(turn.answer.isEmpty ? "" : " → \(turn.answer.prefix(300))")"
        }
        return lines.isEmpty ? "" : "Notes about other jobs, only for reference:\n\(lines.joined(separator: "\n"))\n\nThe request: "
    }

    public func show(_ id: UUID?) { shown = id; if let id { unseen.remove(id) } }
    /// Stops one, or whatever is on show.
    public func stop(_ id: UUID? = nil) {
        guard let id = id ?? shown, turns.contains(where: { $0.id == id && $0.state == .working }) else { return }
        acting.removeValue(forKey: id)?.cancel()
        jobs[id]?.claude.stop()
        end(id, .stopped, "")
    }
    public func stopAll() { for turn in working { stop(turn.id) }; for job in jobs.values { job.claude.stop() } }
    /// Takes the turn on show away. The others go on.
    public func put() { if let shown, current?.state != .working { drop(shown) }; shown = nil }
    /// Forgets everything that's over.
    public func fresh() { for turn in turns where turn.state != .working { drop(turn.id) }; if current == nil { shown = nil } }
    private func drop(_ id: UUID) {
        jobs.removeValue(forKey: id)?.claude.stop()
        turns.removeAll { $0.id == id }
        unseen.remove(id)
    }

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

    @discardableResult private func edit(_ id: UUID, _ change: (inout Turn) -> Void) -> Bool {
        guard let at = turns.firstIndex(where: { $0.id == id }) else { return false }
        change(&turns[at])
        return true
    }
    private func end(_ id: UUID, _ state: Turn.State, _ answer: String) {
        guard turns.contains(where: { $0.id == id && $0.state == .working }) else { return }
        let job = jobs[id]
let files = state == .done ? job.map { Self.made(since: $0.began, namedIn: answer) } ?? [] : []
        edit(id) { turn in
            (turn.state, turn.step, turn.files) = (state, nil, files)
            if !answer.isEmpty { turn.answer = answer }
        }
        for card in job?.cards ?? [] { reply(card, .no) }
        if job != nil, state != .stopped { unseen.insert(id); landed += 1 }
        rouse()
    }
    /// The files in Perch's folder that are new and that the answer names.
    static func made(since: Date, namedIn answer: String) -> [String] {
        let all = FileManager.default.enumerator(at: Claude.folder, includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants])
        var found: [String] = [], seen = 0
        while found.count < 4, seen < 2000, let file = all?.nextObject() as? URL {
            seen += 1
            guard answer.contains(file.lastPathComponent), let facts = try? file.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]) else { continue }
            if facts.isRegularFile == true, let changed = facts.contentModificationDate, changed >= since { found.append(file.path) }
        }
        return found
    }
    /// The Mac stays awake for as long as somebody is working. The screen may still go dark.
    private func rouse() {
        if isWorking, awake == nil { awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Perch is doing a job") }
        if !isWorking, let going = awake { ProcessInfo.processInfo.endActivity(going); awake = nil }
    }

    private func hear(_ news: Claude.News, _ job: Job) {
        guard let turn = turns.first(where: { $0.id == job.turn }), turn.state != .stopped else { return }
        // Words said at the very last moment wake it up again.
        if turn.state != .working { guard case .step = news else { return }; edit(turn.id) { $0.state = .working }; unseen.remove(turn.id); rouse() }
        switch news {
        case .step(let words): edit(turn.id) { ($0.step, $0.answer) = (words, "") }
        case .text(let words): edit(turn.id) { $0.answer = words }
        case .done(let words): end(turn.id, .done, words)
        case .failed(let words): end(turn.id, .failed, words.contains("/login") ? "Claude Code isn't signed in on this Mac. Open Terminal, type claude, and sign in once. Then ask again." : words)
        }
    }

    // MARK: Asking you

    public func reply(_ id: UUID, _ reply: Reply) {
        cards.removeAll { $0.id == id }
        answers.removeValue(forKey: id)?(reply)
    }
    private func show(_ card: Card, _ answer: @escaping (Reply) -> Void) { answers[card.id] = answer; cards.append(card) }
    package func wants(_ title: String, _ detail: String, from: String = "Perch", always: Bool = false) async -> Reply { await wants(title, detail, from: from, always: always, nil) }
    private func wants(_ title: String, _ detail: String, from: String? = nil, always: Bool = false, _ job: Job?) async -> Reply {
        let card = Card(title: title, detail: detail, from: from ?? job.flatMap { job in turns.first { $0.id == job.turn }?.ask } ?? "Perch", offersAlways: always)
        job?.cards.insert(card.id)
        defer { job?.cards.remove(card.id) }
        return await withCheckedContinuation { done in show(card) { done.resume(returning: $0) } }
    }
    /// "Always" counts for the rest of this job, and only for this job.
    private func mayI(_ job: Job, _ key: String, _ title: String, _ detail: String) async throws {
        if job.allowed.contains(key) { return }
        let reply = await wants(title, detail, always: true, job)
        if reply == .no { throw Oops("The user said no. Don't try another way.") }
        if reply == .always { job.allowed.insert(key) }
    }
    /// Before a button that sends, buys or deletes. A yes to the job's own question covers the next one.
    private func dare(_ job: Job, _ words: String?) async throws {
        guard let words else { return }
        if job.isTrusted { job.isTrusted = false; return }
        try await mayI(job, "press " + words.lowercased(), "Press “\(words)”?", job.target?.app.localizedName ?? NSWorkspace.shared.frontmostApplication?.localizedName ?? "")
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
                    // Tools only work for a job that is running, so another program can't borrow Perch's hands.
                    guard let job = jobs.values.first(where: { $0.claude.pass == words["job"] as? String }), working.contains(where: { $0.id == job.turn }) else { throw Oops("Nobody asked Perch for anything.") }
                    let (text, picture) = try await use(words["name"] as? String ?? "", words["input"] as? [String: Any] ?? [:], job)
                    out["text"] = text
                    out["picture"] = picture?.base64EncodedString()
                } catch { out = ["text": error.localizedDescription, "failed": true] }
                caller.answer((try? JSONSerialization.data(withJSONObject: out)) ?? Data())
            }
        case "ask":
            ask(words["text"] as? String ?? "")
            let id = turns.last?.id
            Task {
                while let turn = turns.first(where: { $0.id == id }), turn.state == .working, !caller.isGone { try? await Task.sleep(for: .milliseconds(80)) }
                let turn = turns.first { $0.id == id }
                caller.answer((try? JSONSerialization.data(withJSONObject: ["text": turn?.answer ?? "", "failed": turn?.state != .done])) ?? Data())
            }
        default: caller.answer()
        }
    }

    func use(_ name: String, _ input: [String: Any], _ job: Job) async throws -> (String, Data?) {
        let text = { (key: String) in input[key] as? String ?? "" }
        let number = { (key: String) in (input[key] as? NSNumber)?.doubleValue }
        func spot() throws -> CGPoint {
            guard let x = number("x"), let y = number("y"), job.view.width > 0 else { throw Oops("Use `look` first, then give x and y from that picture.") }
            guard let space = job.target == nil ? CGDisplayBounds(CGMainDisplayID()) : job.target?.frame else { throw Oops("That window is gone. Look again.") }
            return CGPoint(x: space.minX + x / job.view.width * space.width, y: space.minY + y / job.view.height * space.height)
        }
        func hands() throws { guard Hands.isAllowed else { Hands.ask(); throw Oops("Perch has no Accessibility permission yet. Tell the user to turn it on in System Settings.") } }
        switch name {
        case "do":
            let sentence = text("sentence")
            // A file can be a program in disguise. The person decides.
            if let link = Self.track(sentence) { return (try await Hands.run(.open(link)), nil) }
            if ["/", "~"].contains(where: { sentence.lowercased().hasPrefix("open " + $0) }) {
                let path = String(sentence.dropFirst(5))
                if ["app", "terminal", "command", "tool", "workflow", "scpt", "pkg", "mpkg", "jar"].contains((path as NSString).pathExtension.lowercased()) { try await mayI(job, path, "Open this?", path) }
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
            let app = text("app"), picture: CGImage
            if app.isEmpty { job.target = nil; picture = try await Eyes.look(width: 1400) } else {
                let target = try await Reach.find(app, text("title"))
                (picture, job.target) = (try await Eyes.look(target, width: 1400), target)
            }
            job.view = CGSize(width: picture.width, height: picture.height)
            return ("\(app.isEmpty ? "The main screen" : "\(app)'s window"), \(picture.width)×\(picture.height). In front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "nothing").", Eyes.jpeg(picture, 0.7))
        case "click":
            try hands()
            let place = try spot(), right = input["right"] as? Bool ?? false, count = Int(number("count") ?? 1)
            if !right { try await dare(job, Reach.danger(at: place, job.target)) }
            if let target = job.target { await Reach.click(place, target, right: right, count: count) } else { Hands.click(right: right, count: count, at: place) }
            try await Task.sleep(for: .milliseconds(250))
            return ("Clicked.", nil)
        case "type":
            try hands()
            if text("text").contains("\n"), Reach.sends(job.target, with: []) { try await dare(job, "Return") }
            if let target = job.target { try await Reach.type(text("text"), target) } else { try Hands.type(text("text")) }
            return ("Typed.", nil)
        case "press":
            try hands()
            let with = input["with"] as? [String] ?? []
            if ["return", "enter"].contains(text("key").lowercased()), Reach.sends(job.target, with: with) { try await dare(job, "Return") }
            if let target = job.target { try Reach.press(text("key"), with: with, target) } else { try Hands.press(text("key"), with: with) }
            return ("Pressed.", nil)
        case "scroll":
            try hands()
            let place = try spot(), down = number("down") ?? 300
            if let target = job.target { await Reach.scroll(place, target, down: down) } else { Hands.move(to: place); Hands.scroll(dx: 0, dy: -down) }
            return ("Scrolled.", nil)
        case "point": Pointer.shared.show(at: try spot(), text("label")); return ("They can see it.", nil)
        case "ask":
            guard await wants(text("question"), text("detail"), job) != .no else { return ("They said no. Stop here.", nil) }
            job.isTrusted = true
            return ("They said yes.", nil)
        case "tell":
            guard let number = number("job"), let other = jobs.values.first(where: { Double($0.number) == number }), other !== job else { throw Oops("There's no job with that number.") }
            let mine = job.turn, theirs = other.turn, words = text("words")
            // This turn was only the messenger. It goes once its answer is on the way.
            Task { try? await Task.sleep(for: .milliseconds(150)); drop(mine); show(theirs); ask(words, following: theirs); rouse() }
            return ("Handed over. Say nothing more.", nil)
        case "permission":
            let tool = text("tool_name"), asked = input["input"] as? [String: Any] ?? [:]
            var yes = tool == "WebFetch" && job.claude.knows(asked["url"] as? String ?? "")
            if !yes {
                // "Always" covers this website, or this exact command, until the job is done.
                let key = tool == "WebFetch" ? (asked["url"] as? String).flatMap { URL(string: $0)?.host() } ?? tool : tool == "Bash" ? "run \(asked["command"] as? String ?? "")" : tool
                yes = (try? await mayI(job, key, Hooks.title(tool), Hooks.detail(asked))) != nil
            }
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
    static let free = ["do", "arrange", "windows", "look", "click", "type", "press", "scroll", "point", "ask", "tell"]
}
