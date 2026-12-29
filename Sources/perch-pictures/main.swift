// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Draws every page of both apps to a folder of pictures, with made-up
//  things in them. `./build.sh pictures` runs it.

import AppKit
import CoreText
import PerchKit
import PerchMac
import PerchRemote
import PerchUI
import SwiftUI

@MainActor func draw(_ name: String, _ size: CGSize, scale: CGFloat = 2, light: Bool = false, settle: Double = 0.7, into folder: URL, _ view: some View) {
    let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
    (window.isReleasedWhenClosed, window.backgroundColor, window.isOpaque) = (false, .clear, false)
    window.appearance = NSAppearance(named: light ? .aqua : .darkAqua)
    let host = NSHostingView(rootView: AnyView(view.frame(width: size.width, height: size.height)))
    host.sizingOptions = []
    host.frame = CGRect(origin: .zero, size: size)
    window.contentView = host
    window.orderBack(nil)
    RunLoop.main.run(until: .now + settle)
    host.layoutSubtreeIfNeeded()
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
    rep.size = size
    host.cacheDisplay(in: host.bounds, to: rep)
    let file = folder.appending(path: name + ".png")
    try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? rep.representation(using: .png, properties: [:])?.write(to: file)
    window.close()
    if settle > 0.2 { print(file.lastPathComponent) }
}

/// A plain desk to put the island on.
struct Desk<Content: View>: View {
    var hasNotch = true
    @ViewBuilder let content: Content
    var body: some View {
        ZStack(alignment: .top) {
            Color(red: 0.80, green: 0.80, blue: 0.84)
            Rectangle().fill(.white.opacity(0.35)).frame(height: hasNotch ? 32 : 30)
            HStack { Text("Finder").bold(); Text("File"); Text("Edit"); Spacer(); Text("9:41") }.font(.system(size: 13)).foregroundStyle(.black).padding(.horizontal, 18).frame(height: 32)
            content
        }
    }
}

