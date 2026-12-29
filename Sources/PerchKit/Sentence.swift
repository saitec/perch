// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Turns a plain sentence into actions, on this Mac, in no time. Either the
//  whole sentence is understood or none of it is: half a request is worse
//  than handing all of it to Claude.

import Foundation

public enum Sentence {
    /// `app` gives back an installed app's real name for what somebody called it, or nil.
    public static func read(_ text: String, app: (String) -> String?) -> Instant? {
        let line = tidy(text)
        guard !line.isEmpty, line.count < 200 else { return nil }
        if let query = query(line) { return .ask(query) }
        if let sum = Sums.answer(line) { return .answer(sum) }
        // The whole line first, so "search for salt and pepper" stays in one piece.
        if let whole = action(line, app) { return .act(joined([whole])) }
        let parts = split(line)
        guard parts.count > 1 else { return nil }
        var found: [Action] = []
        for part in parts {
            guard let next = action(part, app) ?? carried(part, after: found.last, app) else { return nil }
            found.append(next)
        }
        return .act(joined(found))
    }

    /// "Stop" stops, whatever is running. Nobody should have to wait for a model to understand that.
    public enum Halt: Sendable { case one, all }
    public static func halt(_ text: String) -> Halt? {
        switch tidy(text) {
        case "stop", "stop it", "stop that", "stop this", "cancel", "cancel it", "cancel that", "never mind", "nevermind", "forget it": .one
        case "stop everything", "stop all", "stop all of them", "stop them all", "cancel everything", "cancel all": .all
        default: nil
        }
    }

    // MARK: Tidying

    static func tidy(_ text: String) -> String {
        var line = text.lowercased().replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        line = line.trimmingCharacters(in: CharacterSet(charactersIn: " .!?,"))
        var changed = true
        while changed {
            changed = false
            for opener in ["hey perch", "perch", "please", "can you", "could you", "would you", "will you", "just", "ok", "okay", "now", "then", "and"] {
                for join in [", ", " "] where line.hasPrefix(opener + join) {
                    line = String(line.dropFirst(opener.count + join.count))
                    changed = true
                }
            }
        }
        for closer in [", please", " please", " for me", " right now", " now"] where line.hasSuffix(closer) { line = String(line.dropLast(closer.count)) }
        return line
    }

    private static func split(_ line: String) -> [String] {
        var line = line
        for join in [", and then ", " and then ", ", then ", " then ", ", and ", " and ", "; ", ", "] { line = line.replacingOccurrences(of: join, with: "\n") }
        return line.split(separator: "\n").map { tidy(String($0)) }.filter { !$0.isEmpty }
    }

    /// "Open Safari and Mail": the second half borrows the first half's verb.
    private static func carried(_ part: String, after last: Action?, _ app: (String) -> String?) -> Action? {
        switch last {
        case .open: opened(part, app)
        case .quit: app(part).map(Action.quit)
        case .hide: app(part).map(Action.hide)
        default: nil
        }
    }

    /// Windows that move together move in one go.
    private static func joined(_ actions: [Action]) -> [Action] {
        actions.reduce(into: []) { done, next in
            if case .place(let more) = next, case .place(let before)? = done.last { done[done.count - 1] = .place(before + more) } else { done.append(next) }
        }
    }

    // MARK: One thing to do

    private static let plain: [String: Action] = {
        let groups: [([String], Action)] = [
            (["mute", "mute it", "mute the sound", "mute my mac", "sound off"], .mute(true)),
            (["unmute", "unmute it", "sound on", "unmute my mac"], .mute(false)),
            (["pause", "pause it", "pause the music", "pause music", "stop the music", "stop music", "pause the song"], .pause),
            (["play", "resume", "play music", "play the music", "resume the music", "unpause"], .play),
            (["next", "skip", "next song", "next track", "skip this", "skip this song", "skip song", "play the next song"], .next),
            (["previous", "previous song", "previous track", "last song", "go back a song", "play the previous song"], .previous),
            (["dark mode", "turn on dark mode", "dark mode on", "switch to dark mode", "go dark"], .dark(true)),
            (["light mode", "turn on light mode", "turn off dark mode", "dark mode off", "switch to light mode"], .dark(false)),
            (["lock", "lock my mac", "lock the mac", "lock my screen", "lock the screen", "lock screen", "lock it"], .lock),
            (["sleep", "go to sleep", "put my mac to sleep", "put the mac to sleep", "sleep my mac"], .sleep),
            (["turn off the screen", "turn the screen off", "screen off", "turn off my screen", "display off"], .screenOff),
            (["stay awake", "keep awake", "keep my mac awake", "keep the mac awake", "don't sleep", "don't go to sleep"], .awake(true)),
            (["you can sleep", "stop staying awake", "let my mac sleep", "stop keeping my mac awake"], .awake(false)),
            (["take a screenshot", "screenshot", "take screenshot", "grab the screen", "capture my screen"], .screenshot),
            (["show desktop", "show the desktop", "show my desktop"], .showDesktop),
            (["empty trash", "empty the trash", "empty my trash", "empty the bin"], .emptyTrash),
            (["louder", "volume up", "turn it up", "turn up the volume", "turn the volume up", "turn up the sound"], .volume(.by(0.12))),
            (["quieter", "volume down", "turn it down", "turn down the volume", "turn the volume down", "softer"], .volume(.by(-0.12))),
            (["max volume", "full volume", "volume max", "volume full"], .volume(.to(1))),
            (["brighter", "brightness up", "turn up the brightness", "turn the brightness up", "make it brighter"], .brightness(.by(0.15))),
            (["dimmer", "brightness down", "turn down the brightness", "turn the brightness down", "dim the screen", "dim my screen"], .brightness(.by(-0.15))),
            (["max brightness", "full brightness", "brightness max", "brightness full"], .brightness(.to(1))),
            (["stop the timer", "cancel the timer", "stop timer", "cancel timer", "cancel my timer", "stop my timer"], .stopTimer),
        ]
        return Dictionary(groups.flatMap { names, action in names.map { ($0, action) } }, uniquingKeysWith: { first, _ in first })
    }()

