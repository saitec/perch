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
/// The whole Mac, light and all.
@MainActor func mac(_ brain: Brain, open: Bool = false, near: Bool = false, far: Double = 1) -> some View {
    let island = Island(brain: brain)
    (island.crown, island.isHeld, island.isNear) = (Crown(hasNotch: true, size: CGSize(width: 185, height: 32), drop: 0, middle: 0), open, near)
    return Desk { ZStack { SkyView(island: island, at: 2.4, far: far); IslandView(island: island, at: 2.4) } }.clipShape(.rect(cornerRadius: 14, style: .continuous))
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
    let wide = CGSize(width: 760, height: 330), phone = CGSize(width: 393, height: 760)
    let screen = CGSize(width: 1280, height: 800), low = CGSize(width: 760, height: 200)
    draw("mac-dispatch", screen, scale: 1.5, into: folder, mac(brain { $0.turns = [busy] }, far: 0.45))
    draw("mac-working", screen, scale: 1.5, into: folder, mac(brain { $0.turns = [busy] }))
    draw("mac-asking", screen, scale: 1.5, into: folder, mac(brain { $0.turns = [busy]; $0.cards = [card] }))
    draw("mac-done", screen, scale: 2, into: folder, mac(brain { $0.turns = [made]; $0.shown = made.id }, open: true))
    draw("island-home", low, into: folder, island(brain()))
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
    draw("phone-talk", phone, into: folder, page(talked) { AnyView(AskPage(link: $0, at: 2.4)) })
    draw("phone-done", phone, into: folder, page(finished) { AnyView(AskPage(link: $0, at: 2.4)) })
    draw("phone-asking", phone, into: folder, page(waiting) { AnyView(AskPage(link: $0, at: 2.4)) })
    draw("phone-controls", phone, into: folder, page(sample) { AnyView(ControlsPage(link: $0)) })
    draw("phone-trackpad", phone, into: folder, page(sample) { AnyView(TrackpadPage(link: $0)) })
    draw("settings", CGSize(width: 460, height: 480), light: true, into: folder, HelloPage())
    let phones = Phones(brain: brain(), file: URL.temporaryDirectory.appending(path: "perch-pictures/phones.json"), door: 0, site: "https://perch.example.com")
    phones.offer()
    draw("settings-code", CGSize(width: 460, height: 480), light: true, into: folder, PhonesPage(phones))
    exit(0)
}
