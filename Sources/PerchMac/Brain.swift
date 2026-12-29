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
    /// The dials, read again whenever somebody can see them.
    public package(set) var state = MacState()

    /// The turn the island shows. Nil is home.
    public package(set) var shown: UUID?
    /// Finished while nobody was looking.
    public package(set) var unseen: Set<UUID> = []
    /// The last few short things you asked, newest first. Only kept while Perch runs.
    public package(set) var asked: [String] = []
    /// Goes up when a job finishes, so the island can open with the result.
    public private(set) var landed = 0

    @ObservationIgnored private var jobs: [UUID: Job] = [:]
    @ObservationIgnored private var answers: [UUID: (Reply) -> Void] = [:]
    @ObservationIgnored private var acting: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var awake: NSObjectProtocol?
    @ObservationIgnored private var reading: Task<Void, Never>?

    /// One worker and what it was allowed. A follow-up is a new turn for the same job.
    @MainActor final class Job {
        let claude = Claude(), number: Int
        var turn: UUID, began = Date.now
        var allowed: Set<String> = []
        /// The question somebody just said yes to, when, and about which window.
        var trust: (question: String, since: Date, target: Target?)?
        /// They saw these words before they went into a terminal, so the next Return is theirs too.
        var isTyped = false
        /// Its last picture: how big it was, and of which window.
        var view = CGSize.zero, target: Target?
        var cards: Set<UUID> = []
        let traces = Traces()
        var files: [String] = []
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
        if let halt = Sentence.halt(words) { return self.halt(halt, words, following, fromPhone) }
        if words.isBrief { asked = Array(([words] + asked.filter { $0 != words }).prefix(5)) }
        let read = Sentence.read(words, app: Apps.name)
        if read == nil, let following, let job = jobs[following] {
            guard edit(following, { if $0.state == .working { $0.ask += "\n" + words; $0.step = "Got it" } }), turns.first(where: { $0.id == following })?.state != .working else { return job.claude.ask(words) }
            begin(Turn(ask: words, step: "Thinking", fromPhone: fromPhone))
            (job.turn, job.began, job.allowed, job.trust, job.isTyped) = (turns.last!.id, .now, [], nil, false)
            jobs[following] = nil
            edit(following) { $0.mess = nil }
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
            guard working.count <= 6 else { return end(id, .failed, "Too many jobs\n\nSix are running already. Stop one, or wait for one to finish.") }
            count += 1
            let notes = notes(), job = Job(count, id)
            jobs[id] = job
            for other in jobs.values where other !== job && working.contains(where: { $0.id == other.turn }) { (job.traces.isShared, other.traces.isShared) = (true, true) }
            job.claude.tell = { [weak self, weak job] news in if let job { self?.hear(news, job) } }
            job.claude.ask(notes + words)
        }
    }
    /// The one you mean is the one you're looking at, or else the newest.
    private func halt(_ halt: Sentence.Halt, _ words: String, _ following: UUID?, _ fromPhone: Bool) {
        if Clock.shared.isRinging { return Clock.shared.stop() }
        guard let one = working.first(where: { $0.id == following }) ?? working.first(where: { $0.id == shown }) ?? working.last else {
            begin(Turn(ask: words, fromPhone: fromPhone))
            return end(turns.last!.id, .done, "Nothing is running")
        }
        shown = one.id
        for turn in halt == .all ? working : [one] { stop(turn.id) }
    }
    /// News of Perch's own, on the island like a finished job.
    func tell(_ about: String, _ words: String) {
        let turn = Turn(ask: about, answer: words, state: .done)
        turns.append(turn)
        unseen.insert(turn.id)
        landed += 1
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
    public func fresh() { for turn in turns where turn.state != .working { drop(turn.id) }; asked = []; if current == nil { shown = nil } }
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
        let job = jobs[id], files = state == .done ? job.map { Self.made(since: $0.began, namedIn: answer) } ?? [] : []
        job?.traces.end(named: files)
        job?.files = files
        edit(id) { turn in
            (turn.state, turn.step, turn.files, turn.mess) = (state, nil, files, job?.traces.mess(Traces.list()))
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
    // MARK: Tidying up

    /// Closes what a job opened, or puts away what it made. What went wrong comes back.
    @discardableResult
    public func tidy(_ id: UUID, _ what: Tidy) async -> String? {
        guard let job = jobs[id], turns.contains(where: { $0.id == id && $0.state != .working }) else { return nil }
        var problem: String?
        do { try await job.traces.tidy(what) } catch { problem = error.localizedDescription }
        // A window takes a moment to go.
        if what == .windows { try? await Task.sleep(for: .milliseconds(500)) }
        count(id, Traces.list())
        return problem
    }
    /// The apps a job left open.
    public func icons(_ id: UUID) -> [NSImage] { jobs[id]?.traces.icons ?? [] }
    private func count(_ id: UUID, _ shown: [Traces.Window]) {
        guard let turn = turns.first(where: { $0.id == id }), turn.state != .working, let mess = jobs[id].map({ $0.traces.mess(shown) }), mess != turn.mess else { return }
        edit(id) { $0.mess = mess }
        // What's in the Trash isn't shown as a result any more.
        edit(id) { $0.files = (jobs[id]?.files ?? []).filter { FileManager.default.fileExists(atPath: $0) } }
    }

    /// The Mac stays awake for as long as somebody is working. The screen may still go dark.
    private func rouse() {
        if isWorking, awake == nil { awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Perch is doing a job") }
        if !isWorking, let going = awake { ProcessInfo.processInfo.endActivity(going); awake = nil; Reach.rest() }
    }

    private func hear(_ news: Claude.News, _ job: Job) {
        guard let turn = turns.first(where: { $0.id == job.turn }), turn.state != .stopped else { return }
        // Words said at the very last moment wake it up again.
        if turn.state != .working { guard case .step = news else { return }; edit(turn.id) { $0.state = .working }; unseen.remove(turn.id); rouse() }
        switch news {
        case .step(let symbol, let words): edit(turn.id) { ($0.step, $0.answer) = (words, ""); if $0.trail.last != symbol { $0.trail = $0.trail.suffix(11) + [symbol] } }
        case .text(let words): edit(turn.id) { $0.answer = words }
        case .done(let words): end(turn.id, .done, words)
        case .failed(let words): end(turn.id, .failed, words.contains("/login") ? "Sign in to Claude\n\nOpen Terminal, type claude, and sign in once. Then ask again." : words)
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
        let trust = job.trust
        job.trust = nil
        if let trust, Reach.covers(trust.question, Date.now.timeIntervalSince(trust.since), isSameWindow: trust.target == job.target, words) { return }
        let app = (job.target?.app ?? NSWorkspace.shared.frontmostApplication)?.localizedName ?? ""
        try await mayI(job, "press \(words.lowercased()) in \(app)", "Press “\(words)”?", app)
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

    /// Everything a job does goes through here, so what it leaves behind is known.
    func use(_ name: String, _ input: [String: Any], _ job: Job) async throws -> (String, Data?) {
        let acts = ["do", "arrange", "look", "click", "type", "press"].contains(name)
        if acts { job.traces.before() }
        defer { if acts { job.traces.expect(name == "do" || name == "arrange" ? nil : (job.target?.app ?? NSWorkspace.shared.frontmostApplication)?.bundleURL); job.traces.after() } }
        return try await perform(name, input, job)
    }
    private func perform(_ name: String, _ input: [String: Any], _ job: Job) async throws -> (String, Data?) {
        let text = { (key: String) in input[key] as? String ?? "" }
        let number = { (key: String) in (input[key] as? NSNumber)?.doubleValue }
        func spot() throws -> CGPoint {
            guard let x = number("x"), let y = number("y"), job.view.width > 0 else { throw Oops("Use `look` first, then give x and y from that picture.") }
            guard let space = job.target == nil ? CGDisplayBounds(CGMainDisplayID()) : job.target?.frame else { throw Oops("That window is gone. Look again.") }
            return CGPoint(x: space.minX + x / job.view.width * space.width, y: space.minY + y / job.view.height * space.height)
        }
        /// A job never has the keyboard while Perch itself does: Return there would be a yes.
        func mine() throws { if job.target == nil, NSApp.keyWindow != nil { throw Oops("Somebody is writing to Perch. Look at one app instead.") } }
        func hands() throws { guard Hands.isAllowed else { Hands.ask(); throw Oops("Perch has no Accessibility permission yet. Tell the user to turn it on in System Settings.") } }
        switch name {
        case "do":
            let sentence = text("sentence")
            // A file can be a program in disguise. The person decides.
            if let link = Self.track(sentence) { job.traces.expect(Apps.url("spotify")); return (try await Hands.run(.open(link)), nil) }
            if ["/", "~"].contains(where: { sentence.lowercased().hasPrefix("open " + $0) }) {
                let path = String(sentence.dropFirst(5))
                if ["app", "terminal", "command", "tool", "workflow", "scpt", "pkg", "mpkg", "jar"].contains((path as NSString).pathExtension.lowercased()) { try await mayI(job, path, "Open this?", path) }
                job.traces.expect(NSWorkspace.shared.urlForApplication(toOpen: URL(filePath: (path as NSString).expandingTildeInPath)))
                return (try await Hands.run(.open(path)), nil)
            }
            switch Sentence.read(sentence, app: Apps.name) {
            case .act(let actions):
                for action in actions {
                    if case .open(let what) = action { if let app = Apps.url(what) { job.traces.expect(app) } else if let link = URL(string: what) { job.traces.expect(link: link) } }
                    if case .search(let words) = action { job.traces.expect(link: Hands.search(words)) }
                    if case .place(let places) = action { for place in places { job.traces.expect(place.app.flatMap(Apps.url)) } }
                }
                return (try await carryOut(actions), nil)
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
            for place in places { job.traces.expect(place.app.flatMap(Apps.url)) }
            return (try await Hands.run(.place(places)), nil)
        case "windows": return (Hands.windows(), nil)
        case "look":
            let app = text("app"), picture: CGImage
            job.traces.expect(Apps.url(app))
            if app.isEmpty { job.target = nil; await Reach.open(NSWorkspace.shared.frontmostApplication); picture = try await Eyes.look(width: 1400) } else {
                let target = try await Reach.find(app, text("title"))
                await Reach.open(target.app, target.frame)
                (picture, job.target) = (try await Eyes.look(target, width: 1400), target)
            }
            job.view = CGSize(width: picture.width, height: picture.height)
            return ("\(app.isEmpty ? "The main screen" : "\(app)'s window"), \(picture.width)×\(picture.height). In front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "nothing").", Eyes.jpeg(picture, 0.7))
        case "click":
            try hands()
            let place = try spot(), right = input["right"] as? Bool ?? false, count = Int(number("count") ?? 1)
            if job.target == nil, Reach.isOurs(place) { throw Oops("That's Perch itself. Only the person presses there.") }
            if !right, let words = Reach.danger(at: place, job.target) {
                try await dare(job, words)
                // They may have thought about it for a while. The yes was for that button, there.
                guard try spot() == place, Reach.danger(at: place, job.target) == words else { throw Oops("The window changed since they said yes. Look again.") }
            }
            job.isTyped = false
            if let target = job.target { await Reach.click(place, target, right: right, count: count) } else { Hands.click(right: right, count: count, at: place) }
            try await Task.sleep(for: .milliseconds(250))
            return ("Clicked.", nil)
        case "type":
            try hands()
            try mine()
            if Reach.runs(job.target) {
                try await mayI(job, "type \(text("text"))", "Type this command?", text("text"))
                job.isTyped = true
            } else if text("text").contains("\n"), Reach.sends(job.target, with: []) { try await dare(job, "Return") }
            if let target = job.target { try await Reach.type(text("text"), target) } else { try Hands.type(text("text")) }
            return ("Typed.", nil)
        case "press":
            try hands()
            let with = input["with"] as? [String] ?? []
            try mine()
            let key = text("key").lowercased(), isReturn = ["return", "enter"].contains(key)
            if Reach.runs(job.target) {
                if Reach.starts(key, with: with), !(isReturn && with.isEmpty && job.isTyped) { try await mayI(job, "press \(with.joined()) \(key) in a terminal", "Press \(text("key").capitalized)?", "In \(job.target?.app.localizedName ?? "the terminal"). It can run what's there.") }
                job.isTyped = false
            } else if isReturn, Reach.sends(job.target, with: with) { try await dare(job, "Return") } else if isReturn || key == "space" { try await dare(job, Reach.danger(focused: job.target)) } else if key == "delete", Reach.throwsAway(job.target, with: with) { try await dare(job, "Move to Trash") }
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
            job.trust = ([text("question"), text("detail")].joined(separator: " "), .now, job.target)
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
        // A question with choices belongs in the terminal, where the choices are.
        guard words["hook_event_name"] as? String == "PermissionRequest", let tool = words["tool_name"] as? String, tool != "AskUserQuestion" else { return caller.answer() }
        let offered = (words["permission_suggestions"] as? [Any]).flatMap { $0.isEmpty ? nil : $0 }
        let card = Card(title: Hooks.title(tool), detail: Hooks.detail(words["tool_input"] as? [String: Any] ?? [:]), from: ((words["cwd"] as? String ?? "") as NSString).lastPathComponent, offersAlways: offered != nil)
        show(card) { caller.answer(Hooks.answer($0, suggestions: offered)) }
        // Answered in the terminal instead? Then the hook is gone, and so is the card.
        Task {
            while cards.contains(where: { $0.id == card.id }) {
                if caller.isGone { cards.removeAll { $0.id == card.id }; answers[card.id] = nil; caller.answer(); break }
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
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
        // Somebody may have closed a window by hand.
        if turns.contains(where: { $0.mess != nil }) { let shown = Traces.list(); for id in jobs.keys { count(id, shown) } }
    }
    /// Everything a phone shows.
    public var full: MacState {
        var all = state
        (all.turns, all.cards) = (Array(turns.suffix(12)), cards)
        return all
    }
}

public enum Tools {
    /// These never need a yes of their own: they show things, or ask by themselves.
    static let free = ["do", "arrange", "windows", "look", "click", "type", "press", "scroll", "point", "ask", "tell"]
}
