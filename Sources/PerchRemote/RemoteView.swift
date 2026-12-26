// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The phone app: four tabs, and a card on top whenever the Mac needs a yes.

import PerchKit
import PerchUI
import SwiftUI

public struct RemoteView: View {
    @Bindable var link: Link
    @State private var tab = Tab.ask
    @State private var offered: Invite?
    @Environment(\.scenePhase) private var phase
    enum Tab: String, Hashable { case ask, controls, trackpad, screen }
    public init(link: Link, first: String = "ask") { self.link = link; _tab = State(initialValue: Tab(rawValue: first) ?? .ask) }

    public var body: some View {
        asking.tint(Ink.words)
            .onChange(of: phase, initial: true) { if phase == .active { link.start() } else if phase == .background { link.stop() } }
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
        TabView(selection: $tab) {
            SwiftUI.Tab(value: Tab.ask) { page { AskPage(link: link) } } label: { Image(systemName: "sparkle").accessibilityLabel("Ask") }
            SwiftUI.Tab(value: Tab.controls) { page { ControlsPage(link: link) } } label: { Image(systemName: "slider.horizontal.3").accessibilityLabel("Controls") }
            SwiftUI.Tab(value: Tab.trackpad) { page { TrackpadPage(link: link) } } label: { Image(systemName: "hand.point.up.left.fill").accessibilityLabel("Trackpad") }
            SwiftUI.Tab(value: Tab.screen) { page { ScreenPage(link: link, isShown: tab == .screen) } } label: { Image(systemName: "macbook").accessibilityLabel("Screen") }
        }
    }
    private func page(_ content: () -> some View) -> some View { PageFrame(link: link, content: content) }
}

/// The name on top, the card when there's one, and paper behind.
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
                        Circle().fill(link.status == .on ? Ink.good : link.status == .refused ? Ink.bad : Ink.ask).frame(width: 7, height: 7)
                        // Connected needs no words.
                        if link.status != .on { Caps(headline, size: 11) }
                        Spacer(minLength: 0)
                    }
                    .frame(height: 40).accessibilityElement(children: .combine).accessibilityLabel(headline)
                }
                .foregroundStyle(Ink.words).padding(.horizontal, 18).padding(.bottom, 8).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let card = link.state.cards.first {
                CardView(card, size: 16) { reply in
                    link.send(.reply(card: card.id, reply))
                    link.state.cards.removeAll { $0.id == card.id }
                }
                .padding(16).background(Ink.wash, in: .rect(cornerRadius: 28, style: .continuous)).padding(.horizontal, 14).padding(.bottom, 8).id(card.id)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.86), value: link.state.cards)
        .background { Light(mood, round: 54, at: at) }.background(Ink.paper).foregroundStyle(Ink.words)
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

// MARK: - Hello

public struct WelcomePage: View {
    let link: Link, at: Double?
    @State private var isScanning = false
    public init(link: Link, at: Double? = nil) { (self.link, self.at) = (link, at) }

