// SPDX-License-Identifier: GPL-3.0-or-later
//
//  What you see in the island: one field for a task, and what came of it.
//  Never more than four words at a time.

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
        .foregroundStyle(Ink.words).background(.black).clipShape(shape)
        .overlay { if !crown.hasNotch { shape.stroke(.white.opacity(0.13), lineWidth: 0.5) } }
        .shadow(color: .black.opacity(isOpen ? 0.35 : 0), radius: 18, y: 8)
        .contentShape(shape)
        .onTapGesture { if !isOpen { island.write() } }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("island")) } action: { island.shape = $0 }
        .padding(.top, crown.drop)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).coordinateSpace(.named("island"))
        .animation(spring, value: isOpen).animation(spring, value: brain.turns).animation(spring, value: brain.cards).animation(spring, value: brain.shown)
        .animation(spring, value: island.isReading).animation(spring, value: island.isAdding).animation(spring, value: island.isNear).animation(spring, value: island.isHearing)
        .environment(\.controlActiveState, .key).environment(\.appearsActive, true).environment(\.colorScheme, .dark)
        .onChange(of: island.focus) { isTyping = true }
        .ignoresSafeArea()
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
                (left ?? AnyView(Orb(.resting, at: at).frame(width: 16, height: 16))).frame(width: crown.size.width)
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
            if left { return AnyView(Orb(.thinking, at: at).frame(width: 18, height: 18)) }
            if working.count > 1 { return AnyView(Text("\(working.count)").font(.system(size: 12, weight: .semibold)).monospacedDigit()) }
            return turn.trail.last.map { AnyView(Image(systemName: $0).font(.system(size: 12, weight: .semibold)).contentTransition(.symbolEffect(.replace))) }
        }
        if let ends = Clock.shared.ends { return left ? AnyView(Image(systemName: "timer").font(.system(size: 12, weight: .semibold))) : AnyView(TimerText(ends: ends).font(.system(size: 11, weight: .semibold)).fixedSize()) }
        return nil
    }

    // MARK: Open

    /// The other jobs, each a small orb or a tick. And the way to Settings.
    private var top: some View {
        HStack(spacing: 6) {
            ForEach(brain.others.prefix(4)) { turn in
                Button { island.show(turn.id) } label: {
                    Group { if turn.state == .working { Orb(.thinking, at: at) } else { Image(systemName: turn.state == .done ? "checkmark" : "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(turn.state == .done ? Ink.good : Ink.soft) } }
                        .frame(width: 18, height: 18).padding(4).background(Ink.wash, in: Circle()).contentShape(Circle())
                }
                .buttonStyle(.plain).help(turn.ask).accessibilityLabel(turn.ask)
            }
            Spacer(minLength: crown.hasNotch ? crown.size.width : 0)
            Button { AppDelegate.settings(.phones); island.close() } label: { Label("Phones", systemImage: "iphone") }.buttonStyle(Dot(26)).help("Phones")
            Button { AppDelegate.settings(.hello); island.close() } label: { Label("Settings", systemImage: "gearshape.fill") }.buttonStyle(Dot(26)).help("Settings")
        }
        .padding(.horizontal, 14)
    }

    @ViewBuilder private var inside: some View {
        if let card = brain.cards.first {
            // Reaching for the answer unfolds all of it, so nobody says yes to something hidden.
            CardView(card, isWhole: island.isNear) { brain.reply(card.id, $0) }.id(card.id).transition(.blurReplace)
        } else if Clock.shared.isRinging {
            HStack { Image(systemName: "timer").font(.system(size: 22, weight: .semibold)).foregroundStyle(Ink.ask); Text("Time's up").font(.script(24)); Spacer(); button("Stop", "checkmark", on: true) { Clock.shared.stop() } }
        } else if island.isHearing { hearing.transition(.blurReplace) } else if island.isAdding { field("Add").transition(.blurReplace) } else if let turn = brain.current {
            if turn.state == .working { working(turn).transition(.blurReplace) } else { result(turn).transition(.blurReplace) }
        } else { field("Ask your Mac").transition(.blurReplace) }
    }

    private var hearing: some View {
        HStack(spacing: 14) {
            Orb(.listening, level: island.ear.level, at: at).frame(width: 52, height: 52)
            Text(island.ear.words.isEmpty ? "Listening" : island.ear.words.newest).font(.system(size: 19, weight: .semibold)).foregroundStyle(island.ear.words.isEmpty ? Ink.faint : Ink.words).lineLimit(1).truncationMode(.head)
                .contentTransition(.opacity).animation(.easeOut(duration: 0.15), value: island.ear.words)
            Spacer(minLength: 0)
        }
    }

    private func working(_ turn: Turn) -> some View {
        HStack(spacing: 14) {
            Orb(.thinking, at: at).frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 5) {
                if turn.trail.count > 1 { Trail(turn.trail) }
                Text(turn.step ?? "Thinking").font(.system(size: 15, weight: .semibold)).lineLimit(1).contentTransition(.opacity)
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
                Text(turn.headline).font(.system(size: 18, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7).textSelection(.enabled)
                Spacer(minLength: 0)
                if turn.state == .failed, Claude.program == nil { button("Get Claude Code", "arrow.down", on: true) { NSWorkspace.shared.open(URL(string: "https://claude.com/claude-code")!) } }
                if turn.more != nil { button("Read it all", "ellipsis", on: island.isReading) { island.isReading.toggle() } }
                if brain.isJob(turn.id) { button("Add", "plus") { island.add() } }
                button("Close", "xmark") { brain.put(); island.close() }
            }
            if island.isReading, let more = turn.more {
                ScrollView { Text(more.rich).font(.system(size: 14)).lineSpacing(3).foregroundStyle(Ink.soft).tint(Ink.words).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    .scrollBounceBehavior(.basedOnSize).frame(maxHeight: 280).fixedSize(horizontal: false, vertical: true).transition(.opacity)
            }
        }
    }

    private func field(_ prompt: String) -> some View {
        HStack(spacing: 12) {
            Orb(.resting, at: at).frame(width: 40, height: 40)
            HStack(spacing: 6) {
                TextField(prompt, text: $island.draft, prompt: Text(prompt).foregroundStyle(Ink.faint)).textFieldStyle(.plain).font(.system(size: 16)).focused($isTyping).onSubmit { island.send() }
                if island.ear.trouble != nil { Image(systemName: "mic.slash.fill").foregroundStyle(Ink.ask).help(island.ear.trouble ?? "").accessibilityLabel(island.ear.trouble ?? "") }
                if island.draft.isEmpty { Button { island.listen(adding: island.isAdding) } label: { Label("Talk", systemImage: "mic.fill") }.buttonStyle(Dot(32)).help("Talk, or hold ⌃⌥Space") } else {
                    Button { island.send() } label: { Label("Go", systemImage: "arrow.up") }.buttonStyle(Dot(32, on: true)).help("Go")
                }
            }
            .padding(.leading, 16).padding(.trailing, 6).frame(height: 44).background(Ink.wash, in: Capsule())
            .contentShape(Capsule()).onTapGesture { island.type() }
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
