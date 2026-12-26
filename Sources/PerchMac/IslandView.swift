// SPDX-License-Identifier: GPL-3.0-or-later
//
//  What you see in the island. One field, one answer, two dials and what's
//  playing. Everything else shows up only when it matters.

import PerchKit
import PerchUI
import SwiftUI

public struct IslandView: View {
    @Bindable var island: Island
    /// For a picture of one moment.
    let at: Double?
    @FocusState private var isTyping: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.openURL) private var openURL
    private var brain: Brain { island.brain }
    private var crown: Crown { island.crown }
    private var state: MacState { brain.state }

    public init(island: Island, at: Double? = nil) { (self.island, self.at) = (island, at) }

    public var body: some View {
        let isOpen = island.isOpen, flare: CGFloat = crown.hasNotch ? 8 : 0, shape = NotchShape(flare: flare, round: isOpen ? 28 : crown.hasNotch ? 11 : 12)
        VStack(spacing: 0) {
            if isOpen {
                VStack(spacing: 0) {
                    if crown.hasNotch { top.frame(height: crown.size.height) } else { top.frame(height: 30).padding(.top, 8) }
                    inside.padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 18)
                }
                .frame(width: 560).padding(.horizontal, flare).transition(.opacity)
            } else { resting.padding(.horizontal, flare).transition(.opacity) }
        }
        .foregroundStyle(Ink.words).background(.black).clipShape(shape)
        .background { Halo(shape: shape, mood: glow, still: still, at: at) }
        .overlay { if !crown.hasNotch { shape.stroke(.white.opacity(0.13), lineWidth: 0.5) } }
        .shadow(color: .black.opacity(isOpen ? 0.35 : 0), radius: 18, y: 8)
        .contentShape(shape)
        .onTapGesture { if !isOpen { island.write() } }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("island")) } action: { island.shape = $0 }
        .padding(.top, crown.drop)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).coordinateSpace(.named("island"))
        .animation(still ? .easeOut(duration: 0.15) : .spring(response: 0.36, dampingFraction: 0.84), value: isOpen)
        .animation(still ? nil : .spring(response: 0.34, dampingFraction: 0.88), value: brain.turns)
        .animation(still ? nil : .spring(response: 0.34, dampingFraction: 0.88), value: brain.cards)
        .animation(.smooth(duration: 0.25), value: island.isHearing)
        .animation(.smooth(duration: 0.3), value: brain.notice)
        .environment(\.controlActiveState, .key).environment(\.appearsActive, true).environment(\.colorScheme, .dark)
        .onChange(of: island.focus) { isTyping = true }
        .ignoresSafeArea()
    }

    private var glow: Halo<NotchShape>.Mood? {
        if !brain.cards.isEmpty { return .asking }
        if island.isBlooming { return .done }
        return brain.working.contains { brain.isJob($0.id) } || at != nil && brain.isWorking ? .working : nil
    }

    // MARK: Closed

    @ViewBuilder private var resting: some View {
        let left = wing(left: true), right = wing(left: false)
        HStack(spacing: 0) {
            if crown.hasNotch {
                if left != nil || right != nil {
                    (left ?? AnyView(Color.clear)).frame(width: 44)
                    Color.clear.frame(width: crown.size.width)
                    (right ?? AnyView(Color.clear)).frame(width: 44)
                } else { Color.clear.frame(width: crown.size.width) }
            } else {
                (left ?? AnyView(Orb(.resting, at: at).frame(width: 16, height: 16))).frame(width: crown.size.width)
                if let notice = brain.notice { Text(notice).font(.system(size: 12, weight: .medium)).lineLimit(1).fixedSize().padding(.trailing, 14) } else if let right { right.padding(.trailing, 12) }
            }
        }
        .frame(height: crown.size.height)
        .accessibilityElement(children: .combine).accessibilityLabel("Perch").accessibilityAddTraits(.isButton)
    }
    /// The one thing worth a glance: work, somebody waiting, a timer, music.
    private func wing(left: Bool) -> AnyView? {
        if brain.isWorking { return left ? AnyView(Orb(.thinking, at: at).frame(width: 18, height: 18)) : brain.working.count > 1 ? AnyView(Text("\(brain.working.count)").font(.system(size: 12, weight: .semibold)).monospacedDigit()) : nil }
        if brain.sessions.contains(where: { $0.state == .waiting }) { return left ? AnyView(Orb(.asking, at: at).frame(width: 18, height: 18)) : nil }
        if let ends = Clock.shared.ends { return left ? AnyView(Image(systemName: "timer").font(.system(size: 12, weight: .semibold))) : AnyView(TimerText(ends: ends).font(.system(size: 11, weight: .semibold)).fixedSize()) }
        if let playing = Music.shared.now, playing.isPlaying { return left ? AnyView(player(18)) : AnyView(Image(systemName: "waveform").font(.system(size: 12, weight: .semibold)).symbolEffect(.variableColor.iterative, isActive: at == nil && !still).foregroundStyle(Ink.soft)) }
        return nil
    }
    @ViewBuilder private func player(_ size: CGFloat) -> some View {
        if let icon = Music.shared.icon { Image(nsImage: icon).resizable().frame(width: size, height: size) } else { Image(systemName: "music.note").font(.system(size: size * 0.6, weight: .semibold)).frame(width: size, height: size) }
    }

    // MARK: The strip beside the notch

    private var top: some View {
        HStack(spacing: 4) {
            quick("moon.fill", "Dark mode", on: state.dark) { .dark(!state.dark) }
            quick("cup.and.saucer.fill", "Keep awake", on: state.awake) { .awake(!state.awake) }
            quick("camera.viewfinder", "Screenshot") { .screenshot }
            quick("lock.fill", "Lock") { .lock }
            Spacer(minLength: crown.hasNotch ? crown.size.width : 0)
            if let notice = brain.notice { Text(notice).font(.system(size: 12, weight: .medium)).foregroundStyle(Ink.soft).lineLimit(1).transition(.opacity) }
            if let battery = state.battery { Text("\(battery)%").font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(Ink.soft).padding(.trailing, 4).accessibilityLabel("Battery \(battery) percent") }
            Button { AppDelegate.settings(.phones); island.close() } label: { Label("Phones", systemImage: Phones.shared.online.isEmpty ? "iphone" : "iphone.radiowaves.left.and.right") }.buttonStyle(Dot(26)).help("Phones")
            Button { AppDelegate.settings(.general); island.close() } label: { Label("Settings", systemImage: "gearshape.fill") }.buttonStyle(Dot(26)).help("Settings")
        }
        .padding(.horizontal, 14)
    }
    private func quick(_ symbol: String, _ name: String, on: Bool = false, _ action: @escaping () -> Action) -> some View {
        Button { let next = action(); Task { if next == .screenshot { island.close(); try? await Task.sleep(for: .milliseconds(450)) }; if let problem = await brain.act(next) { brain.say(problem) } } } label: { Label(name, systemImage: symbol) }
            .buttonStyle(Dot(26, on: on)).help(name).accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Open

    @ViewBuilder private var inside: some View {
        if let card = brain.cards.first {
            CardView(card) { brain.reply(card.id, $0) }.id(card.id).transition(.blurReplace)
            if brain.cards.count > 1 { Caps("\(brain.cards.count - 1) more", size: 9).foregroundStyle(Ink.faint).padding(.top, 8) }
        } else if Clock.shared.isRinging {
            HStack { Image(systemName: "timer").font(.system(size: 22, weight: .semibold)).foregroundStyle(Ink.ask); Text("Time's up").font(.script(24)); Spacer(); Button("Stop") { Clock.shared.stop() }.buttonStyle(Pill(main: true)) }
        } else if island.isHearing { hearing.transition(.blurReplace) } else {
            VStack(spacing: 14) {
                if let turn = brain.current { talk(turn).transition(.blurReplace) }
                field
                if !brain.others.isEmpty { VStack(spacing: 4) { ForEach(brain.others.prefix(4)) { row($0) } }.transition(.opacity) }
                if brain.current == nil { home.transition(.opacity) }
            }
        }
    }

    private var hearing: some View {
        HStack(alignment: .top, spacing: 14) {
            Orb(.listening, level: island.ear.level, at: at).frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 5) {
                Caps("Listening").foregroundStyle(Ink.soft)
                Text(island.ear.words.isEmpty ? "Say it, then let go" : island.ear.words).font(.system(size: 17)).foregroundStyle(island.ear.words.isEmpty ? Ink.faint : Ink.words)
                    .frame(maxWidth: .infinity, alignment: .leading).contentTransition(.opacity).animation(.easeOut(duration: 0.15), value: island.ear.words)
            }
            .padding(.top, 4)
        }
    }

    private func talk(_ turn: Turn) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // Long answers scroll inside; short ones take only the room they need.
            ScrollView { TurnView(turn, mood: turn.state == .working ? .thinking : .resting, at: at) }
                .scrollBounceBehavior(.basedOnSize).frame(maxHeight: 330).fixedSize(horizontal: false, vertical: true)
            if !turn.files.isEmpty { HStack(spacing: 8) { ForEach(turn.files, id: \.self) { file($0) } } }
            if turn.state == .failed, Claude.program == nil, turn.answer.contains("claude.com") { Button("Get Claude Code") { openURL(URL(string: "https://claude.com/claude-code")!) }.buttonStyle(Pill()) }
        }
    }

    /// Something it made. Click to open it, or drag it anywhere.
    private func file(_ path: String) -> some View {
        let url = URL(fileURLWithPath: path)
        return Button { NSWorkspace.shared.open(url) } label: {
            HStack(spacing: 7) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: 20, height: 20)
                Text(url.lastPathComponent).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
            }
            .padding(.leading, 8).padding(.trailing, 12).frame(height: 34).background(Ink.wash, in: .rect(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain).onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }.help("Open")
    }
    private func row(_ turn: Turn) -> some View {
        Button { brain.show(turn.id) } label: {
            SessionRow(Session(id: turn.id.uuidString, folder: turn.ask, state: turn.state == .working ? .working : .done, last: turn.step ?? turn.answer)).padding(.vertical, 4).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var field: some View {
        HStack(spacing: 8) {
            if brain.current == nil { Orb(brain.isWorking ? .thinking : .resting, at: at).frame(width: 30, height: 30) }
            HStack(spacing: 6) {
                TextField("Ask your Mac", text: $island.draft, prompt: Text(brain.current == nil ? "Ask your Mac" : "Add to this").foregroundStyle(Ink.faint))
                    .textFieldStyle(.plain).font(.system(size: 14)).focused($isTyping).onSubmit { island.send() }
                Button { island.listen() } label: { Label("Talk", systemImage: "mic.fill") }.buttonStyle(Dot(24)).help("Talk, or hold ⌃⌥Space")
            }
            .padding(.leading, 14).padding(.trailing, 5).frame(height: 34).background(Ink.wash, in: Capsule())
            .overlay { Capsule().stroke(.white.opacity(isTyping ? 0.3 : 0), lineWidth: 1) }
            .contentShape(Capsule()).onTapGesture { island.write() }
            if brain.current?.state == .working { Button { brain.stop() } label: { Label("Stop", systemImage: "stop.fill") }.buttonStyle(Dot(34, on: true)).help("Stop") } else if brain.current != nil {
                Button { brain.put() } label: { Label("Done", systemImage: "xmark") }.buttonStyle(Dot(34)).help("Done")
            }
        }
    }

    private var home: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                music.frame(maxWidth: .infinity)
                if state.volume >= 0 || state.brightness != nil {
                    VStack(spacing: 8) {
                        if state.volume >= 0 { Bar("Volume", symbol: state.muted ? "speaker.slash.fill" : "speaker.wave.3.fill", value: dial(state.muted ? 0 : state.volume) { .volume(.to($0)) }, tall: 27) }
                        if let bright = state.brightness { Bar("Brightness", symbol: "sun.max.fill", value: dial(bright) { .brightness(.to($0)) }, tall: 27) }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 62)
            if let ends = Clock.shared.ends {
                HStack(spacing: 8) { Image(systemName: "timer").foregroundStyle(Ink.soft); TimerText(ends: ends).font(.system(size: 15, weight: .semibold)); Spacer(); Button("Stop") { Clock.shared.stop() }.buttonStyle(Pill(tall: 26)) }
            }
            if !brain.sessions.isEmpty { VStack(spacing: 9) { ForEach(brain.sessions.prefix(3)) { SessionRow($0) } } }
        }
    }
    private func dial(_ now: Double, _ action: @escaping (Double) -> Action) -> Binding<Double> { Binding { now } set: { value in Task { await brain.act(action(value)) } } }

    private var music: some View {
        HStack(spacing: 11) {
            if let playing = state.playing {
                player(46)
                VStack(alignment: .leading, spacing: 5) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(playing.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        Text(playing.artist).font(.system(size: 12)).foregroundStyle(Ink.soft).lineLimit(1)
                    }
                    HStack(spacing: 5) {
                        press("backward.fill", "Back", .previous)
                        press(playing.isPlaying ? "pause.fill" : "play.fill", playing.isPlaying ? "Pause" : "Play", .playPause)
                        press("forward.fill", "Next", .next)
                    }
                }
                Spacer(minLength: 0)
            } else {
                // Nothing playing, so say what this field is good for.
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(["Turn today's screenshots into one PDF", "Chrome on the left, Slack on the right"], id: \.self) { idea in
                        Button { island.draft = idea; island.send() } label: { Text(idea).font(.system(size: 12)).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.85).padding(.horizontal, 11).frame(height: 27).background(Ink.wash, in: Capsule()) }.buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
    private func press(_ symbol: String, _ name: String, _ action: Action) -> some View {
        Button { Task { if let problem = await brain.act(action) { brain.say(problem) } } } label: { Label(name, systemImage: symbol) }.buttonStyle(Dot(24)).help(name)
    }
}
