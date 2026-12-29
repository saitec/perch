// SPDX-License-Identifier: GPL-3.0-or-later
//
//  What you see in the island: one field for a task, and what came of it.
//  Never more than four words at a time.

import Accessibility
import PerchKit
import PerchUI
import QuickLookThumbnailing
import SwiftUI

public struct IslandView: View {
    @Bindable var island: Island
    /// For a picture of one moment.
    let at: Double?
    @FocusState private var isTyping: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    private var brain: Brain { island.brain }
    private var crown: Crown { island.crown }

    public init(island: Island, at: Double? = nil) { (self.island, self.at) = (island, at) }

    public var body: some View {
        let isOpen = island.isOpen, flare: CGFloat = crown.hasNotch ? 8 : 0, shape = NotchShape(flare: flare, round: isOpen ? 28 : crown.hasNotch ? 11 : 12)
        let spring: Animation? = still ? .easeOut(duration: 0.15) : .spring(response: 0.36, dampingFraction: 1)
        VStack(spacing: 0) {
            if isOpen {
                VStack(spacing: 0) {
                    top.frame(height: crown.hasNotch ? crown.size.height : 30).padding(.top, crown.hasNotch ? 0 : 6)
                    inside.padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 18)
                }
                .frame(width: 400).padding(.horizontal, flare).transition(.opacity)
            } else { resting.padding(.horizontal, flare).transition(.opacity) }
        }
        .foregroundStyle(Ink.words)
        .background(alignment: .bottom) { if dawn > 0 { Horizon(isWarm: !brain.cards.isEmpty, along: island.spot?.along ?? 0).frame(height: dawn).transition(.opacity) } }
        .background(.black).clipShape(shape)
        .overlay { if !crown.hasNotch { shape.stroke(.white.opacity(0.13), lineWidth: 0.5) } }
        .shadow(color: .black.opacity(isOpen ? 0.35 : 0), radius: 18, y: 8)
        .contentShape(shape)
        .onTapGesture { if !isOpen { island.write() } }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("island")) } action: { island.shape = $0 }
        .padding(.top, crown.drop)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).coordinateSpace(.named("island"))
        .animation(spring, value: isOpen).animation(spring, value: brain.turns).animation(spring, value: brain.cards).animation(spring, value: brain.shown)
        .animation(spring, value: island.isReading).animation(spring, value: island.isAdding).animation(spring, value: island.isNear).animation(spring, value: island.isHearing).animation(spring, value: island.spot == nil)
        .environment(\.controlActiveState, .key).environment(\.appearsActive, true).environment(\.colorScheme, .dark)
        .onChange(of: island.focus) { isTyping = true }
        // Whoever can't see the light hears it.
        .onChange(of: brain.cards.first?.id) { if let card = brain.cards.first { AccessibilityNotification.Announcement(card.headline).post() } }
        .onChange(of: brain.landed) { if let turn = brain.turns.last(where: { $0.state != .working }) { AccessibilityNotification.Announcement(turn.headline).post() } }
        .ignoresSafeArea()
    }

    /// How high the sky comes up from the bottom: an edge while it works or asks, and more under the ideas.
    private var dawn: CGFloat {
        guard island.isOpen else { return 0 }
        if !brain.cards.isEmpty || island.isHearing { return 21 }
        return island.isHome ? island.spot == nil ? 0 : 104 : brain.current?.state == .working ? 21 : 0
    }

    // MARK: Closed

    @ViewBuilder private var resting: some View {
        let left = wing(left: true), right = wing(left: false)
        HStack(spacing: 0) {
            if crown.hasNotch {
                if left != nil || right != nil { (left ?? AnyView(Color.clear)).frame(width: 40) }
                Color.clear.frame(width: crown.size.width)
                if left != nil || right != nil { (right ?? AnyView(Color.clear)).frame(width: 40) }
            } else {
                (left ?? AnyView(Bloom(.resting, at: at).frame(width: 20, height: 20))).frame(width: crown.size.width)
                if let right { right.padding(.trailing, 14) }
            }
        }
        .frame(height: crown.size.height)
        .accessibilityElement(children: .combine).accessibilityLabel("Perch").accessibilityAddTraits(.isButton)
    }
    /// Work turns on the left. On the right, what it's doing right now, or how many there are.
    private func wing(left: Bool) -> AnyView? {
        let working = brain.working
        if let turn = working.last {
            if left { return AnyView(Bloom(.thinking, at: at, times: 20).frame(width: 24, height: 24)) }
            if working.count > 1 { return AnyView(Text("\(working.count)").font(.fig(12)).monospacedDigit()) }
            return turn.trail.last.map { AnyView(Image(systemName: $0).font(.system(size: 12, weight: .semibold)).contentTransition(.symbolEffect(.replace))) }
        }
        if let ends = Clock.shared.ends { return left ? AnyView(Image(systemName: "timer").font(.system(size: 12, weight: .semibold))) : AnyView(TimerText(ends: ends).font(.fig(11)).fixedSize()) }
        return nil
    }

    // MARK: Open

    /// The other jobs, each a small bloom or a tick. And the way to Settings.
    private var top: some View {
        HStack(spacing: 6) {
            ForEach(brain.others.prefix(4)) { turn in
                Button { island.show(turn.id) } label: {
                    Group { if turn.state == .working { Bloom(.thinking, at: at, times: 20) } else { Image(systemName: turn.state == .done ? "checkmark" : "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(turn.state == .done ? Ink.good : Ink.soft) } }
                        .frame(width: 22, height: 22).padding(2).background(Ink.wash, in: Circle()).contentShape(Circle())
                }
                .buttonStyle(.plain).help(turn.ask).accessibilityLabel(turn.ask)
            }
            Spacer(minLength: crown.hasNotch ? crown.size.width : 0)
            // Two things less to see while you look at the ideas.
            Group {
                Button { AppDelegate.settings(.phones); island.close() } label: { Label("Phone, glasses, Charm", systemImage: "iphone") }.buttonStyle(Dot(26)).help("Phone, glasses, Charm")
                Button { AppDelegate.settings(.hello); island.close() } label: { Label("Settings", systemImage: "gearshape.fill") }.buttonStyle(Dot(26)).help("Settings")
            }
            .opacity(island.spot == nil ? 1 : 0).allowsHitTesting(island.spot == nil).accessibilityHidden(island.spot != nil)
        }
        .padding(.horizontal, 14)
    }

    @ViewBuilder private var inside: some View {
        if let card = brain.cards.first {
            // Reaching for the answer unfolds all of it, so nobody says yes to something hidden.
            CardView(card, isWhole: island.isNear) { brain.reply(card.id, $0) }.id(card.id).transition(.blurReplace)
        } else if Clock.shared.isRinging {
            HStack { Image(systemName: "timer").font(.system(size: 22, weight: .semibold)).foregroundStyle(Ink.ask); Text("Time's up").font(.fig(20)); Spacer(); button("Stop", "checkmark", on: true) { Clock.shared.stop() } }
        } else if island.isHearing { hearing.transition(.blurReplace) } else if island.isAdding { field("Add").transition(.blurReplace) } else if let turn = brain.current {
            if turn.state == .working { working(turn).transition(.blurReplace) } else { result(turn).transition(.blurReplace) }
        } else { home.transition(.blurReplace) }
    }

    /// The field, plain. With an arrow key the ideas come: the shelves above it, and sentences that slide up through it.
    /// The field itself is where you look, and nothing in here moves unless you move it.
    private var home: some View {
        VStack(spacing: 0) {
            if let spot = island.spot {
                HStack(spacing: 0) {
                    Rail(spot) { island.look(across: $0); island.type() }
                    Spacer(minLength: 8)
                    Text(spot.shelves[spot.shelf].name).font(.fig(15)).accessibilityHidden(true)
                }
                .padding(.trailing, 4).frame(height: 42, alignment: .top).transition(.opacity)
            }
            field(island.isNew ? "Try “Tidy my desktop”" : "Ask your Mac").zIndex(1)
            if island.spot != nil { Color.clear.frame(height: 38) }
        }
        .onChange(of: island.idea) { if let idea = island.idea { AccessibilityNotification.Announcement(idea.words).post() } }
    }

    private var hearing: some View {
        HStack(spacing: 14) {
            Bloom(.listening, level: island.ear.level, at: at).frame(width: 52, height: 52)
            Text(island.ear.words.isEmpty ? "Listening" : island.ear.words.newest).font(.fig(19)).foregroundStyle(island.ear.words.isEmpty ? Ink.faint : Ink.words).lineLimit(1).truncationMode(.head)
                .contentTransition(.opacity).animation(.easeOut(duration: 0.15), value: island.ear.words)
            Spacer(minLength: 0)
        }
    }

    private func working(_ turn: Turn) -> some View {
        HStack(spacing: 14) {
            Bloom(.thinking, at: at, times: 20).frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 5) {
                if turn.trail.count > 1 { Trail(turn.trail) }
                Text(turn.step ?? "Thinking").font(.fig(15)).lineLimit(1).contentTransition(.opacity)
            }
            Spacer(minLength: 0)
            if brain.isJob(turn.id) { button("Add", "plus") { island.add() } }
            button("Stop", "stop.fill", on: true) { brain.stop() }
        }
    }

    private func result(_ turn: Turn) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if !turn.files.isEmpty { HStack(spacing: 10) { ForEach(turn.files.prefix(3), id: \.self) { Thumb(path: $0) } }.frame(maxWidth: .infinity) }
            HStack(spacing: 8) {
                Image(systemName: turn.state == .done ? "checkmark.circle.fill" : turn.state == .failed ? "exclamationmark.circle.fill" : "stop.circle.fill")
                    .font(.system(size: 22, weight: .semibold)).foregroundStyle(turn.state == .done ? Ink.good : turn.state == .failed ? Ink.ask : Ink.soft)
                Text(turn.headline).font(.fig(18)).lineLimit(1).minimumScaleFactor(0.7).textSelection(.enabled)
                Spacer(minLength: 0)
                if turn.state == .failed, Claude.program == nil { button("Get Claude Code", "arrow.down", on: true) { NSWorkspace.shared.open(URL(string: "https://claude.com/claude-code")!) } }
                if turn.more != nil { button("Read it all", "ellipsis", on: island.isReading) { island.isReading.toggle() } }
                if brain.isJob(turn.id) { button("Add", "plus") { island.add() } }
                button("Done", "xmark") { brain.put(); island.close() }
            }
            if let mess = turn.mess {
                TidyRow(mess, icons: brain.icons(turn.id).map { Image(nsImage: $0) }) { what in Task { if await brain.tidy(turn.id, what) != nil { NSSound.beep() } } }.transition(.blurReplace)
            }
            if island.isReading, let more = turn.more {
                ScrollView { Text(more.rich).font(.system(size: 14)).lineSpacing(3).foregroundStyle(Ink.soft).tint(Ink.words).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    .scrollBounceBehavior(.basedOnSize).frame(maxHeight: 280).fixedSize(horizontal: false, vertical: true).transition(.opacity)
            }
        }
    }

    private func field(_ prompt: String) -> some View {
        HStack(spacing: 12) {
            Bloom(.resting, at: at).frame(width: 40, height: 40)
            HStack(spacing: 6) {
                TextField(prompt, text: $island.draft, prompt: Text(island.spot == nil ? prompt : "").foregroundStyle(Ink.faint)).textFieldStyle(.plain).font(.fig(16, bold: false)).focused($isTyping).onSubmit { island.send() }
                if island.ear.trouble != nil { Image(systemName: "mic.slash.fill").foregroundStyle(Ink.ask).help(island.ear.trouble ?? "").accessibilityLabel(island.ear.trouble ?? "") }
                if island.draft.isEmpty, !island.isAdding, island.spot == nil {
                    Button { island.look(down: 1); island.type() } label: { Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(Ink.soft).frame(width: 36, height: 32).contentShape(Rectangle()) }
                        .buttonStyle(.plain).padding(.trailing, 4).help("Ideas, or press ↓").accessibilityLabel("Ideas")
                }
                if island.draft.isEmpty, island.spot == nil { Button { island.listen(adding: island.isAdding) } label: { Label("Talk", systemImage: "mic.fill") }.buttonStyle(Dot(32)).help("Talk, or hold ⌃⌥Space") } else {
                    Button { island.send() } label: { Label("Go", systemImage: "arrow.up") }.buttonStyle(Dot(32, on: true)).help("Go")
                }
            }
            .padding(.leading, 16).padding(.trailing, 6).frame(height: 44)
            .background { if island.spot == nil { Capsule().fill(Ink.wash) } else { Lens() } }
            .contentShape(Capsule()).onTapGesture { island.type() }
            .overlay(alignment: .leading) { if let spot = island.spot { Column(spot, go: { island.look(down: $0); island.type() }) } }
        }
    }
    private func button(_ name: String, _ symbol: String, on: Bool = false, _ action: @escaping () -> Void) -> some View { Button(action: action) { Label(name, systemImage: symbol) }.buttonStyle(Dot(34, on: on)).help(name) }
}

/// Something it made, as a picture. Click to open it, or drag it anywhere.
private struct Thumb: View {
    let path: String
    @State private var picture: NSImage?
    var body: some View {
        let url = URL(fileURLWithPath: path)
        Button { NSWorkspace.shared.open(url) } label: {
            Group {
                if let picture { Image(nsImage: picture).resizable().scaledToFit().clipShape(.rect(cornerRadius: 10, style: .continuous)).frame(maxHeight: 170) } else { Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().scaledToFit().frame(height: 84) }
            }
            .transaction { $0.animation = nil }
        }
        .buttonStyle(.plain).onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }.help(url.lastPathComponent).accessibilityLabel("Open \(url.lastPathComponent)")
        .task(id: path) {
            let wish = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 360, height: 220), scale: 2, representationTypes: .thumbnail)
            picture = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: wish).nsImage
        }
    }
}