@MainActor func island(_ brain: Brain, hasNotch: Bool = true, open: Bool = true, ear: Ear? = nil, across: Int? = nil) -> some View {
    let island = Island(brain: brain, ear: ear)
    island.crown = hasNotch ? Crown(hasNotch: true, size: CGSize(width: 185, height: 32), drop: 0, middle: 0) : Crown(hasNotch: false, size: CGSize(width: 46, height: 24), drop: 3, middle: 0)
    island.isHeld = open
    if let across { island.look(down: 1); island.look(across: across) }
    return Desk(hasNotch: hasNotch) { IslandView(island: island, at: 2.4) }
}
/// The whole Mac, light and all.
@MainActor func mac(_ brain: Brain, open: Bool = false, near: Bool = false, far: Double = 1) -> some View {
    let island = Island(brain: brain)
    (island.crown, island.isHeld, island.isNear) = (Crown(hasNotch: true, size: CGSize(width: 185, height: 32), drop: 0, middle: 0), open, near)
    return Desk { ZStack { SkyView(island: island, at: 2.4, far: far); IslandView(island: island, at: 2.4) } }.clipShape(.rect(cornerRadius: 14, style: .continuous))
}
/// The moving parts of the film (docs/film), see-through, drawn by the apps' own code.
@MainActor func film(into folder: URL) {
    let screen = CGSize(width: 1280, height: 800), strip = CGSize(width: 520, height: 340), number = { (name: String, at: Int) in "\(name)-\(String(format: "%03d", at))" }
    // Light is soft, so half the size is plenty.
    func light(_ name: String, _ count: Int, _ brain: Brain, near: Bool = false, _ moment: (Double) -> (at: Double, far: Double)) {
        let island = Island(brain: brain)
        (island.crown, island.isNear) = (Crown(hasNotch: true, size: CGSize(width: 185, height: 32), drop: 0, middle: 0), near)
        for one in 0..<count { let now = moment(Double(one)); draw(number(name, one), screen, scale: 0.5, settle: 0.04, into: folder, SkyView(island: island, at: now.at, far: now.far)) }
    }
    func notch(_ name: String, _ brain: Brain, open: Bool = false, near: Bool = false, at: Double = 2.4, settle: Double = 1.5) {
        let island = Island(brain: brain)
        (island.crown, island.isHeld, island.isNear) = (Crown(hasNotch: true, size: CGSize(width: 185, height: 32), drop: 0, middle: 0), open, near)
        draw(name, strip, scale: 3, settle: settle, into: folder, IslandView(island: island, at: at))
    }
    // The result: a real file, so the island shows a real preview.
    let paper = URL.temporaryDirectory.appending(path: "Screenshots.pdf")
    var box = CGRect(x: 0, y: 0, width: 1280, height: 800)
    if let pages = CGContext(paper as CFURL, mediaBox: &box, nil) {
        for name in ["web-laptop", "mac-working", "mac-asking"] {
            guard let picture = NSImage(contentsOfFile: "docs/pictures/\(name).png")?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
            pages.beginPDFPage(nil)
            pages.draw(picture, in: box)
            pages.endPDFPage()
        }
        pages.closePDF()
    }
    let work = brain { $0.turns = [Turn(ask: busy.ask, step: busy.step, state: .working, trail: ["terminal.fill"])] }
    let ask = Card(title: "Send the PDF?", detail: "To Ada, in Mail: Screenshots.pdf, 12 pages", from: "Mail")
    let ready = Turn(ask: busy.ask, answer: "Sent to Ada\n\n12 pages, in Screenshots.pdf.", state: .done, files: [paper.path], mess: Mess(windows: 2, files: 1))
    let tidied = Turn(ask: busy.ask, answer: "Sent to Ada\n\n12 pages, in Screenshots.pdf.", state: .done, files: [paper.path], mess: Mess(files: 1))
    let smooth = { (x: Double) in x * x * (3 - 2 * x) }
    light("run", 36, work) { (2 + $0 / 30, smooth(($0 + 1) / 36)) }
    light("glow", 90, work) { (3.2 + $0 / 15, 1) }
    light("warm", 45, brain { $0.turns = [busy]; $0.cards = [ask] }) { (9.2 + $0 / 15, 1) }
    for one in 0..<60 { notch(number("busy", one), work, at: 3.2 + Double(one) / 15, settle: 0.04) }
    notch("rest", brain())
    notch("ask", brain { $0.turns = [busy]; $0.cards = [ask] }, near: true)
    notch("ready", brain { $0.turns = [ready]; $0.shown = ready.id }, open: true, settle: 5)
    notch("tidied", brain { $0.turns = [tidied]; $0.shown = tidied.id }, open: true, settle: 5)
}
/// What the notch costs while it's on screen: thousandths of a second of work, every second.
@MainActor func speed() {
    func spent() -> Double {
        var use = rusage()
        getrusage(RUSAGE_SELF, &use)
        let seconds = Double(use.ru_utime.tv_sec + use.ru_stime.tv_sec), rest = Double(use.ru_utime.tv_usec + use.ru_stime.tv_usec)
        return seconds * 1000 + rest / 1000
    }
    func cost(_ name: String, _ brain: Brain, open: Bool = true, light: Bool = false, ideas: Bool = false, steps: Bool = false) {
        let island = Island(brain: brain)
        (island.crown, island.isHeld) = (Crown(hasNotch: true, size: CGSize(width: 185, height: 32), drop: 0, middle: 0), open)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: light ? 1280 : 680, height: light ? 800 : 620), styleMask: .borderless, backing: .buffered, defer: false)
        (window.isReleasedWhenClosed, window.backgroundColor, window.isOpaque, window.level) = (false, .clear, false, .statusBar)
        window.contentView = NSHostingView(rootView: light ? AnyView(SkyView(island: island)) : AnyView(IslandView(island: island)))
        window.orderFrontRegardless()
        if ideas { island.look(down: 1) }
        RunLoop.main.run(until: .now + 2.5)
        let runs = (0..<3).map { _ in
            let before = spent()
            // Four steps a second, there and back.
            if steps { for one in 0..<8 { island.look(across: one % 4 < 2 ? 1 : 0, down: one % 4 < 2 ? 0 : 1); if one == 3 { island.look(across: -2) }; RunLoop.main.run(until: .now + 0.25) }; island.look(across: -2) } else { RunLoop.main.run(until: .now + 2) }
            return (spent() - before) / 2
        }.sorted()
        print("speed", name, String(format: "%.1f", runs[1]), "ms a second, between", runs.map { String(format: "%.1f", $0) }.joined(separator: " "))
        window.close()
    }
    // What moves by itself doesn't on a Mac that asks for less motion, so one drawing is measured on its own.
    print("speed motion", NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? "off" : "on")
    let start = spent()
    for one in 0..<200 { _ = ImageRenderer(content: Bloom(.thinking, at: Double(one) / 20).frame(width: 52, height: 52)).cgImage }
    print("speed one turning bloom", String(format: "%.2f", (spent() - start) / 200), "ms a drawing")
    let work = brain { $0.turns = [busy]; $0.shown = busy.id }
    cost("closed", brain(), open: false)
    cost("open", brain())
    cost("ideas", brain(), ideas: true)
    cost("ideas, moving", brain(), ideas: true, steps: true)
    cost("working, closed", work, open: false)
    cost("working, open", work)
    cost("asking", brain { $0.cards = [card] })
    cost("light", brain { $0.turns = [busy]; $0.cards = [card] }, light: true)
}
@MainActor func brain(_ edit: (Brain) -> Void = { _ in }) -> Brain {
    let brain = Brain()
    brain.state = sample
    edit(brain)
    return brain
}

