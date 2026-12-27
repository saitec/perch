// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The phone app: one place to ask, and the Mac itself one touch away. A card
//  comes on top whenever the Mac needs a yes.

import PerchKit
import PerchUI
import SwiftUI

public struct RemoteView: View {
    @Bindable var link: Link
    @State private var tab = Tab.ask
    @State private var offered: Invite?
    @Environment(\.scenePhase) private var phase
    enum Tab: String, Hashable { case ask, controls, trackpad, screen, glasses }
    private let spot: Browse?, glasses: Glasses
    /// `first` is the page it opens on, for the pictures. "ideas" is the first page with the ideas open.
    public init(link: Link, glasses: Glasses, first: String = "ask") { (self.link, self.glasses, spot) = (link, glasses, first == "ideas" ? Browse(after: []) : nil); _tab = State(initialValue: Tab(rawValue: first) ?? .ask) }

    public var body: some View {
        asking.environment(\.isOnSky, true).tint(Color(hex: 0x1F63DC)).preferredColorScheme(.dark)
            .onChange(of: phase, initial: true) { if phase == .active { link.start() } else if phase == .background, !glasses.isOn { link.stop() } }
            .sensoryFeedback(.success, trigger: link.status == .on) { _, isOn in isOn }
            .sensoryFeedback(.warning, trigger: link.state.cards.count) { old, new in old < new }
    }
    private var isOffered: Binding<Bool> { Binding { offered != nil } set: { if !$0 { offered = nil } } }
    private var isTroubled: Binding<Bool> { Binding { link.trouble != nil } set: { if !$0 { link.trouble = nil } } }
    private var asking: some View {
        pages.onOpenURL { offered = Invite(link: $0) }
            // A link can come from anybody, so it never connects by itself.
            .alert("Is \(offered?.mac.words(2) ?? "it") yours?", isPresented: isOffered, presenting: offered) { invite in
                Button("Yes") { link.pair(invite) }
                Button("No", role: .cancel) {}
            }
            .alert(link.trouble ?? "", isPresented: isTroubled) { Button("OK") {} }
    }
    @ViewBuilder private var pages: some View { if link.home == nil { WelcomePage(link: link) } else { tabs } }
    private var tabs: some View {
        PageFrame(link: link) {
            VStack(spacing: 0) {
                switch tab {
                case .ask: AskPage(link: link, spot: spot)
                case .screen: ScreenPage(link: link)
                case .trackpad: TrackpadPage(link: link)
                case .controls: ControlsPage(link: link)
                case .glasses: GlassesPage(glasses: glasses)
                }
                if tab != .ask {
                    HStack(spacing: 14) { place(.screen, "Screen", "macbook"); place(.trackpad, "Trackpad", "hand.point.up.left.fill"); place(.controls, "Controls", "slider.horizontal.3"); place(.glasses, "Glasses", "eyeglasses") }.padding(.vertical, 10)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            Button { tab = tab == .ask ? .screen : .ask } label: { Label(tab == .ask ? "Your Mac" : "Back", systemImage: tab == .ask ? "macbook" : "xmark").contentTransition(.symbolEffect(.replace)) }
                .buttonStyle(Dot(56)).padding(.trailing, 16).padding(.top, 4)
        }
        .foregroundStyle(Ink.words).animation(.spring(response: 0.36, dampingFraction: 1), value: tab).sensoryFeedback(.selection, trigger: tab)
    }
    private func place(_ to: Tab, _ name: String, _ symbol: String) -> some View { Button { tab = to } label: { Label(name, systemImage: symbol) }.buttonStyle(Dot(66, on: tab == to)) }
}

/// The name on top, the card when there's one, and the sky behind.
public struct PageFrame<Content: View>: View {
    let link: Link, at: Double?, content: Content
    @State private var asksToForget = false
    public init(link: Link, at: Double? = nil, @ViewBuilder content: () -> Content) { (self.link, self.at, self.content) = (link, at, content()) }
    /// The phone glows with the Mac.
    private var mood: Light.Mood? { !link.state.cards.isEmpty ? .asking : link.state.turns.contains { $0.state == .working } ? .working : nil }

    public var body: some View {
        VStack(spacing: 0) {
            Menu {
                Button("Disconnect", systemImage: "xmark", role: .destructive) { asksToForget = true }
            } label: {
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Circle().fill(link.status == .on ? Ink.good : link.status == .refused ? Ink.bad : Ink.ask).frame(width: 10, height: 10)
                        // Connected needs no words.
                        if link.status != .on { Text(headline).font(.fig(19)) }
                        Spacer(minLength: 0)
                    }
                    .frame(height: 56).accessibilityElement(children: .combine).accessibilityLabel(headline)
                }
                .foregroundStyle(Ink.words).padding(.leading, 22).padding(.trailing, 84).padding(.vertical, 4).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // One question at a time, and nothing else. What you were typing waits behind it.
            ZStack {
                content.frame(maxWidth: .infinity, maxHeight: .infinity).opacity(link.state.cards.isEmpty ? 1 : 0).disabled(!link.state.cards.isEmpty)
                if let card = link.state.cards.first {
                    QuestionPage(card: card) { reply in
                        link.send(.reply(card: card.id, reply))
                        link.state.cards.removeAll { $0.id == card.id }
                    }
                    .id(card.id).transition(.opacity)
                }
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.86), value: link.state.cards)
        .background { Light(mood, round: 54, at: at) }.background { Sky(isWarm: mood == .asking, isWorking: mood == .working, at: at) }.environment(\.isOnSky, true).foregroundStyle(Ink.words)
        .confirmationDialog("Disconnect from \(link.home?.name ?? "this Mac")?", isPresented: $asksToForget, titleVisibility: .visible) { Button("Disconnect", role: .destructive) { link.forget() } }
    }
    private var headline: String {
        let name = link.home?.name ?? "Mac"
        return switch link.status {
        case .on: name
        case .refused: "Scan again"
        case .away: "Can't reach it"
        default: "Looking for it"
        }
    }
}

/// The Mac needs a yes. The whole command shows first, uncut: one hiding its end is how people get fooled.
struct QuestionPage: View {
    let card: Card, answer: (Reply) -> Void
    var body: some View {
        VStack(spacing: 22) {
            Bloom(.asking).frame(maxWidth: 210, maxHeight: 210)
            Text(card.headline).font(.fig(54)).tracking(-2.2).multilineTextAlignment(.center).minimumScaleFactor(0.5).lineLimit(3)
            if !card.whole.isEmpty {
                ScrollView { Text(card.whole).font(.system(size: 16, design: .monospaced)).foregroundStyle(Ink.deep).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(18) }
                    .scrollBounceBehavior(.basedOnSize).frame(maxHeight: 220).fixedSize(horizontal: false, vertical: true).background(.white.opacity(0.92), in: .rect(cornerRadius: 24, style: .continuous))
            }
            HStack(spacing: 10) {
                choice("No", .no)
                if card.offersAlways { choice("Always", .always) }
                choice("Yes", .yes, isMain: true)
            }
        }
        .padding(.horizontal, 18).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func choice(_ name: String, _ reply: Reply, isMain: Bool = false) -> some View {
        Button { answer(reply) } label: { Text(name).font(.fig(23)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(isMain ? Ink.deep : .white).frame(maxWidth: .infinity).frame(height: 68).background(isMain ? .white : Ink.shade, in: Capsule()).contentShape(Capsule()) }.buttonStyle(Petals())
    }
}

// MARK: - Hello

public struct WelcomePage: View {
    let link: Link, at: Double?
    @State private var isScanning = false
    public init(link: Link, at: Double? = nil) { (self.link, self.at) = (link, at) }

    public var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Bloom(.resting, at: at).frame(maxWidth: 380, maxHeight: 380).padding(.horizontal, -20)
            Text("Perch").font(.fig(104)).tracking(-5).minimumScaleFactor(0.6).lineLimit(1)
            Spacer()
            #if os(iOS)
                Button { isScanning = true } label: { Text("Scan your Mac").frame(maxWidth: .infinity) }.buttonStyle(Pill(main: true, tall: 68))
            #endif
            PasteButton(payloadType: String.self) { words in Task { @MainActor in take(words.first ?? "") } }.labelStyle(.iconOnly).buttonBorderShape(.circle).tint(Ink.deep).padding(.top, 14)
        }
        .padding(.horizontal, 28).padding(.bottom, 24).frame(maxWidth: .infinity, maxHeight: .infinity).background { Sky(at: at) }.foregroundStyle(Ink.words)
        #if os(iOS)
            .sheet(isPresented: $isScanning) { ScanPage { isScanning = false; take($0) } }
        #endif
    }
    private func take(_ text: String) {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), let invite = Invite(link: url) else { return link.trouble = "Not a Perch code" }
        link.pair(invite)
    }
}

