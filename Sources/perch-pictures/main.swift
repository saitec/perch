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

@MainActor func draw(_ name: String, _ size: CGSize, scale: CGFloat = 2, light: Bool = false, into folder: URL, _ view: some View) {
    let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
    (window.isReleasedWhenClosed, window.backgroundColor, window.isOpaque) = (false, .clear, false)
    window.appearance = NSAppearance(named: light ? .aqua : .darkAqua)
    let host = NSHostingView(rootView: AnyView(view.frame(width: size.width, height: size.height)))
    host.sizingOptions = []
    host.frame = CGRect(origin: .zero, size: size)
    window.contentView = host
    window.orderBack(nil)
    RunLoop.main.run(until: .now + 0.7)
    host.layoutSubtreeIfNeeded()
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
    rep.size = size
    host.cacheDisplay(in: host.bounds, to: rep)
    let file = folder.appending(path: name + ".png")
    try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? rep.representation(using: .png, properties: [:])?.write(to: file)
    window.close()
    print(file.lastPathComponent)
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

@MainActor func island(_ brain: Brain, hasNotch: Bool = true, open: Bool = true, ear: Ear? = nil) -> some View {
    let island = Island(brain: brain, ear: ear)
    island.crown = hasNotch ? Crown(hasNotch: true, size: CGSize(width: 185, height: 32), drop: 0, middle: 0) : Crown(hasNotch: false, size: CGSize(width: 46, height: 24), drop: 3, middle: 0)
    island.isHeld = open
    return Desk(hasNotch: hasNotch) { IslandView(island: island, at: 2.4) }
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
let busy = Turn(ask: "Find the invoice from March and tell me the total", step: "Looking through Documents", state: .working)
let other = Turn(ask: "Compare the three hotels in my email", step: "Reading booking.com", state: .working)
let made = Turn(ask: "Turn today's screenshots into one PDF", answer: "All 14 are in **Screenshots.pdf**, in the order you took them.", state: .done, files: ["/tmp/Screenshots.pdf"])
let long = Turn(ask: "What's on my screen?", answer: "A pull request in Safari. **Two checks failed**, both in the tests for `Framer`: an empty message isn't expected there.\n\nThe rest is green, and nobody has reviewed it yet.", state: .done)
let card = Card(title: "Run this command?", detail: "git push origin main", from: "website", offersAlways: true)
let sessions = [Session(id: "1", folder: "website", state: .waiting, last: "Fix the header on small screens"), Session(id: "2", folder: "perch", state: .working, last: "Add a timer to the island")]

MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.accessory)
    // The apps carry their fonts; this tool borrows them.
    for font in ["Pacifico-Regular", "SpaceGrotesk-Bold"] { CTFontManagerRegisterFontsForURL(URL(filePath: "Phone/App/Fonts/\(font).ttf") as CFURL, .process, nil) }
    if let icon = NSImage(contentsOfFile: "docs/pictures/icon.png") { NSApplication.shared.applicationIconImage = icon }
    let arguments = CommandLine.arguments, folder = URL(filePath: arguments.count > 1 ? arguments[1] : "docs/pictures")
    let wide = CGSize(width: 760, height: 330), phone = CGSize(width: 393, height: 760)
    draw("island-resting", CGSize(width: 760, height: 120), into: folder, island(brain(), open: false))
    draw("island-home", wide, into: folder, island(brain()))
    draw("island-agents", wide, into: folder, island(brain { $0.sessions = sessions }))
    draw("island-listening", wide, into: folder, island(brain(), ear: Ear(showing: "Chrome on the left, Slack on the", level: 0.7)))
    draw("island-glow", CGSize(width: 760, height: 120), into: folder, island(brain { $0.turns = [busy] }, open: false))
    draw("island-glow-asking", CGSize(width: 760, height: 200), into: folder, island(brain { $0.turns = [busy]; $0.cards = [card] }))
    draw("island-working", wide, into: folder, island(brain { $0.turns = [other, busy]; $0.shown = busy.id }))
    draw("island-answer", wide, into: folder, island(brain { $0.turns = [other, made]; $0.shown = made.id }))
    draw("island-asking", wide, into: folder, island(brain { $0.cards = [card] }))
    draw("island-pill", wide, into: folder, island(brain { $0.turns = [done]; $0.shown = done.id }, hasNotch: false))
    draw("island-pill-working", CGSize(width: 760, height: 120), into: folder, island(brain { $0.turns = [busy] }, hasNotch: false, open: false))

    var talked = sample, waiting = sample, agents = sample
    talked.turns = [done, long, busy]
    waiting.cards = [card]
    agents.sessions = sessions
    let page = { (state: MacState, view: (PerchRemote.Link) -> AnyView) -> AnyView in let link = PerchRemote.Link(showing: state); return AnyView(PageFrame(link: link) { view(link) }) }
    draw("phone-ask", phone, light: true, into: folder, page(sample) { AnyView(AskPage(link: $0, at: 2.4)) })
    draw("phone-talk", phone, light: true, into: folder, page(talked) { AnyView(AskPage(link: $0, at: 2.4)) })
    draw("phone-asking", phone, light: true, into: folder, page(waiting) { AnyView(AskPage(link: $0, at: 2.4)) })
    draw("phone-controls", phone, light: true, into: folder, page(agents) { AnyView(ControlsPage(link: $0)) })
    draw("phone-trackpad", phone, light: true, into: folder, page(sample) { AnyView(TrackpadPage(link: $0)) })
    draw("settings", CGSize(width: 520, height: 600), light: true, into: folder, SettingsView().background(Color(nsColor: .windowBackgroundColor)))
    exit(0)
}