    public var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Image("Bird", bundle: .main).resizable().scaledToFit().frame(maxWidth: 330).accessibilityHidden(true)
            Text("Perch").font(.script(68))
            Spacer()
            #if os(iOS)
                Button { isScanning = true } label: { Text("Scan your Mac").frame(maxWidth: .infinity) }.buttonStyle(Pill(main: true, tall: 52))
            #endif
            PasteButton(payloadType: String.self) { words in Task { @MainActor in take(words.first ?? "") } }.labelStyle(.iconOnly).buttonBorderShape(.circle).tint(Color(white: 0.38)).padding(.top, 14)
        }
        .padding(.horizontal, 28).padding(.bottom, 24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Ink.paper).foregroundStyle(Ink.words)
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
    @FocusState private var isTyping: Bool
    public init(link: Link, at: Double? = nil) { (self.link, self.at) = (link, at) }
    private var working: Turn? { link.state.turns.last { $0.state == .working } }

    public var body: some View {
        VStack(spacing: 0) {
            if link.state.turns.isEmpty { Text("Perch").font(.script(72)).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle()).onTapGesture { isTyping = false } } else {
                // One job per page. Swipe for the earlier ones.
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) { ForEach(link.state.turns) { turn in TurnPage(turn: turn, at: at).containerRelativeFrame(.horizontal).id(turn.id) } }.scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging).scrollPosition(id: $seen).defaultScrollAnchor(.trailing).scrollIndicators(.hidden)
                .onChange(of: link.state.turns.last?.id) { _, last in withAnimation(.spring(response: 0.4, dampingFraction: 1)) { seen = last } }
                .sensoryFeedback(.success, trigger: working == nil) { _, isDone in isDone }
            }
            bar
        }
    }
    private var bar: some View {
        VStack(spacing: 10) {
            if let trouble = ear.trouble { Text(trouble).font(.system(size: 14)).foregroundStyle(Ink.bad).multilineTextAlignment(.center) }
            HStack(spacing: 10) {
                if !link.state.turns.isEmpty, !ear.isOn {
                    Button { if let working { link.send(.stop(working.id)) } else { link.send(.fresh) } } label: { Label(working == nil ? "Clear" : "Stop", systemImage: working == nil ? "xmark" : "stop.fill") }.buttonStyle(Dot(46, on: working != nil))
                }
                Group {
                    if ear.isOn {
                        HStack(spacing: 10) {
                            Orb(.listening, level: ear.level, at: at).frame(width: 30, height: 30)
                            Text(ear.words.isEmpty ? "Listening" : ear.words.newest).font(.system(size: 17)).foregroundStyle(ear.words.isEmpty ? Ink.soft : Ink.words).lineLimit(1).truncationMode(.head)
                            Spacer(minLength: 0)
                            Button { ear.cancel() } label: { Label("Cancel", systemImage: "xmark") }.buttonStyle(Dot(30))
                        }
                    } else {
                        TextField("Ask your Mac", text: $draft, prompt: Text(link.state.turns.isEmpty ? "Ask your Mac" : "Ask").foregroundStyle(Ink.faint), axis: .vertical).textFieldStyle(.plain).font(.system(size: 17)).lineLimit(1...5).focused($isTyping).submitLabel(.send)
                            // A field that grows adds a line on return. Here return sends.
                            .onChange(of: draft) { if draft.hasSuffix("\n") { ask(draft) } }.onSubmit { ask(draft) }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 46).background(Ink.wash, in: .rect(cornerRadius: 23, style: .continuous))
                if draft.trimmingCharacters(in: .whitespaces).isEmpty || ear.isOn { talk } else {
                    Button { ask(draft) } label: { Label("Send", systemImage: "arrow.up") }.buttonStyle(Dot(46, on: true))
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10).disabled(link.status != .on).opacity(link.status == .on ? 1 : 0.5)
    }
    /// Hold it and let go, or tap once to start and once to send.
    private var talk: some View {
        Image(systemName: ear.isOn ? "arrow.up" : "mic.fill").font(.system(size: 19, weight: .semibold)).foregroundStyle(Ink.paper).frame(width: 46, height: 46).background(Ink.solid, in: Circle())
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
        draft = ""
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        if !words.isEmpty { link.send(.ask(words)) }
    }
}

/// One job: working, or what came of it.
struct TurnPage: View {
    let turn: Turn, at: Double?
    @State private var isReading = false
    var body: some View {
        VStack(spacing: 18) {
            if turn.state == .working {
                Orb(.thinking, at: at).frame(width: 170, height: 170)
                Trail(turn.trail, size: 20).padding(.top, 10)
                Text(turn.step ?? "Thinking").font(.system(size: 21, weight: .semibold)).lineLimit(1).contentTransition(.opacity)
            } else {
                Image(systemName: turn.state == .stopped ? "stop.circle.fill" : turn.state == .failed ? "exclamationmark.circle.fill" : turn.files.isEmpty ? "checkmark.circle.fill" : "doc.fill")
                    .font(.system(size: 76, weight: .medium)).foregroundStyle(turn.state == .done ? Ink.good : turn.state == .failed ? Ink.ask : Ink.soft)
                Text(turn.headline).font(.system(size: 30, weight: .bold)).multilineTextAlignment(.center).minimumScaleFactor(0.6).lineLimit(2)
                if let more = turn.more {
                    Button { isReading.toggle() } label: { Label("Read it all", systemImage: "ellipsis") }.buttonStyle(Dot(44, on: isReading))
                    if isReading { ScrollView { Text(more.rich).font(.system(size: 17)).foregroundStyle(Ink.soft).tint(Ink.words).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.scrollBounceBehavior(.basedOnSize).fixedSize(horizontal: false, vertical: true).frame(maxHeight: 300).transition(.opacity) }
                }
            }
        }
        .padding(.horizontal, 28).frame(maxHeight: .infinity).accessibilityHint(turn.ask)
        .animation(.spring(response: 0.4, dampingFraction: 1), value: turn).animation(.spring(response: 0.36, dampingFraction: 1), value: isReading)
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
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 18) {
                    key("moon.fill", "Dark", on: state.dark, .dark(!state.dark))
                    key("cup.and.saucer.fill", "Awake", on: state.awake, .awake(!state.awake))
                    key("lock.fill", "Lock", .lock)
                    key("camera.viewfinder", "Screenshot", .screenshot)
                }
                if let ends = state.timerEnds {
                    HStack { Image(systemName: "timer").foregroundStyle(Ink.soft); TimerText(ends: ends).font(.system(size: 22, weight: .semibold)); Spacer(); Button { link.act(.stopTimer) } label: { Label("Stop", systemImage: "stop.fill") }.buttonStyle(Dot(40)) }
                }
            }
            .padding(18)
        }
        .disabled(link.status != .on).opacity(link.status == .on ? 1 : 0.5)
        .sensoryFeedback(.selection, trigger: state.dark).sensoryFeedback(.selection, trigger: state.awake)
    }
    private func key(_ symbol: String, _ name: String, on: Bool = false, _ action: Action) -> some View {
        Button { link.act(action) } label: { Label(name, systemImage: symbol) }.buttonStyle(Dot(62, on: on)).accessibilityAddTraits(on ? .isSelected : [])
    }
    private var music: some View {
        VStack(spacing: 18) {
            VStack(spacing: 3) {
                Text((state.playing?.title ?? " ").words()).font(.system(size: 22, weight: .bold)).lineLimit(1)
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
                    .background(Ink.wash, in: .rect(cornerRadius: 34, style: .continuous))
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
                TextField("Type on your Mac", text: $text, prompt: Text("Type on your Mac").foregroundStyle(Ink.faint)).textFieldStyle(.plain).font(.system(size: 17)).focused($isTyping).autocorrectionDisabled()
                    .padding(.horizontal, 16).frame(height: 46).background(Ink.wash, in: Capsule())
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