// MARK: - Ask

public struct AskPage: View {
    let link: Link, at: Double?
    @State private var draft = ""
    @State private var seen: UUID?
    @State private var ear = Ear()
    @State private var pressed: Date?
    @State private var spot: Browse?
    /// How far the finger was at the last step, and whether it took one.
    @State private var slid = CGSize.zero
    @State private var hasSlid = false
    @State private var slidAt = Date.distantPast
    @FocusState private var isTyping: Bool
    public init(link: Link, at: Double? = nil, spot: Browse? = nil) { (self.link, self.at) = (link, at); _spot = State(initialValue: spot) }
    private var working: Turn? { link.state.turns.last { $0.state == .working } }

    public var body: some View {
        VStack(spacing: 0) {
            if let spot, !ear.isOn { ideas(spot).transition(.opacity) } else if ear.isOn || link.state.turns.isEmpty {
                // Touch the petals and talk. Touch again and it's on its way.
                VStack(spacing: 10) {
                    petals(ear.isOn ? .listening : .resting, 380)
                    if ear.isOn { Text(ear.words.isEmpty ? "Listening" : ear.words.newest).font(.fig(48)).tracking(-1.8).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.5) }
                }
                .padding(.horizontal, 20).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle()).onTapGesture { isTyping = false }
            } else {
                // One job per page. Swipe for the earlier ones.
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) { ForEach(link.state.turns) { turn in TurnPage(turn: turn, tidy: { link.send(.tidy(turn.id, $0)) }) { petals(turn.state == .working ? .thinking : .resting, turn.state == .working ? 340 : 230) }.containerRelativeFrame(.horizontal).id(turn.id) } }.scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging).scrollPosition(id: $seen).defaultScrollAnchor(.trailing).scrollIndicators(.hidden)
                .onChange(of: link.state.turns.last?.id) { _, last in withAnimation(.spring(response: 0.4, dampingFraction: 1)) { seen = last } }
                .sensoryFeedback(.success, trigger: working == nil) { _, isDone in isDone }
            }
            bar
        }
        .animation(.spring(response: 0.36, dampingFraction: 1), value: spot == nil)
        .sensoryFeedback(.selection, trigger: spot)
        // They're for a new task, so whatever the Mac says goes before them.
        .onChange(of: link.state.turns.last?.id) { spot = nil }.onChange(of: link.state.turns.last?.state) { spot = nil }.onChange(of: link.state.cards) { spot = nil }
        .onChange(of: draft) { if !draft.isEmpty { spot = nil } }.onChange(of: link.status) { if link.status != .on { spot = nil } }
    }

    // MARK: Ideas: swipe across for the shelves, up for the sentences

    /// What you asked before comes first.
    private func open() {
        var asked: [String] = []
        for words in link.state.turns.reversed().map(\.ask) where words.isBrief && !asked.contains(words) { asked.append(words) }
        isTyping = false
        spot = Browse(after: Array(asked.prefix(5)))
    }
    private func ideas(_ spot: Browse) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            petals(.resting, 190)
            Rail(spot, wide: 56) { look(across: $0) }.frame(maxWidth: .infinity).padding(.top, 30).padding(.bottom, 14)
            Column(spot, tall: 64, isCentred: true, pick: { if !hasSlid, Date.now.timeIntervalSince(slidAt) > 0.25 { ask(spot.picked.words) } }) { look(down: $0) }.frame(maxWidth: 420).background { Lens() }.padding(.horizontal, 20)
            Color.clear.frame(height: 76)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        // A finger that slid didn't tap, so it never sends anything.
        .highPriorityGesture(DragGesture(minimumDistance: 12).onChanged { slide($0.translation) }.onEnded { _ in (slid, hasSlid, slidAt) = (.zero, false, .now) })
    }
    private func look(across: Int = 0, down: Int = 0) {
        guard var next = spot else { return }
        spot = next.look(across: across, down: down) ? next : nil
    }
    /// The ideas go with the finger, a step at a time. Only a new touch steps out.
    private func slide(_ far: CGSize) {
        guard let spot else { return }
        let x = far.width - slid.width, y = far.height - slid.height, isAcross = abs(x) > abs(y), much = isAcross ? x : y
        guard abs(much) >= (isAcross ? 56 : 44) else { return }
        let by = much < 0 ? 1 : -1, isOut = by < 0 && (isAcross ? spot.shelf : spot.idea) == 0
        if isOut, hasSlid { return }
        (slid, hasSlid) = (far, true)
        if isAcross { look(across: by) } else { look(down: by) }
    }
    private var bar: some View {
        VStack(spacing: 10) {
            if let trouble = ear.trouble { Text(trouble).font(.system(size: 14)).foregroundStyle(Ink.bad).multilineTextAlignment(.center) }
            // One bar, and one button in it: send what's typed, stop the job, or talk.
            HStack(spacing: 8) {
                if ear.isOn {
                    Button { ear.cancel() } label: { sign("xmark", isMain: false) }.buttonStyle(.plain).accessibilityLabel("Cancel")
                } else {
                    TextField("Ask your Mac", text: $draft, prompt: Text("Ask your Mac").foregroundStyle(Ink.deep.opacity(0.62)), axis: .vertical).textFieldStyle(.plain).font(.fig(21, bold: false)).foregroundStyle(Ink.deep).tint(Ink.deep).environment(\.colorScheme, .light).lineLimit(1...4).focused($isTyping).submitLabel(.send).padding(.leading, 18)
                        // A field that grows adds a line on return. Here return sends.
                        .onChange(of: draft) { if draft.hasSuffix("\n") { ask(draft) } }.onSubmit { ask(draft) }
                }
                if draft.isEmpty, !ear.isOn, spot != nil || working == nil { reach }
                if let spot, !ear.isOn {
                    Button { ask(spot.picked.words) } label: { sign("arrow.up") }.buttonStyle(.plain).accessibilityLabel("Send")
                } else if !draft.trimmingCharacters(in: .whitespaces).isEmpty, !ear.isOn {
                    Button { ask(draft) } label: { sign("arrow.up") }.buttonStyle(.plain).accessibilityLabel("Send")
                } else if let working, !ear.isOn {
                    Button { link.send(.stop(working.id)) } label: { sign("stop.fill") }.buttonStyle(.plain).accessibilityLabel("Stop")
                } else { talk }
            }
            .padding(8).frame(minHeight: 72).background(.white, in: .rect(cornerRadius: 36, style: .continuous)).shadow(color: Ink.deep.opacity(0.2), radius: 20, y: 10)
        }
        .padding(.horizontal, 14).padding(.vertical, 10).disabled(link.status != .on).opacity(link.status == .on ? 1 : 0.5)
    }
    private var reach: some View {
        Button { if spot == nil { open() } else { spot = nil } } label: {
            Image(systemName: spot == nil ? "chevron.up" : "xmark").font(.system(size: 19, weight: .semibold)).foregroundStyle(Ink.deep.opacity(0.62)).frame(width: 44, height: 56).contentShape(Rectangle()).contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain).accessibilityLabel(spot == nil ? "Ideas" : "Close ideas")
    }
    private func sign(_ symbol: String, isMain: Bool = true) -> some View { Image(systemName: symbol).font(.system(size: 23, weight: .semibold)).foregroundStyle(isMain ? .white : Ink.deep).frame(width: 56, height: 56).background(isMain ? Ink.deep : Ink.deep.opacity(0.1), in: Circle()).contentShape(Circle()) }
    private func petals(_ mood: Bloom.Mood, _ size: CGFloat) -> some View {
        Button { (isTyping, spot) = (false, nil); if ear.isOn { heard() } else { Task { await ear.start() } } } label: { Bloom(mood, level: ear.level, at: at).frame(maxWidth: size, maxHeight: size).contentShape(Rectangle()) }
            .buttonStyle(Petals()).disabled(link.status != .on).accessibilityLabel(ear.isOn ? "Send" : "Talk")
    }
    /// Hold it and let go, or tap once to start and once to send.
    private var talk: some View {
        sign(ear.isOn ? "arrow.up" : "mic.fill")
            .scaleEffect(pressed == nil ? 1 : 1.12).animation(.spring(response: 0.25, dampingFraction: 0.7), value: pressed)
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in
                guard pressed == nil else { return }
                pressed = .now
                if !ear.isOn { Task { await ear.start() } } else { pressed = .distantPast }
            }.onEnded { _ in
                let since = pressed.map { Date.now.timeIntervalSince($0) } ?? 0
                pressed = nil
                if since > 0.35 { heard() }
            })
            .sensoryFeedback(.impact, trigger: ear.isOn)
            .accessibilityLabel(ear.isOn ? "Send" : "Talk").accessibilityAddTraits(.isButton).accessibilityAction { if ear.isOn { heard() } else { Task { await ear.start() } } }
    }
    private func heard() { Task { let words = await ear.finish(); if !words.isEmpty { ask(words) } } }
    private func ask(_ words: String) {
        (draft, spot) = ("", nil)
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        if !words.isEmpty { link.send(.ask(words)) }
    }
}