    private static func action(_ line: String, _ app: (String) -> String?) -> Action? {
        if let known = plain[line] { return known }
        if let level = level(line) { return level }
        if let seconds = timer(line) { return .timer(seconds: seconds) }
        if let place = placement(line, app) { return .place([place]) }
        for verb in ["open up ", "open ", "launch ", "start ", "go to ", "switch to ", "bring up ", "show me ", "show "] {
            if let rest = line.dropping(verb) { return opened(rest, app) }
        }
        for verb in ["quit ", "close ", "kill ", "exit "] { if let rest = line.dropping(verb) { return app(clean(rest)).map(Action.quit) } }
        for verb in ["hide ", "minimize ", "minimise "] { if let rest = line.dropping(verb) { return app(clean(rest)).map(Action.hide) } }
        for verb in ["google ", "search the web for ", "search google for ", "search online for ", "look up "] { if let rest = line.dropping(verb), !rest.isEmpty { return .search(rest) } }
        return nil
    }

    private static func clean(_ name: String) -> String {
        var name = name
        for word in ["the ", "my "] { name = name.dropping(word) ?? name }
        for word in [" app", " window", " application"] where name.hasSuffix(word) { name = String(name.dropLast(word.count)) }
        return name.trimmingCharacters(in: .whitespaces)
    }

    static let sites = [
        "gmail": "https://mail.google.com", "youtube": "https://youtube.com", "google": "https://google.com", "github": "https://github.com",
        "google docs": "https://docs.google.com", "google drive": "https://drive.google.com", "google calendar": "https://calendar.google.com",
        "google sheets": "https://sheets.google.com", "google meet": "https://meet.google.com", "google maps": "https://maps.google.com",
        "twitter": "https://x.com", "x": "https://x.com", "linkedin": "https://linkedin.com", "instagram": "https://instagram.com", "reddit": "https://reddit.com",
        "chatgpt": "https://chatgpt.com", "claude": "https://claude.ai", "netflix": "https://netflix.com", "amazon": "https://amazon.com", "whatsapp": "https://web.whatsapp.com",
        "figma": "https://figma.com", "notion": "https://notion.so", "hacker news": "https://news.ycombinator.com", "wikipedia": "https://wikipedia.org",
    ]
    static let folders = [
        "downloads": "~/Downloads", "documents": "~/Documents", "desktop": "~/Desktop", "pictures": "~/Pictures", "movies": "~/Movies",
        "music folder": "~/Music", "home folder": "~", "applications": "/Applications", "trash": "~/.Trash",
    ]

    private static func opened(_ rest: String, _ app: (String) -> String?) -> Action? {
        let name = clean(rest)
        // An app on this Mac wins over a website with the same name.
        if let real = app(name) { return .open(real) }
        if let site = sites[name] { return .open(site) }
        let folder = name.hasSuffix(" folder") ? String(name.dropLast(7)) : name
        if let path = folders[name] ?? folders[folder] { return .open(path) }
        if name.range(of: #"^(https?://)?[a-z0-9-]+(\.[a-z0-9-]+)*\.(com|org|net|io|dev|ai|app|co|in|run|so|me|tv|gg|xyz|edu|gov)(/\S*)?$"#, options: .regularExpression) != nil {
            return .open(name.hasPrefix("http") ? name : "https://" + name)
        }
        return nil
    }

    // MARK: How loud, how bright

    private static func level(_ line: String) -> Action? {
        let make: (Level) -> Action
        if line.contains("volume") || line.contains("sound") { make = Action.volume } else if line.contains("brightness") { make = Action.brightness } else { return nil }
        let pattern = #"^(?:set |turn |put |change |make )?(?:the |my )?(?:volume|sound|brightness)(?: (?:up|down))?(?: to| at)? (\d{1,3}|half|zero)(?: ?%| percent)?$"#
        guard let word = line.group(pattern) else { return nil }
        let number = word == "half" ? 50 : word == "zero" ? 0 : Double(word) ?? -1
        return (0...100).contains(number) ? make(.to(number / 100)) : nil
    }

