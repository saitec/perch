// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Checks without XCTest, because that comes with Xcode and Perch doesn't
//  need Xcode. `./build.sh check` runs them. None of them change this Mac.

import AppKit
import Foundation
import Network
import PerchKit
import PerchMac
import PerchRemote
import PerchUI

nonisolated(unsafe) var good = 0, bad = 0
func check(_ name: String, _ right: Bool) { if right { good += 1 } else { bad += 1; print("✗ \(name)") } }

// MARK: Sentences

let apps = ["safari": "Safari", "mail": "Mail", "chrome": "Google Chrome", "slack": "Slack", "spotify": "Spotify", "notes": "Notes"]
func read(_ words: String) -> Instant? { Sentence.read(words, app: { apps[$0] }) }
func does(_ words: String, _ actions: Action...) { check(words, read(words) == .act(actions)) }

does("Open Safari", .open("Safari"))
does("hey perch, can you open safari please?", .open("Safari"))
does("open Safari and Mail", .open("Safari"), .open("Mail"))
does("open youtube", .open("https://youtube.com"))
does("open example.com", .open("https://example.com"))
does("open my downloads folder", .open("~/Downloads"))
does("Chrome on the left, Slack on the right", .place([Placement(app: "Google Chrome", spot: .left), Placement(app: "Slack", spot: .right)]))
does("put Chrome on the left half and Slack on the right half", .place([Placement(app: "Google Chrome", spot: .left), Placement(app: "Slack", spot: .right)]))
does("move this window to the top left", .place([Placement(app: nil, spot: .topLeft)]))
does("put notes on my big screen", .place([Placement(app: "Notes", spot: .full, display: .big)]))
does("dark mode and volume 30", .dark(true), .volume(.to(0.3)))
does("set the volume to 45%", .volume(.to(0.45)))
does("set brightness to half", .brightness(.to(0.5)))
does("set a timer for 5 minutes", .timer(seconds: 300))
does("timer for 1 hour and 30 minutes", .timer(seconds: 5400))
does("empty the trash", .emptyTrash)
does("quit slack", .quit("Slack"))
does("google salt and pepper", .search("salt and pepper"))
check("half understood is not understood", read("open safari and write a poem") == nil)
check("an app that isn't there", read("open photoshop") == nil)
check("volume 500 is nonsense", read("volume 500") == nil)
check("reminders need Claude", read("remind me in 10 minutes to call mum") == nil)
check("the time", read("what time is it?") == .ask(.time))
// The guide promises these happen at once. Its first table is the list.
if let guide = try? String(contentsOfFile: "docs/what-to-say.md", encoding: .utf8), let table = guide.components(separatedBy: "## Jobs").first {
    let said = table.matches(of: #/"([^"]+)"/#).map { String($0.output.1) }
    check("the guide has its sentences", said.count > 40)
    for one in said { check("the guide's “\(one)”", read(one) != nil) }
    for one in guide.components(separatedBy: "## Jobs").last?.matches(of: #/- "([^"]+)"/#) ?? [] { check("“\(one.output.1)” is a job", read(String(one.output.1)) == nil) }
} else { check("docs/what-to-say.md is there", false) }
check("emptying needs a yes", Action.emptyTrash.needsYes && !Action.lock.needsYes)

// MARK: Ideas

let ideas = Shelf.all.flatMap(\.ideas)
for idea in ideas { check("“\(idea.words)” is four words at most", idea.words.isBrief); check("\(idea.symbol) is a symbol", NSImage(systemSymbolName: idea.symbol, accessibilityDescription: nil) != nil) }
for shelf in Shelf.all(after: ["Mute"]) { check("\(shelf.symbol) is a symbol", NSImage(systemSymbolName: shelf.symbol, accessibilityDescription: nil) != nil) }
check("no idea twice", Set(ideas.map(\.words)).count == ideas.count)
let jobIdeas = ["Tidy my desktop", "Screenshots to PDF", "Sum up this page", "Compare my open tabs", "Run my tests", "What changed today?", "Is the build green?", "Push my branch"]
for idea in ideas { check("“\(idea.words)” \(jobIdeas.contains(idea.words) ? "is a job" : "happens at once")", (read(idea.words) == nil) == jobIdeas.contains(idea.words)) }
// The phone moves through them with the same Browse as the island.
var browse = Browse(after: ["Mute"])
check("what you asked before is the first shelf", browse.picked.words == "Mute" && browse.along == 0)
check("one step across", browse.look(across: 1) && browse.picked.words == "Tidy my desktop" && browse.way == 1)
check("and back", browse.look(across: -1) && browse.picked.words == "Mute" && browse.way == -1)
check("back past the first one is out", !browse.look(across: -1) && !browse.look(down: -1) && browse.picked.words == "Mute")
@MainActor func looking() {
    let brain = Brain(), island = Island(brain: brain)
    check("a closed island has no ideas", !island.look(down: 1) && island.spot == nil)
    island.isHeld = true
    check("back does nothing in a plain field", !island.look(across: -1) && !island.look(down: -1) && island.spot == nil)
    island.send()
    check("Return on nothing opens the ideas, and asks nothing", island.idea?.words == "Tidy my desktop" && brain.turns.isEmpty)
    island.send()
    check("and a hasty second one sends nothing", island.idea?.words == "Tidy my desktop" && brain.turns.isEmpty)
    island.look(down: -1)
    check("down opens the ideas", island.look(down: 1) && island.idea?.words == "Tidy my desktop")
    island.look(down: 1)
    check("down goes on", island.idea?.words == "Screenshots to PDF")
    for _ in 0..<9 { island.look(down: 1) }
    check("and stops at the last", island.idea?.words == "Empty the trash")
    island.look(across: 1)
    check("across starts at the top", island.idea?.words == "Sum up this page")
    for _ in 0..<9 { island.look(across: 1) }
    check("and stops at the last shelf", island.idea?.words == "Take a screenshot")
    island.draft = "h"
    check("typing puts them away", island.spot == nil && !island.look(down: 1))
    island.draft = ""
    island.look(across: 1); island.look(across: -1)
    check("back past the first one too", island.spot == nil)
    brain.ask("what's 6 times 7?")
    check("an answer has no ideas", !island.look(down: 1))
    brain.show(nil)
    island.look(down: 1)
    check("what you asked comes first", island.idea?.words == "what's 6 times 7?")
    island.send()
    check("and goes again", brain.turns.count == 2 && brain.turns.last?.answer == "42" && island.spot == nil && brain.asked == ["what's 6 times 7?"])
    brain.fresh()
    check("a fresh start forgets it", brain.asked.isEmpty)
}

// MARK: Sums

for (sum, answer) in [("what's 16 times 5?", "80"), ("12 x 7", "84"), ("20% of 50", "10"), ("(2+3)*4", "20"), ("square root of 144", "12"), ("1,200 / 5", "240"), ("-2^2", "-4")] { check(sum, read(sum) == .answer(answer)) }
for no in ["2026-12-26", "555-123-4567", "42", "1/0"] { check("\(no) isn't a sum", Sums.answer(no) == nil) }

// MARK: The private line

func fails(_ work: () throws -> Void) -> Bool { do { try work(); return false } catch { return true } }
do {
    let invite = Invite.fresh(mac: "Test Mac & co", port: 47872, hosts: ["192.168.1.4", "100.64.0.2"])
    check("the link holds everything", Invite(link: invite.link) == invite)
    let far = Invite.fresh(mac: "Ada + Bo & co", port: 47872, hosts: ["192.168.1.4"], site: "https://perch.link", room: String(repeating: "a1", count: 32))
    check("so does the one for the web", Invite(link: far.link) == far && far.link.absoluteString.hasPrefix("https://perch.link/#"))
    check("where the key stays behind the #", far.link.query() == nil && far.link.fragment()?.contains("k=") == true && !far.link.absoluteString.contains("+"))
    check("a short key is no key", Invite(link: URL(string: "perch://pair?d=\(invite.device)&k=AAAA&m=x&p=1")!) == nil)
    for no in ["http://perch.link", "http://127.0.0.1.example.com", "ftp://perch.link", "https://me@perch.link", "perch", ""] { check("\(no.isEmpty ? "nothing" : no) is no web app", Invite.site(no) == nil) }
    check("a web address is tidied", Invite.site(" https://Perch.link/some/page#x\n") == "https://perch.link")
    check("a code from an open page is refused", Invite(link: URL(string: far.link.absoluteString.replacing("https:", with: "http:"))!) == nil)
    let room = String(repeating: "ab", count: 32), typed = Invite.typed("234567ACEHKX", mac: "Mac", port: 1, hosts: [], site: nil, room: room)
    check("twelve signs make the same key as in line.js", typed?.device == "54AACBFB-AE69-0334-BADF-00575820F91A" && typed?.key.base64EncodedString() == "ePkOn/hTqYrWb+Q0YIbhUnEvux1lYBLlIsPepgVxmFk=")
    check("a code can be typed as it comes", Invite.code(" 2345 67ac-ehkx ") == "234567ACEHKX" && Invite.code("234567ACEHK") == nil && Invite.code("234567ACEHK0") == nil)
    let blank = #"<meta name="perch" data-site="" data-room="" data-mac="">"#
    check("the Charm's page learns where to go", Phones.page(blank, site: "https://perch.link", room: room, mac: "Ada's <Mac>\"") == #"<meta name="perch" data-site="https://perch.link" data-room="\#(room)" data-mac="Adas Mac">"#)
    check("and never anywhere odd", Phones.page(blank, site: "https://a.b\" onload=\"", room: room, mac: "") == nil && Phones.page(blank, site: "https://perch.link", room: "x", mac: "") == nil)
    let lens = Phones.lens(site: "https://perch.link", room: room)
    check("glasses learn where to go, and get no key", lens == "fb-viewapp://web_app_deep_link?appName=Perch&appUrl=https%3A%2F%2Fperch.link%2Fglasses%2F%3Fr%3D\(room)")
    check("other links are ignored", Invite(link: URL(string: "https://pair?d=1")!) == nil)

    let phone = Handshake.Phone(device: invite.device, key: invite.key)
    let (answer, made) = try Handshake.answer(phone.hello, key: invite.key)
    var mac = made, there = try phone.finish(answer)
    let one = try there.seal(Data("hello".utf8)), two = try there.seal(Data("hello".utf8))
    check("the same words never look the same", one != two)
    check("it opens", try mac.open(one) == Data("hello".utf8))
    check("not twice", fails { _ = try mac.open(one) })
    check("the next one still opens", try mac.open(two) == Data("hello".utf8))
    var changed = try there.seal(Data("lock".utf8))
    changed[0] ^= 1
    check("not when it was changed", fails { _ = try mac.open(changed) })
    let back = try mac.seal(Data("hi".utf8))
    check("not in the wrong direction", fails { var copy = mac; _ = try copy.open(back) })
    check("and back", try there.open(back) == Data("hi".utf8))

    let wrong = Invite.fresh(mac: "", port: 0, hosts: []).key
    check("a wrong key is refused", fails { _ = try Handshake.answer(Handshake.Phone(device: invite.device, key: wrong).hello, key: invite.key) })
    check("a false Mac is refused", fails {
        let phone = Handshake.Phone(device: invite.device, key: invite.key), other = Handshake.Phone(device: invite.device, key: wrong)
        let (answer, _) = try Handshake.answer(other.hello, key: wrong)
        _ = try phone.finish(answer)
    })

    var framer = Framer(limit: 100)
    let stream = Framer.frame(Data("one".utf8)) + Framer.frame(Data()) + Framer.frame(Data("two".utf8))
    var got: [String] = []
    for byte in stream { framer.add(Data([byte])); while let next = try framer.next() { got.append(String(decoding: next, as: UTF8.self)) } }
    check("cut into messages, a byte at a time", got == ["one", "", "two"])
    framer.add(Framer.frame(Data(count: 101)))
    check("too big is refused", fails { _ = try framer.next() })
} catch { check("the private line: \(error)", false) }

// MARK: Glasses

do {
    let push = Card(title: "Send it?", detail: "To Ada, in Mail", from: "Claude"), job = Turn(ask: "make the PDF"), other = UUID()
    var one = Whisper(), state = MacState()
    state.turns = [Turn(ask: "old", answer: "Old news", state: .done), job]
    check("what was over stays quiet", one.follow(state).isEmpty)
    check("two taps listen", one.talk() == [.hush, .listen])
    check("what you said goes to the Mac, and comes back in your ear", one.heard("Fix the test") == [.ask("Fix the test"), .say("Fix the test. On it.")])
    check("silence is nothing", one.heard("  ").isEmpty)
    check("stop stops the job", one.heard("Stop.", working: job.id) == [.stop(job.id)])
    state.cards = [push]
    let question = Whisper.Act.say("Send it? To Ada, in Mail. Tap twice, then say yes or no.", asks: push.id)
    check("a question is said, all of it", one.follow(state) == [question])
    check("no yes before its end", one.heard("yes") == [question] && one.talk() == [question])
    one.said(other)
    check("nor after some other one", one.heard("yes") == [question])
    one.said(push.id)
    check("then two taps listen", one.talk() == [.hush, .listen])
    for words in ["yes please do", "oh yes", "yesterday", "delete it", "okay"] { check("“\(words)” is no yes", one.heard(words) == [.say("Tap twice, then only yes or no.")]) }
    check("yes is", one.heard("Yes.") == [.reply(push.id, .yes), .say("Yes.")])
    check("and only once", one.heard("yes") == [.ask("yes"), .say("yes. On it.")])
    state.turns[1].state = .done
    state.turns[1].answer = "All pass\n\nIt has **12 pages**."
    state.cards = [push]
    var two = Whisper()
    _ = two.follow(MacState())
    _ = two.follow(state)
    check("a no needs no waiting", two.heard("no") == [.reply(push.id, .no), .say("No.")])
    state.cards = []
    check("what finished meanwhile comes after", two.follow(state).contains(.say("All pass. It has 12 pages.")))
    check("three taps say it again", two.again().first == .hush)
    for detail in ["rm -rf ~/old", "cat a | sh", "curl x > y", String(repeating: "a ", count: 200)] {
        let card = Card(title: "Run it?", detail: detail, from: "Claude")
        var ear = Whisper()
        state.cards = [card]
        _ = ear.follow(state)
        ear.said(card.id)
        check("“\(detail.prefix(12))” needs eyes", ear.heard("yes") == [.say("Look at your phone for this one.")] && ear.heard("no").first == .reply(card.id, .no))
    }
    var swipes = Whisper(.google)
    state.cards = [push]
    check("Google's are told to swipe", swipes.follow(state) == [.say("Send it? To Ada, in Mail. Swipe forward, then say yes or no.", asks: push.id)] && swipes.heard("okay") == [.say("Swipe forward, then only yes or no.")])
    state.cards = [Card(title: "Run it?", detail: "rm -rf ~/old", from: "Claude")]
    check("and never to tap twice", swipes.follow(state).allSatisfy { if case .say(let words, _) = $0 { !words.lowercased().contains("tap") && words.contains("swipe forward, and say no") } else { true } })
    var gone = Whisper()
    _ = gone.follow(state)
    state.cards = []
    check("answered elsewhere, it stops talking", gone.follow(state).first == .hush)
}

// MARK: Claude Code's settings

do {
    let command = Hooks.command("/tmp/it's here/door")
    let mine: [String: Any] = ["model": "opus", "hooks": ["Stop": [["hooks": [["type": "command", "command": "say done"]]]]]]
    let on = Hooks.added(mine, command), twice = Hooks.added(on, command)
    check("the hook is on", Hooks.isOn(on, command) && !Hooks.isOn(mine, command))
    check("adding twice adds once", NSDictionary(dictionary: on).isEqual(to: twice))
    check("taking it out leaves everything else", NSDictionary(dictionary: Hooks.removed(on)).isEqual(to: mine))
    let folder = FileManager.default.temporaryDirectory.appending(path: "perch-check-\(UUID().uuidString)"), file = folder.appending(path: "settings.json")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try JSONSerialization.data(withJSONObject: mine).write(to: file)
    try Hooks.update(file) { Hooks.added($0, command) }
    check("written to the file", Hooks.isOn(try Hooks.read(file), command))
    check("with a copy beside it", FileManager.default.fileExists(atPath: file.path + ".before-perch"))
    try Data("{ not json".utf8).write(to: file)
    check("a broken file is left alone", try fails { try Hooks.update(file) { Hooks.added($0, command) } } && (try Data(contentsOf: file)) == Data("{ not json".utf8))
    let answer = try JSONSerialization.jsonObject(with: Hooks.answer(.no, suggestions: nil)) as? [String: Any]
    check("no means deny", ((answer?["hookSpecificOutput"] as? [String: Any])?["decision"] as? [String: Any])?["behavior"] as? String == "deny")
} catch { check("the settings: \(error)", false) }

// MARK: A real phone app and a real Mac app, over a real connection

final class Box: @unchecked Sendable { var home: Home?; var works = true }

@MainActor func until(_ name: String, _ seconds: Double = 6, _ done: () -> Bool) async {
    let end = Date.now.addingTimeInterval(seconds)
    while !done(), Date.now < end { try? await Task.sleep(for: .milliseconds(20)) }
    check(name, done())
}
@MainActor func together() async {
    let file = FileManager.default.temporaryDirectory.appending(path: "perch-check-\(UUID().uuidString)/phones.json")
    defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    let brain = Brain(), phones = Phones(brain: brain, file: file, door: 0, site: nil)
    phones.start()
    check("nobody added, nothing listens", phones.port == 0)
    phones.offer()
    await until("the Mac listens") { phones.port != 0 && phones.invite?.port == phones.port }
    guard var invite = phones.invite else { return check("a code to scan", false) }
    invite.hosts = ["127.0.0.1"]

    let box = Box(), vault = Vault(load: { box.home }, save: { box.home = $0; return box.works })
    let link = Link(vault: vault, name: "Test phone")
    link.pair(invite)
    await until("the phone gets in") { link.status == .on }
    check("the Mac knows it", phones.all.map(\.name) == ["Test phone"] && phones.online.count == 1)
    check("the key from the picture is gone", box.home?.key != invite.key && phones.all.first?.key == box.home?.key && phones.invite == nil)
    let rights = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.posixPermissions] as? Int
    check("the keys are for the owner alone", rights == 0o600)

    link.send(.ask("what's 16 times 5?"))
    await until("a question gets its answer") { link.state.turns.last?.answer == "80" }
    check("and the island shows it", brain.current?.fromPhone == true)
    check("Shortcuts gets it too", await link.answer("what's 6 times 7?") == "42")

    let asked = Task { await brain.wants("Run this command?", "rm -rf build", always: true) }
    await until("a card reaches the phone") { link.state.cards.first?.detail == "rm -rf build" }
    if let card = link.state.cards.first { link.send(.reply(card: card.id, .always)) }
    check("and the answer reaches the Mac", await asked.value == .always)
    await until("then the card is gone") { link.state.cards.isEmpty }

    link.stop()
    await until("the Mac sees it leave") { phones.online.isEmpty }
    link.start()
    await until("it comes back by itself") { link.status == .on }

    let thief = Link(vault: Vault(load: { nil }, save: { _ in true }), name: "Thief")
    thief.pair(invite)
    await until("a used code opens nothing", 25) { thief.status == .refused }
    check("and the thief isn't in", phones.all.count == 1 && thief.state.turns.isEmpty)
    thief.stop()

    // Junk on the door doesn't bother anybody.
    let again = Phones(brain: brain, file: file, door: 0, site: nil)
    check("phones are remembered", again.all == phones.all)
    for kind in [Kind.glasses, .charm, .board] {
        phones.offer(kind, code: "234567ACEHKX")
        check("no web app, no \(kind.rawValue)", !phones.isExpecting && phones.invite == nil)
    }
    if let id = phones.all.first?.id { phones.remove(id) }
    await until("a removed phone is out") { link.status != .on }
    check("and nothing listens any more", phones.online.isEmpty)
    link.stop()
}
/// Somebody with a line of their own, who does what they like on it.
@MainActor final class Stranger {
    let line: Cable
    private(set) var got = Data(), isOver = false, isOpen = false
    init(_ port: UInt16) {
        line = Cable(NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp))
        line.opened = { [weak self] in self?.isOpen = true }
        line.got = { [weak self] in self?.got.append($0) }
        line.over = { [weak self] _ in self?.isOver = true }
        line.start()
    }
    func next() -> Data? { var framer = Framer(limit: 1 << 20); framer.add(got); return try? framer.next() }
}
/// Every way in that shouldn't work, tried on the real Mac app.
@MainActor func breakIn() async {
    let file = FileManager.default.temporaryDirectory.appending(path: "perch-check-\(UUID().uuidString)/phones.json")
    defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    let brain = Brain(), phones = Phones(brain: brain, file: file, door: 0, site: nil)
    func code() async -> Invite? {
        phones.offer()
        for _ in 0..<200 where phones.port == 0 || phones.invite?.port != phones.port { try? await Task.sleep(for: .milliseconds(20)) }
        var invite = phones.invite
        invite?.hosts = ["127.0.0.1"]
        return invite
    }
    func phone(_ name: String, _ invite: Invite) -> Link {
        let box = Box(), link = Link(vault: Vault(load: { box.home }, save: { box.home = $0; return true }), name: name)
        link.pair(invite)
        return link
    }

    guard let first = await code() else { return check("a code to break", false) }
    let one = phone("First", first), two = phone("Second", first)
    await until("one code, two phones: one gets in") { phones.all.count == 1 && (one.status == .on) != (two.status == .on) }
    await until("and the other is told no", 25) { one.status == .refused || two.status == .refused }
    check("still only one", phones.all.count == 1 && (one.status == .on) != (two.status == .on))
    check("and the Mac says who came", brain.turns.first?.headline.hasSuffix("added") == true)
    let mine = one.status == .on ? one : two
    one === mine ? two.stop() : one.stop()

    let junk = Stranger(phones.port), quiet = Stranger(phones.port), huge = Stranger(phones.port)
    await until("a door opens for anybody") { junk.isOpen && quiet.isOpen && huge.isOpen }
    junk.line.send(Framer.frame(Data("GET / HTTP/1.1".utf8)))
    huge.line.send(Data([0x7F, 0xFF, 0xFF, 0xFF]) + Data(count: 4000))
    await until("junk is shown out") { junk.isOver && junk.got.isEmpty }
    await until("so is something huge") { huge.isOver && huge.got.isEmpty }
    await until("and somebody who says nothing", 10) { quiet.isOver && quiet.got.isEmpty }

    // Somebody who knows the key, to see what the Mac does with bad messages.
    guard let second = await code() else { return check("a second code", false) }
    let hand = Handshake.Phone(device: second.device, key: second.key), honest = Stranger(phones.port)
    await until("a door for the next one") { honest.isOpen }
    let hello = Framer.frame((try? JSONEncoder().encode(hand.hello)) ?? Data())
    honest.line.send(hello)
    await until("the Mac proves itself") { honest.next() != nil }
    guard let answer = honest.next().flatMap({ try? JSONDecoder().decode(Hello.self, from: $0) }), var line = try? hand.finish(answer) else { return check("a line of our own", false) }
    let order = Parcel.words((try? JSONEncoder().encode(FromPhone.ask("what's 9 times 9?"))) ?? Data())
    let before = brain.turns.count
    if let sealed = try? line.seal(order.data) { honest.line.send(Framer.frame(sealed)) }
    await until("an order before the welcome is refused") { honest.isOver }
    check("and nothing was done", brain.turns.count == before)

    let echo = Stranger(phones.port)
    await until("a door for the echo") { echo.isOpen }
    echo.line.send(hello)
    if let sealed = try? line.seal(order.data) { echo.line.send(Framer.frame(sealed)) }
    await until("a recorded visit opens nothing") { echo.isOver }
    check("and nothing was done then", brain.turns.count == before)
    phones.withdraw()
    let late = phone("Late", second)
    await until("a code that ran out opens nothing", 25) { late.status == .refused }
    late.stop()

    check("the first phone never noticed", mine.status == .on && phones.all.count == 1)
    if let id = phones.all.first?.id { phones.remove(id) }
    await until("a removed phone is out at once", 2) { mine.status != .on }
    mine.stop()
    phones.stop()
}
/// An ESP32 that was let in, in the hands of somebody who writes their own firmware.
@MainActor final class Board {
    let door: Stranger
    private var line: Line?, taken = 0
    private(set) var state: MacState?
    init(_ port: UInt16) { door = Stranger(port) }
    func enter(_ device: String, _ key: Data) async -> Bool {
        for _ in 0..<100 where !door.isOpen { try? await Task.sleep(for: .milliseconds(20)) }
        let hand = Handshake.Phone(device: device, key: key)
        door.line.send(Framer.frame((try? JSONEncoder().encode(hand.hello)) ?? Data()))
        for _ in 0..<100 where door.next() == nil { try? await Task.sleep(for: .milliseconds(20)) }
        guard let answer = door.next().flatMap({ try? JSONDecoder().decode(Hello.self, from: $0) }) else { return false }
        (line, taken) = (try? hand.finish(answer), 1)
        say(.hello(name: "ESP32"))
        for _ in 0..<100 where state == nil { read(); try? await Task.sleep(for: .milliseconds(20)) }
        return state != nil
    }
    func say(_ words: FromPhone) {
        guard let body = try? JSONEncoder().encode(words), let sealed = try? line?.seal(Parcel.words(body).data) else { return }
        door.line.send(Framer.frame(sealed))
    }
    @discardableResult func read() -> MacState? {
        var framer = Framer(limit: 1 << 20), at = 0
        framer.add(door.got)
        while let one = try? framer.next() {
            at += 1
            guard at > taken else { continue }
            taken = at
            if let clear = try? line?.open(one), case .words(let body)? = Parcel(clear), case .state(let new)? = try? JSONDecoder().decode(FromMac.self, from: body) { state = new }
        }
        return state
    }
}
@MainActor func board() async {
    let file = FileManager.default.temporaryDirectory.appending(path: "perch-check-\(UUID().uuidString)/phones.json")
    try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    let device = UUID().uuidString, other = UUID().uuidString, key = Invite.fresh(mac: "", port: 0, hosts: []).key, word = key.base64EncodedString()
    try? Data("""
        [{"id":"\(device)","name":"Desk","key":"\(word)","seen":0,"isBoard":true},{"id":"\(other)","name":"Phone","key":"\(word)","seen":0}]
        """.utf8).write(to: file)
    let brain = Brain(), phones = Phones(brain: brain, file: file, door: 0, site: nil)
    var ears: [Bool?] = []
    phones.listen = { ears.append($0) }
    phones.hearing = { "put today's screenshots" }
    check("an ESP32 is remembered as one", phones.all.map(\.kind) == [.board, .phone])
    phones.start()
    await until("a door for the ESP32") { phones.port != 0 }
    brain.turns = [Turn(ask: "my secret plans", answer: "**Done and sent**\n\nIt went to Ada.", state: .done, files: ["/Users/me/plan.pdf"])]
    let one = Board(phones.port)
    check("it gets in with its key", await one.enter(device, key))
    let seen = one.state ?? MacState()
    check("it hears the answer", seen.turns.first?.answer == "Done and sent\n\nIt went to Ada.")
    check("and nothing else about this Mac", seen.apps.isEmpty && seen.battery == nil && seen.playing == nil && !seen.canSee && seen.turns.count == 1 && seen.turns[0].ask.isEmpty && seen.turns[0].files.isEmpty && seen.hearing == nil)

    one.say(.listen(true))
    await until("holding it opens the Mac's ears") { ears == [true] }
    await until("it shows what the Mac hears") { one.read()?.hearing == "put today's screenshots" }
    let two = Board(phones.port)
    check("a second one gets in", await two.enter(device, key))
    two.say(.listen(true))
    two.say(.listen(false))
    try? await Task.sleep(for: .milliseconds(400))
    check("but can't end or overhear the first one's", ears == [true] && two.read()?.hearing == nil)
    one.say(.listen(false))
    await until("letting go sends it") { ears == [true, false] }
    one.say(.listen(true))
    await until("it listens again") { ears.count == 3 }
    one.door.line.close()
    await until("a lost line is never sent") { ears.count == 4 && ears[3] == nil }

    let small = Task { await brain.wants("Push it?", "git push -u origin fix-login") }
    await until("a small question arrives whole") { two.read()?.cards.first?.detail == "git push -u origin fix-login" }
    if let card = two.state?.cards.first { two.say(.reply(card: card.id, .yes)) }
    check("a held yes counts", await small.value == .yes)
    let long = Task { await brain.wants("Run this?", "echo hello " + String(repeating: "and so on ", count: 60) + "; rm -rf ~") }
    await until("a long one arrives empty") { two.read()?.cards.first?.detail == "" }
    guard let card = brain.cards.first else { return check("a long question", false) }
    two.say(.reply(card: card.id, .yes))
    try? await Task.sleep(for: .milliseconds(500))
    check("and can't get a yes from there", brain.cards.contains(card))
    two.say(.reply(card: card.id, .no))
    check("only a no", await long.value == .no)

    let before = brain.turns
    for (name, words) in [("ask", .ask("what's 9 times 9?")), ("type", .type("hi")), ("press a key", .press(key: "return", with: [])), ("click", .touch(.click(right: false, count: 1))), ("watch the screen", .watch(width: 400)), ("forget everything", .fresh), ("say always", .reply(card: UUID(), .always))] as [(String, FromPhone)] {
        let bad = Board(phones.port)
        guard await bad.enter(device, key) else { check("one more ESP32", false); continue }
        bad.say(words)
        await until("an ESP32 that tries to \(name) is shown out") { bad.door.isOver }
    }
    check("and nothing was done", brain.turns == before)
    let phone = Board(phones.port), count = ears.count
    check("a phone gets in", await phone.enter(other, key))
    phone.say(.listen(true))
    await until("a phone can't use the Mac's ears") { phone.door.isOver && ears.count == count }
    phones.stop()
}
/// Jobs with a stand-in for Claude Code: many at once, corrected, stopped, and picked up after a fall.
@MainActor func jobs() async {
    let folder = FileManager.default.temporaryDirectory.appending(path: "perch-check-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    Claude.place = folder.resolvingSymlinksInPath()
    Claude.standIn = FileManager.default.currentDirectoryPath + "/Mac/stand-in.py"
    let brain = Brain()
    brain.ask("please wait for me")
    guard let first = brain.current?.id else { return check("a job starts", false) }
    await until("a job gets going") { brain.current?.step == "Waiting" }
    brain.ask("tidy my notes")
    let second = brain.current?.id
    await until("another one finishes beside it") { brain.turns.last?.answer == "Did it: tidy my notes" }
    check("and the first goes on", brain.working.map(\.id) == [first] && brain.others.map(\.id) == [first])
    check("a finished job is news", brain.landed == 1 && second.map { brain.unseen.contains($0) } == true)
    brain.ask("make it blue", following: first)
    await until("words said mid-job reach it") { brain.turns.first { $0.id == first }?.answer == "You said: make it blue" }
    brain.ask("and now green please", following: first)
    await until("a follow-up goes to the same worker") { brain.current?.answer == "Did it: and now green please" }
    check("without a second one", !brain.isJob(first) && brain.turns.count == 3)
    brain.ask("fall over once")
    await until("a job cut off picks itself up") { brain.current?.answer == "Picked it up again." }
    brain.ask("wait for me again")
    await until("one more to stop") { brain.current?.step == "Waiting" }
    brain.stop()
    check("stop stops it", brain.current?.state == .stopped && !brain.isWorking)
    brain.show(nil)
    check("home lists the last jobs, and the one not seen yet", brain.others.count == 4)
    let told = Turn(ask: "", answer: "**$47.20 in November**\n\nMost of it was the train.", state: .done), long = Turn(ask: "", answer: "Everything is where it was before you asked.", state: .done)
    check("four words at most", told.headline == "$47.20 in November" && told.more == "Most of it was the train." && long.headline == "Done" && long.more == long.answer)
    check("a long question hides behind a short one", Card(title: "Would you like me to send this now?", detail: "Hi", from: "Claude").headline == "Go ahead?")
    for (name, input) in [("Bash", ["description": "Adding up every single one of the numbers"]), ("mcp__mac__look", ["app": "Visual Studio Code Insiders"]), ("mcp__mac__do", ["sentence": "put chrome left and slack right"])] { check("\(name) fits in four words", Claude.step(name, input).1.isBrief) }
    for words in ["Send", "Send Message", "Buy now", "Place your order", "Delete…", "Pay $20", "Submit", "Move to Trash", "Move to the Bin", "Install", "Reset…", "Allow", "Löschen", "Envoyer", "Comprar ahora"] { check("“\(words)” needs a yes", Reach.isDanger(words)) }
    for words in ["Sender", "Search", "Save", "Sign in", "Next", "Payments", "Orders", "Installed", "Trash", "Allowance", "Pagina"] { check("“\(words)” doesn't", !Reach.isDanger(words)) }
    // What a page could talk a job into.
    for (asked, age, same, press, fine) in [("Send it?", 5.0, true, "Send", true), ("Send it?", 5, true, "Delete", false), ("Delete the draft?", 5, true, "Delete", true), ("Send it?", 5, false, "Send", false), ("Send it?", 500, true, "Send", false)] {
        check("a yes to “\(asked)” \(fine ? "covers" : "doesn't cover") \(press)\(same ? "" : " in another window")\(age > 120 ? " much later" : "")", Reach.covers(asked, age, isSameWindow: same, press) == fine)
    }
    for app in ["com.apple.Terminal", "com.googlecode.iterm2", "com.apple.ScriptEditor2"] { check("words are commands in \(app)", Reach.runs(app)) }
    for app in ["com.apple.Notes", "", nil] { check("and not in \(app ?? "nothing")", !Reach.runs(app)) }
    for (key, with, starts) in [("Return", [], true), ("enter", ["shift"], true), ("j", ["ctrl"], true), ("v", ["cmd"], true), ("c", ["ctrl"], false), ("up", [], false), ("c", ["cmd", "ctrl"], true)] as [(String, [String], Bool)] { check("\((with + [key]).joined(separator: "+")) in a terminal", Reach.starts(key, with: with) == starts) }
    let button = CGRect(x: 100, y: 0, width: 200, height: 60)
    check("no job presses Perch's own yes", Reach.isOurs(CGPoint(x: 150, y: 40), [button]) && Reach.isOurs(CGPoint(x: 100, y: 0), [button]) && !Reach.isOurs(CGPoint(x: 150, y: 90), [button]) && !Reach.isOurs(CGPoint(x: 1, y: 1), []))
    for (all, at, length, out) in [("Hello world", 6, 5, "Hello Perch"), ("ab", 1, 0, "aPerchb"), ("👍 ok", 3, 2, "👍 Perch"), ("end", 3, 0, "endPerch"), ("odd", 9, 2, "oddPerch")] { check("words land where the cursor is in “\(all)”", Reach.splice("Perch", into: all, at: at, length) == out) }
    // Saying stop.
    for (words, halt) in [("Stop.", .one), ("Perch, stop that please", .one), ("never mind", .one), ("stop everything", .all), ("stop the music", nil), ("stop at the shop on the way", nil), ("cancel my subscription", nil)] as [(String, Sentence.Halt?)] { check("“\(words)” \(halt == nil ? "is a job" : "stops")", Sentence.halt(words) == halt) }
    let before = brain.turns.count
    brain.ask("wait for me one"); brain.ask("wait for me two")
    let pair = brain.turns.suffix(2).map(\.id)
    await until("two jobs run") { brain.working.count == 2 && brain.working.allSatisfy { $0.step == "Waiting" } }
    brain.show(pair[0]); brain.ask("stop")
    check("stop said aloud stops the one on show", brain.working.map(\.id) == [pair[1]] && brain.turns.first { $0.id == pair[0] }?.state == .stopped)
    check("and starts no job called stop", brain.turns.count == min(before + 2, 30))
    brain.ask("wait for me three"); brain.ask("stop everything")
    check("stop everything does", !brain.isWorking)
    brain.ask("stop")
    check("with nothing running it says so", brain.current?.answer == "Nothing is running" && brain.current?.state == .done)
    // Hearing, and the first page.
    let names = Ear.hints(open: ["Figma", "perch", "Safari"], all: ["safari", "figma", "zed"] + (0..<200).map { "app \($0)" })
    check("it expects what's open first", Array(names.prefix(4)) == ["Perch", "Figma", "Safari", "zed"] && names.count == 100)
    check("another microphone keeps the words so far", Ear.joined("book a table", "for two") == "book a table for two" && Ear.joined("", "hi") == "hi" && Ear.joined("hi", "") == "hi")
    for (met, had, has, back) in [(false, [false, false], [false, false], true), (true, [true, true], [true, false], true), (true, [false, false], [false, false], false), (true, [true, true], [true, true], false)] { check("the first page \(back ? "comes back" : "stays away")", Passes.isMissing(met: met, had: had, has: has) == back) }
    check("links are told apart", Claude.links(in: "See https://a.com/x?q=1, and <https://b.org/>.") == ["https://a.com/x?q=1", "https://b.org"])
    brain.ask("leave a mess")
    guard let messy = brain.current?.id else { return check("a job makes files", false) }
    await until("a job says what it left") { brain.current?.mess == Mess(files: 2) }
    let made = { brain.current?.files.map { URL(filePath: $0).lastPathComponent } }
    let report = Claude.folder.appending(path: "report.txt"), there = { FileManager.default.fileExists(atPath: report.path) }
    check("and shows what it made", made() == ["report.txt"])
    check("delete works", await brain.tidy(messy, .files) == nil && !there() && brain.current?.mess == Mess(undo: true) && made() == [])
    check("undo brings it all back", await brain.tidy(messy, .undo) == nil && there() && brain.current?.mess == Mess(files: 2) && made() == ["report.txt"])
    check("a folder came back whole", FileManager.default.fileExists(atPath: Claude.folder.appending(path: "scraps/more/one.txt").path))
    check("another job's files aren't touched", brain.turns.filter { $0.id != messy }.allSatisfy { $0.mess == nil })
    for (asked, shown, same) in [("https://youtube.com", "https://www.youtube.com/", true), ("https://youtube.com", "https://www.youtube.com/watch?v=1", false), ("https://a.com/x", "https://a.com/x?ref=2", true), ("https://a.com/x", "https://a.com/xyz", false), ("https://a.com/x", "https://b.com/x", false)] {
        check("\(shown) \(same ? "is" : "isn't") the tab for \(asked)", Tabs.isSame(asked, shown) == same)
    }
    brain.stopAll()
}
/// The phone far from home, through the real relay. Phone/together.sh says where that is.
@MainActor func around(_ site: String) async {
    let file = FileManager.default.temporaryDirectory.appending(path: "perch-check-\(UUID().uuidString)/phones.json")
    defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    let brain = Brain(), phones = Phones(brain: brain, file: file, door: 0, site: nil)
    check("a page that isn't a web app is refused", await !phones.move(to: site + "0") && phones.site == nil)
    check("the web app is recognised", await phones.move(to: site + "/#whatever") && phones.site == site)
    phones.offer()
    try? await Task.sleep(for: .seconds(1))
    guard let invite = phones.invite, let scanned = Invite(link: invite.link) else { return check("a code for the web", false) }
    let box = Box(), link = Link(vault: Vault(load: { box.home }, save: { box.home = $0; return true }), name: "Far phone")
    link.isFar = true
    link.pair(scanned)
    await until("a phone far away gets in", 20) { link.status == .on }
    link.send(.ask("what's 16 times 5?"))
    await until("and gets its answer") { link.state.turns.last?.answer == "80" }
    link.stop()
    await until("the Mac sees it leave") { phones.online.isEmpty }
    link.start()
    await until("and come back", 20) { link.status == .on }
    phones.stop()
    await until("no Mac, nobody home", 20) { link.status == .away || link.status == .looking }
    phones.start()
    await until("they find each other again", 40) { link.status == .on }
    link.stop()

    // A Charm: its page comes from somewhere else, and its key from the code it shows.
    func knock() async -> Bool {
        var ask = URLRequest(url: Socket.room(invite.room ?? "", at: site)!)
        ask.setValue("https://charm.example", forHTTPHeaderField: "Origin")
        let line = URLSession.shared.webSocketTask(with: ask)
        line.resume()
        defer { line.cancel() }
        for _ in 0..<60 where line.response == nil { try? await Task.sleep(for: .milliseconds(50)) }
        return (line.response as? HTTPURLResponse)?.statusCode == 101
    }
    check("a page from elsewhere can't knock", await !knock())
    phones.offer(.charm, code: "234567ACEHK")
    check("half a code invites nobody", !phones.isExpecting && phones.invite == nil)
    phones.offer(.charm, code: "2345 67ac ehkx")
    guard phones.isExpecting, let shown = Invite.typed("234567ACEHKX", mac: "Mac", port: 0, hosts: [], site: site, room: invite.room ?? "") else { return check("a code to type", false) }
    try? await Task.sleep(for: .seconds(1))
    check("it can while a Charm is welcome", await knock())
    let pocket = Box(), charm = Link(vault: Vault(load: { pocket.home }, save: { pocket.home = $0; return true }), name: "Muse Charm")
    charm.isFar = true
    charm.pair(shown)
    await until("the code it shows lets a Charm in", 20) { charm.status == .on && !phones.isExpecting }
    for one in phones.all { phones.remove(one.id) }
    phones.offer()
    try? await Task.sleep(for: .seconds(1))
    check("and with it gone, the door is shut again", await !knock())
    charm.stop()

    // Glasses: their page comes from the meeting place itself, so no door opens for anybody else.
    phones.offer(.glasses, code: "ACEHKX234567")
    try? await Task.sleep(for: .seconds(1))
    check("glasses open no door for pages from elsewhere", await !knock())
    guard let sight = Invite.typed("ACEHKX234567", mac: "Mac", port: 0, hosts: [], site: site, room: invite.room ?? "") else { return check("a code on the lens", false) }
    let frame = Box(), lens = Link(vault: Vault(load: { frame.home }, save: { frame.home = $0; return true }), name: "Glasses")
    lens.isFar = true
    lens.pair(sight)
    await until("the code on the lens lets glasses in", 20) { lens.status == .on && phones.all.contains { $0.kind == .glasses } }
    lens.stop()
    let copy = Link(vault: Vault(load: { nil }, save: { _ in true }), name: "Over your shoulder")
    copy.isFar = true
    copy.pair(sight)
    // Long enough for a whole try. Being refused for good takes four of them.
    var wasIn = false
    for _ in 0..<80 { wasIn = wasIn || copy.status == .on; try? await Task.sleep(for: .milliseconds(100)) }
    check("that code opens nothing twice", !wasIn && phones.all.count == 1)
    copy.stop()
    phones.withdraw()

    // An ESP32: its page gets the invitation behind the #, and it comes in as what it is.
    phones.offer(.board)
    guard let desk = phones.invite, let page = phones.setup else { return check("a page for an ESP32", false) }
    check("the ESP32's page is ours, with the key behind the #", page.host() == "saitec.github.io" && page.path() == "/perch/esp32/" && page.query() == nil && page.fragment()?.contains("&s=http") == true)
    let drawer = Box(), it = Link(vault: Vault(load: { drawer.home }, save: { drawer.home = $0; return true }), name: "ESP32")
    it.isFar = true
    it.pair(desk)
    await until("an ESP32 gets in", 20) { it.status == .on && phones.all.contains { $0.kind == .board } }
    it.stop()
    phones.stop()
}
Task { @MainActor in
    looking()
    await together()
    await breakIn()
    await board()
    await jobs()
    if let site = ProcessInfo.processInfo.environment["PERCH_RELAY"] { await around(site) }
    print(bad == 0 ? "✓ All \(good) checks passed" : "\(bad) of \(good + bad) checks failed")
    exit(bad == 0 ? 0 : 1)
}
RunLoop.main.run()