private struct Petals: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.scaleEffect(configuration.isPressed ? 0.95 : 1).animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed) }
}

/// One job: working, or what came of it.
struct TurnPage<Picture: View>: View {
    let turn: Turn, tidy: (Tidy) -> Void
    @ViewBuilder let picture: Picture
    @State private var isReading = false
    var body: some View {
        VStack(spacing: 20) {
            picture
            Text(turn.state == .working ? turn.step ?? "Thinking" : turn.headline).font(.fig(56)).tracking(-2.2).multilineTextAlignment(.center).minimumScaleFactor(0.5).lineLimit(3).contentTransition(.opacity)
            if turn.state != .working, turn.mess != nil || turn.more != nil {
                // As big as fits on one line.
                ViewThatFits(in: .horizontal) { choices(58); choices(50); choices(44); choices(38) }
                if isReading, let more = turn.more { ScrollView { Text(more.rich).font(.system(size: 18)).tint(Ink.words).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.scrollBounceBehavior(.basedOnSize).frame(maxHeight: 220).fixedSize(horizontal: false, vertical: true).transition(.opacity) }
            }
        }
        .padding(.horizontal, 18).frame(maxHeight: .infinity).accessibilityHint(turn.ask)
        .animation(.spring(response: 0.4, dampingFraction: 1), value: turn).animation(.spring(response: 0.36, dampingFraction: 1), value: isReading)
    }
    private func choices(_ tall: CGFloat) -> some View {
        HStack(spacing: 10) {
            if let mess = turn.mess { TidyRow(mess, tall: tall, act: tidy) }
            if turn.more != nil { Button { isReading.toggle() } label: { Label("Read it all", systemImage: "ellipsis") }.buttonStyle(Dot(tall, on: isReading)) }
        }
    }
}

// MARK: - Controls

public struct ControlsPage: View {
    let link: Link
    public init(link: Link) { self.link = link }
    private var state: MacState { link.state }