    // MARK: Timers

    static func timer(_ line: String) -> Double? {
        guard line.contains("timer") || line.hasPrefix("remind me in ") else { return nil }
        if line.hasPrefix("remind me in "), line.contains(" to ") { return nil }
        let words = ["a half": "0.5", "half an": "0.5", "an": "1", "a": "1", "one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "ten": "10", "fifteen": "15",
                     "twenty": "20", "thirty": "30", "forty five": "45", "forty-five": "45", "sixty": "60", "ninety": "90"]
        var total = 0.0
        let pattern = #"(\d+(?:\.\d+)?|half an|an|a|one|two|three|four|five|ten|fifteen|twenty|thirty|forty[ -]five|sixty|ninety)[ -]?(hours?|hrs?|minutes?|mins?|seconds?|secs?)\b"#
        guard let regex = try? NSRegularExpression(pattern: #"\b"# + pattern) else { return nil }
        for match in regex.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
            guard let amount = Range(match.range(at: 1), in: line), let unit = Range(match.range(at: 2), in: line) else { continue }
            let count = Double(line[amount]) ?? words[String(line[amount])].flatMap(Double.init) ?? 0
            total += count * (line[unit].hasPrefix("h") ? 3600 : line[unit].hasPrefix("m") ? 60 : 1)
        }
        return total > 0 && total <= 86400 ? total : nil
    }

    // MARK: Windows

    private static let spots: [(String, Spot)] = [
        ("top left corner", .topLeft), ("top left", .topLeft), ("top right corner", .topRight), ("top right", .topRight),
        ("bottom left corner", .bottomLeft), ("bottom left", .bottomLeft), ("bottom right corner", .bottomRight), ("bottom right", .bottomRight),
        ("left third", .leftThird), ("middle third", .middleThird), ("center third", .middleThird), ("right third", .rightThird),
        ("left half", .left), ("right half", .right), ("left side", .left), ("right side", .right), ("top half", .top), ("bottom half", .bottom),
        ("left", .left), ("right", .right), ("top", .top), ("bottom", .bottom), ("full screen", .full), ("fullscreen", .full), ("full", .full),
        ("center", .center), ("centre", .center), ("middle", .center),
    ]
    private static let displays: [(String, Display)] = [
        ("my big screen", .big), ("the big screen", .big), ("big screen", .big), ("the monitor", .big), ("my monitor", .big), ("the external display", .big),
        ("the other screen", .big), ("the laptop", .laptop), ("my laptop", .laptop), ("the laptop screen", .laptop), ("the macbook", .laptop),
    ]

    private static func placement(_ line: String, _ app: (String) -> String?) -> Placement? {
        var line = line, display: Display?
        for (words, which) in displays where line.hasSuffix(" on " + words) || line.hasSuffix(" to " + words) {
            line = String(line.dropLast(words.count + 4))
            display = which
            break
        }
        var spot: Spot?, name = line
        for (words, which) in spots {
            for lead in [" on the ", " to the ", " in the ", " at the ", " on ", " to ", " in ", " "] where line.hasSuffix(lead + words) {
                spot = which
                name = String(line.dropLast(lead.count + words.count))
                break
            }
            if spot != nil { break }
        }
        guard spot != nil || display != nil else { return nil }
        var moved = false
        for verb in ["put ", "move ", "place ", "snap ", "make ", "tile ", "send "] { if let rest = name.dropping(verb) { (name, moved) = (rest, true) } }
        for verb in ["put", "move", "place", "snap", "make", "tile", "send"] where name == verb { (name, moved) = ("", true) }
        name = clean(name)
        if ["", "this", "it", "this window", "window"].contains(name) { return moved ? Placement(app: nil, spot: spot ?? .full, display: display) : nil }
        return app(name).map { Placement(app: $0, spot: spot ?? .full, display: display) }
    }

    // MARK: Questions with one answer

    private static func query(_ line: String) -> Query? {
        switch line {
        case "what time is it", "what's the time", "time": .time
        case "what day is it", "what's the date", "what's today's date", "what's today", "date": .date
        case "battery", "how much battery do i have", "how much battery", "what's my battery", "how's my battery", "battery level": .battery
        case "what's playing", "what song is this", "what is playing", "what's this song", "what am i listening to": .playing
        default: nil
        }
    }
}

extension String {
    func dropping(_ start: String) -> String? { hasPrefix(start) ? String(dropFirst(start.count)) : nil }
    func group(_ pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern), let match = regex.firstMatch(in: self, range: NSRange(startIndex..., in: self)),
              match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: self) else { return nil }
        return String(self[range])
    }
}