var sample = MacState()
(sample.name, sample.battery, sample.volume, sample.brightness, sample.dark) = ("Studio Mac", 82, 0.42, 0.7, true)
sample.playing = Playing(title: "Clair de Lune", artist: "Claude Debussy", app: "Spotify", isPlaying: true)
sample.apps = ["Safari", "Slack", "Notes", "Terminal", "Figma"]
(sample.canTouch, sample.canSee) = (true, true)
let done = Turn(ask: "Chrome on the left, Slack on the right", answer: "Chrome is on the left, Slack on the right.", state: .done)
let busy = Turn(ask: "Turn today's screenshots into one PDF", step: "Making the PDF", state: .working, trail: ["folder.fill", "eye.fill", "terminal.fill"])
let other = Turn(ask: "Compare the three hotels in my email", step: "Reading booking.com", state: .working, trail: ["magnifyingglass", "globe"])
let made = Turn(ask: "Make a picture of the installer", answer: "Your picture is ready\n\nIt's in Installer.png, at twice the size.", state: .done, files: [FileManager.default.currentDirectoryPath + "/docs/pictures/installer.png"], mess: Mess(windows: 2, files: 1))
let told = Turn(ask: "What did I spend in November?", answer: "$47.20 in November\n\n**$38.20** went on the train and **$9.00** on two coffees. I left out the rent, which was paid in December.", state: .done, mess: Mess(windows: 1))
let gone = Turn(ask: "Make a picture of the installer", answer: "Your picture is ready", state: .done, mess: Mess(undo: true))
let card = Card(title: "Run this command?", detail: "git push origin main", from: "website", offersAlways: true)

MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.accessory)
    // The apps carry their fonts; this tool borrows them.
    for font in ["Figtree-SemiBold", "Figtree-Medium"] { CTFontManagerRegisterFontsForURL(URL(filePath: "Phone/App/Fonts/\(font).ttf") as CFURL, .process, nil) }
    if let icon = NSImage(contentsOfFile: "docs/pictures/icon.png") { NSApplication.shared.applicationIconImage = icon }
    let arguments = CommandLine.arguments, folder = URL(filePath: arguments.count > 1 ? arguments[1] : "docs/pictures")
    if arguments.last == "speed" { speed(); exit(0) }
    if arguments.last == "film" { film(into: folder); exit(0) }
    let phone = CGSize(width: 393, height: 760)
    let screen = CGSize(width: 1280, height: 800), low = CGSize(width: 760, height: 200)
    draw("mac-dispatch", screen, scale: 1.5, into: folder, mac(brain { $0.turns = [busy] }, far: 0.45))
    draw("mac-working", screen, scale: 1.5, into: folder, mac(brain { $0.turns = [busy] }))
    draw("mac-asking", screen, scale: 1.5, into: folder, mac(brain { $0.turns = [busy]; $0.cards = [card] }))
    draw("mac-done", screen, scale: 2, into: folder, mac(brain { $0.turns = [made]; $0.shown = made.id }, open: true))
    draw("island-home", low, into: folder, island(brain()))
    draw("island-ideas", low, into: folder, island(brain { $0.asked = ["Compare the three hotels"] }, across: 1))
    draw("island-ideas-windows", low, into: folder, island(brain { $0.asked = ["Compare the three hotels"] }, across: 3))
    draw("island-listening", low, into: folder, island(brain(), ear: Ear(showing: "Turn today's screenshots into one", level: 0.7)))
    draw("island-working", low, into: folder, island(brain { $0.turns = [other, busy]; $0.shown = busy.id }))
    draw("island-answer", low, into: folder, island(brain { $0.turns = [other, told]; $0.shown = told.id }))
    draw("island-undo", low, into: folder, island(brain { $0.turns = [gone]; $0.shown = gone.id }))
    draw("island-asking", low, into: folder, mac(brain { $0.cards = [card] }, near: true))
    draw("island-pill", low, into: folder, island(brain { $0.turns = [done]; $0.shown = done.id }, hasNotch: false))

    var talked = sample, waiting = sample, finished = sample
    talked.turns = [busy]
    waiting.cards = [card]
    // The most it can offer at once has to fit.
    finished.turns = [told]
    finished.turns[0].mess = Mess(windows: 2, files: 1)
    let page = { (state: MacState, view: (PerchRemote.Link) -> AnyView) -> AnyView in let link = PerchRemote.Link(showing: state); return AnyView(PageFrame(link: link, at: 2.4) { view(link) }) }
    draw("phone-hello", phone, into: folder, WelcomePage(link: PerchRemote.Link(showing: sample), at: 2.4))
    draw("phone-ask", phone, into: folder, page(sample) { AnyView(AskPage(link: $0, at: 2.4)) })
    var browse = Browse(after: ["Compare the three hotels"])
    _ = browse.look(across: 1)
    draw("phone-ideas", phone, into: folder, page(sample) { AnyView(AskPage(link: $0, at: 2.4, spot: browse)) })
    draw("phone-talk", phone, into: folder, page(talked) { AnyView(AskPage(link: $0, at: 2.4)) })
    draw("phone-done", phone, into: folder, page(finished) { AnyView(AskPage(link: $0, at: 2.4)) })
    draw("phone-asking", phone, into: folder, page(waiting) { AnyView(AskPage(link: $0, at: 2.4)) })
    draw("phone-controls", phone, into: folder, page(sample) { AnyView(ControlsPage(link: $0)) })
    draw("phone-trackpad", phone, into: folder, page(sample) { AnyView(TrackpadPage(link: $0)) })
    draw("phone-glasses", phone, into: folder, page(sample) { AnyView(GlassesPage(glasses: Glasses(link: $0, showing: "Ray-Ban Meta"), at: 2.4)) })
    draw("phone-which", phone, into: folder, page(sample) { AnyView(GlassesPage(glasses: Glasses(link: $0), at: 2.4)) })
    draw("settings", CGSize(width: 460, height: 480), light: true, into: folder, HelloPage())
    let phones = Phones(brain: brain(), file: URL.temporaryDirectory.appending(path: "perch-pictures/phones.json"), door: 0, site: "https://perch.perch-link.workers.dev")
    draw("settings-phones", CGSize(width: 460, height: 480), light: true, into: folder, PhonesPage(phones))
    phones.offer()
    draw("settings-code", CGSize(width: 460, height: 480), light: true, into: folder, PhonesPage(phones))
    phones.withdraw()
    phones.offer(.board)
    draw("settings-esp32", CGSize(width: 460, height: 480), light: true, into: folder, PhonesPage(phones))
    phones.withdraw()
    draw("settings-charm", CGSize(width: 460, height: 480), light: true, into: folder, PhonesPage(phones, adding: .charm, typed: "7K3A X9T"))
    draw("settings-glasses", CGSize(width: 460, height: 480), light: true, into: folder, PhonesPage(phones, adding: .glasses))
    draw("settings-lens", CGSize(width: 460, height: 480), light: true, into: folder, PhonesPage(phones, adding: .glasses, onLens: true, typed: "7K3A X9T"))
    exit(0)
}