    public var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                music
                VStack(spacing: 12) {
                    if state.volume >= 0 { Bar("Volume", symbol: state.muted ? "speaker.slash.fill" : "speaker.wave.3.fill", value: Binding { state.muted ? 0 : state.volume } set: { link.dial(.volume(.to($0))) }, tall: 54) }
                    if let bright = state.brightness { Bar("Brightness", symbol: "sun.max.fill", value: Binding { bright } set: { link.dial(.brightness(.to($0))) }, tall: 54) }
                }
                if let ends = state.timerEnds {
                    HStack { Image(systemName: "timer").foregroundStyle(Ink.soft); TimerText(ends: ends).font(.fig(22)); Spacer(); Button { link.act(.stopTimer) } label: { Label("Stop", systemImage: "stop.fill") }.buttonStyle(Dot(40)) }
                }
            }
            .padding(18)
        }
        .disabled(link.status != .on).opacity(link.status == .on ? 1 : 0.5)
    }
    private var music: some View {
        VStack(spacing: 18) {
            VStack(spacing: 3) {
                Text((state.playing?.title ?? " ").words()).font(.fig(22)).lineLimit(1)
            }
            HStack(spacing: 22) {
                Button { link.act(.previous) } label: { Label("Back", systemImage: "backward.fill") }.buttonStyle(Dot(54))
                Button { link.act(.playPause) } label: { Label(state.playing?.isPlaying == true ? "Pause" : "Play", systemImage: state.playing?.isPlaying == true ? "pause.fill" : "play.fill") }.buttonStyle(Dot(72, on: true))
                Button { link.act(.next) } label: { Label("Next", systemImage: "forward.fill") }.buttonStyle(Dot(54))
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 8)
    }
}

// MARK: - Trackpad

public struct TrackpadPage: View {
    let link: Link
    @State private var text = ""
    @State private var held: Set<String> = []
    @State private var clicks = 0
    @FocusState private var isTyping: Bool
    public init(link: Link) { self.link = link }

    public var body: some View {
        VStack(spacing: 12) {
            if link.status == .on, !link.state.canTouch { Missing(symbol: "cursorarrow.click", words: "Allow on your Mac") } else {
                PadView { touch in if case .click = touch { clicks += 1 }; link.send(.touch(touch)) }
                    .background(Ink.shade, in: .rect(cornerRadius: 34, style: .continuous))
                    .sensoryFeedback(.impact(weight: .light), trigger: clicks).accessibilityLabel("Trackpad")
                ScrollView(.horizontal) {
                    HStack(spacing: 7) {
                        ForEach([("⌘", "command"), ("⌥", "option"), ("⌃", "control"), ("⇧", "shift")], id: \.1) { sign, name in
                            Button { if held.remove(name) == nil { held.insert(name) } } label: { Text(sign) }.buttonStyle(Pill(main: held.contains(name), tall: 40)).accessibilityLabel(name)
                        }
                        ForEach([("⎋", "escape"), ("⇥", "tab"), ("←", "left"), ("↓", "down"), ("↑", "up"), ("→", "right"), ("␣", "space"), ("⏎", "return")], id: \.1) { sign, name in Button(sign) { press(name) }.buttonStyle(Pill(tall: 40)).accessibilityLabel(name) }
                    }
                }
                .scrollIndicators(.hidden)
                // Letters go over as they're typed. One space always sits in the field, so delete has something to take away.
                TextField("Type on your Mac", text: $text, prompt: Text("Type on your Mac").foregroundStyle(Ink.deep.opacity(0.62))).textFieldStyle(.plain).font(.fig(18, bold: false)).foregroundStyle(Ink.deep).tint(Ink.deep).environment(\.colorScheme, .light).focused($isTyping).autocorrectionDisabled()
                    .padding(.horizontal, 20).frame(height: 52).background(.white, in: Capsule())
                    .onChange(of: isTyping) { text = isTyping ? "\u{200B}" : "" }
                    .onChange(of: text) { old, new in typed(old, new) }
                    .onSubmit { press("return"); isTyping = true }
                #if os(iOS)
                    .textInputAutocapitalization(.never)
                #endif
            }
        }
        .padding(14).disabled(link.status != .on).opacity(link.status == .on ? 1 : 0.5)
    }
    private func press(_ key: String) { link.send(.press(key: key, with: Array(held))); held = [] }
    private func typed(_ old: String, _ new: String) {
        guard isTyping, new != old else { return }
        // Swipe typing and autocorrect change the middle, so take back to where they still agree.
        let same = zip(old, new).prefix { $0 == $1 }.count, gone = old.count - same, fresh = String(new.dropFirst(same)).filter { $0 != "\u{200B}" }
        // The field was just emptied on purpose.
        if new == "\u{200B}" && old.isEmpty { return }
        for _ in 0..<gone { link.send(.press(key: "delete", with: [])) }
        if !held.isEmpty, let one = fresh.first { press(String(one).lowercased()) } else if !fresh.isEmpty { link.send(.type(fresh)) }
        if new.isEmpty { text = "\u{200B}" }
    }
}

struct Missing: View {
    let symbol: String, words: String
    var body: some View {
        VStack(spacing: 16) { Image(systemName: symbol).font(.system(size: 40, weight: .medium)).foregroundStyle(Ink.soft); Text(words).font(.system(size: 17)).foregroundStyle(Ink.soft).multilineTextAlignment(.center) }
            .padding(30).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Screen

public struct ScreenPage: View {
    let link: Link, isShown: Bool
    @State private var zoom = 1.0
    @State private var pinch = 1.0
    @State private var place = CGSize.zero
    @State private var last: (at: Date, spot: CGPoint, count: Int)?
    @State private var began: Date?
    @State private var walked = CGSize.zero
    @State private var clicks = 0
    public init(link: Link, isShown: Bool = true) { (self.link, self.isShown) = (link, isShown) }
    private struct Need: Equatable { var isShown: Bool, isOn: Bool, canSee: Bool }

    public var body: some View {
        Group {
            if link.status == .on, !link.state.canSee { Missing(symbol: "eye", words: "Allow on your Mac") } else if let image = link.screen { picture(image) } else { ProgressView().tint(Ink.words).frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .onChange(of: Need(isShown: isShown, isOn: link.status == .on, canSee: link.state.canSee), initial: true) { old, new in
            if new.isShown, new.isOn, new.canSee { link.send(.watch(width: 1600)) } else if old.isShown, !new.isShown { link.send(.watch(width: nil)); link.screen = nil }
        }
        .onDisappear { link.send(.watch(width: nil)) }
    }
    private func picture(_ image: CGImage) -> some View {
        GeometryReader { space in
            let ratio = CGFloat(image.width) / CGFloat(max(image.height, 1)), fit = min(space.size.width, space.size.height * ratio), size = CGSize(width: fit * zoom * pinch, height: fit * zoom * pinch / ratio)
            Image(decorative: image, scale: 1).resizable().interpolation(.high).frame(width: size.width, height: size.height).clipShape(.rect(cornerRadius: 10, style: .continuous))
                .position(x: space.size.width / 2 + place.width, y: space.size.height / 2 + place.height)
                .frame(width: space.size.width, height: space.size.height).contentShape(Rectangle())
                .gesture(finger(space.size, size))
                .simultaneousGesture(MagnifyGesture().onChanged { pinch = min(max($0.magnification, 1 / zoom), 6 / zoom) }.onEnded { _ in
                    (zoom, pinch) = (min(max(zoom * pinch, 1), 6), 1)
                    withAnimation(.smooth(duration: 0.2)) { place = kept(place, space.size, CGSize(width: fit * zoom, height: fit * zoom / ratio)) }
                })
        }
        .clipped().sensoryFeedback(.impact(weight: .light), trigger: clicks)
        .overlay(alignment: .bottomTrailing) { if zoom > 1 { Button { withAnimation(.smooth(duration: 0.25)) { (zoom, place) = (1, .zero) } } label: { Label("Whole screen", systemImage: "arrow.down.right.and.arrow.up.left") }.buttonStyle(Dot(44)).padding(14) } }
        .accessibilityLabel("Your Mac's screen")
    }
    /// A tap clicks there, a long one right-clicks, and sliding moves the picture, or scrolls when all of it fits.
    private func finger(_ space: CGSize, _ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0).onChanged { drag in
            if began == nil { (began, walked) = (.now, .zero) }
            guard pinch == 1, hypot(drag.translation.width, drag.translation.height) > 10 || walked != .zero else { return }
            let step = CGSize(width: drag.translation.width - walked.width, height: drag.translation.height - walked.height)
            walked = drag.translation
            if zoom > 1 { place = kept(CGSize(width: place.width + step.width, height: place.height + step.height), space, size) } else {
                if step == drag.translation, let spot = spot(drag.startLocation, space, size) { link.send(.touch(.go(x: spot.x, y: spot.y))) }
                link.send(.touch(.scroll(dx: step.width * 2, dy: step.height * 2)))
            }
        }.onEnded { drag in
            defer { began = nil }
            guard walked == .zero, pinch == 1, let began, let spot = spot(drag.location, space, size) else { return }
            let isLong = Date.now.timeIntervalSince(began) > 0.45
            var count = 1
            if !isLong, let last, Date.now.timeIntervalSince(last.at) < 0.4, hypot(last.spot.x - drag.location.x, last.spot.y - drag.location.y) < 24 { count = min(last.count + 1, 3) }
            last = isLong ? nil : (.now, drag.location, count)
            link.send(.touch(.go(x: spot.x, y: spot.y)))
            link.send(.touch(.click(right: isLong, count: count)))
            clicks += 1
        }
    }
    private func spot(_ point: CGPoint, _ space: CGSize, _ size: CGSize) -> CGPoint? {
        let x = (point.x - space.width / 2 - place.width) / size.width + 0.5, y = (point.y - space.height / 2 - place.height) / size.height + 0.5
        return (0...1).contains(x) && (0...1).contains(y) ? CGPoint(x: x, y: y) : nil
    }
    /// The picture can't be pushed off the edge.
    private func kept(_ want: CGSize, _ space: CGSize, _ size: CGSize) -> CGSize {
        let w = max(0, (size.width - space.width) / 2), h = max(0, (size.height - space.height) / 2)
        return CGSize(width: min(max(want.width, -w), w), height: min(max(want.height, -h), h))
    }
}
