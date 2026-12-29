// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The island: a window at the top of the screen that is black, grows out of
//  the notch, and lets every click beside it through. On a screen without a
//  notch it's a small pill. The crown and the shape come from Gibbon.

import AppKit
import PerchKit
import PerchUI
import SwiftUI

/// What sits at the top of a screen, in points.
public struct Crown: Equatable, Sendable {
    public var hasNotch: Bool, size: CGSize, drop: CGFloat, middle: CGFloat
    public init(hasNotch: Bool, size: CGSize, drop: CGFloat, middle: CGFloat) { (self.hasNotch, self.size, self.drop, self.middle) = (hasNotch, size, drop, middle) }

    @MainActor static func on(_ screen: NSScreen) -> Crown {
        if screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea, right.minX > left.maxX {
            return Crown(hasNotch: true, size: CGSize(width: right.minX - left.maxX, height: screen.safeAreaInsets.top), drop: 0, middle: (left.maxX + right.minX) / 2)
        }
        let bar = screen.frame.maxY - screen.visibleFrame.maxY
        return Crown(hasNotch: false, size: CGSize(width: 46, height: 24), drop: bar > 24 ? (bar - 24) / 2 : 3, middle: screen.frame.midX)
    }
}

@MainActor @Observable
public final class Island {
    public static let shared = Island(brain: .shared)
    static let room = CGSize(width: 680, height: 620)

    public let brain: Brain
    public let ear: Ear
    public var crown = Crown(hasNotch: false, size: CGSize(width: 46, height: 24), drop: 4, middle: 0)
    /// Opened on purpose, with the shortcut or a click. Stays until it's done.
    public var isHeld = false
    public package(set) var isNear = false
    public var draft = "" { didSet { if !draft.isEmpty, spot != nil { spot = nil } } }
    /// Where you are in the ideas. Nil while the field is plain.
    public private(set) var spot: Browse?
    /// Nobody ever asked anything here, so the empty field shows an example.
    public private(set) var isNew = !UserDefaults.standard.bool(forKey: "asked")
    /// The words are on their way from your mouth, not from your fingers.
    public private(set) var isHearing = false
    /// Somebody's ESP32 started it, so only that one may hear what was heard.
    @ObservationIgnored private(set) var isRemote = false
    /// All of the answer is open.
    public var isReading = false
    /// The next words go to the job on show.
    public private(set) var isAdding = false
    /// Goes up when the text field should take the keyboard.
    private(set) var focus = 0
    @ObservationIgnored var shape = CGRect.zero
    @ObservationIgnored private var panel: Panel?
    @ObservationIgnored private var sky: NSPanel?
    @ObservationIgnored private var setting: Task<Void, Never>?
    nonisolated static let light = "Perch light"
    @ObservationIgnored private var cooling: Task<Void, Never>?
    @ObservationIgnored private var leaving: Task<Void, Never>?
    @ObservationIgnored private var pressed: Date?
    @ObservationIgnored private var watch: [Any] = []
    @ObservationIgnored private var slid = CGSize.zero
    @ObservationIgnored private var offered: Date?

    public init(brain: Brain, ear: Ear? = nil) { (self.brain, self.ear) = (brain, ear ?? Ear()); isHearing = ear?.isOn == true }

    public var isOpen: Bool { isHeld || isNear || isHearing || !brain.cards.isEmpty || Clock.shared.isRinging }

    // MARK: Coming and going

    func start() {
        place(NSScreen.screens.first)
        let changed: @Sendable (Notification) -> Void = { _ in MainActor.assumeIsolated { Island.shared.place(NSScreen.screens.first) } }
        watch.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main, using: changed))
        watch.append(NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window is Panel else { return event }
            let key = event.keyCode, isPlain = event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift])
            return MainActor.assumeIsolated { Island.shared.press(key, isPlain) } ? nil : event
        } as Any)
        watch.append(NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard event.window is Panel, event.momentumPhase.isEmpty else { return event }
            let by = CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY), isNew = event.phase == .began, far = event.hasPreciseScrollingDeltas ? 36.0 : 1
            MainActor.assumeIsolated { Island.shared.slide(by, isNew: isNew, far: far) }
            return event
        } as Any)
        panel?.orderFrontRegardless()
        brain.watch { [weak self] in self?.isOpen == true || Phones.shared.isWatched }
        follow()
        glow()
    }
    private func place(_ screen: NSScreen?) {
        guard let screen else { return }
        let panel = panel ?? make()
        crown = Crown.on(screen)
        panel.setFrame(CGRect(x: (crown.middle - Self.room.width / 2).rounded(), y: screen.frame.maxY - Self.room.height, width: Self.room.width, height: Self.room.height), display: true)
        let sky = sky ?? makeSky()
        sky.setFrame(screen.frame, display: true)
        self.screen = screen.frame
    }
    /// The screen the island is on. The light follows its edge.
    private(set) var screen = CGRect.zero
    private func makeSky() -> NSPanel {
        let sky = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        (sky.backgroundColor, sky.isOpaque, sky.hasShadow, sky.hidesOnDeactivate, sky.isReleasedWhenClosed, sky.ignoresMouseEvents) = (.clear, false, false, false, false, true)
        sky.title = Self.light
        sky.level = .statusBar
        sky.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = NSHostingView(rootView: SkyView(island: self))
        view.sizingOptions = []
        sky.contentView = view
        self.sky = sky
        return sky
    }
    public var mood: Light.Mood? { !brain.cards.isEmpty ? .asking : isBlooming ? .done : brain.working.contains { brain.isJob($0.id) } ? .working : nil }
    /// The light's window is only there while there is light.
    private func glow() {
        let mood = withObservationTracking { self.mood } onChange: { [weak self] in Task { @MainActor in self?.glow() } }
        setting?.cancel()
        if mood != nil { sky?.orderFrontRegardless(); panel?.orderFrontRegardless() } else {
            setting = Task { try? await Task.sleep(for: .seconds(1.4)); if !Task.isCancelled { sky?.orderOut(nil) } }
        }
    }
    /// Where Perch itself is on the screen, counted from the top left like a click is.
    var places: [CGRect] {
        let tall = NSScreen.screens.first?.frame.height ?? 0
        return NSApp.windows.filter { $0.isVisible && ($0 === panel || !$0.ignoresMouseEvents) }.map { window in
            var frame = window.frame
            // The panel is bigger than what shows of it.
            if window === panel { frame = CGRect(x: frame.minX + shape.minX, y: frame.maxY - shape.maxY, width: shape.width, height: shape.height) }
            return CGRect(x: frame.minX, y: tall - frame.maxY, width: frame.width, height: frame.height).insetBy(dx: -2, dy: -2)
        }
    }
    private func make() -> Panel {
        let panel = Panel(contentRect: CGRect(origin: .zero, size: Self.room), styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
        (panel.backgroundColor, panel.isOpaque, panel.hasShadow, panel.hidesOnDeactivate, panel.isReleasedWhenClosed) = (.clear, false, false, false, false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.appearance = NSAppearance(named: .darkAqua)
        let view = Host(rootView: IslandView(island: self))
        view.sizingOptions = []
        view.frame = CGRect(origin: .zero, size: Self.room)
        panel.contentView = view
        self.panel = panel
        return panel
    }

    func pointer(_ inside: Bool) {
        cooling?.cancel()
        guard inside != isNear else { return }
        cooling = Task {
            // Passing by to the menu bar shouldn't open it.
            try? await Task.sleep(for: .milliseconds(inside ? 130 : 320))
            guard !Task.isCancelled else { return }
            isNear = inside
            if inside { brain.refresh() } else { if !isHeld { spot = nil }; settle() }
        }
    }
    /// After an answer it stays long enough to see, then goes back up.
    private func settle() {
        leaving?.cancel()
        guard isHeld, !isNear, !isReading, !isAdding, draft.isEmpty, let turn = brain.current, turn.state != .working else { return }
        leaving = Task {
            try? await Task.sleep(for: .seconds(brain.isJob(turn.id) ? 9 : turn.state == .done ? 2.5 : 6))
            if !Task.isCancelled, !isNear, !isHearing, !isReading, !isAdding, draft.isEmpty { close() }
        }
    }
    /// A job goes on without you: the island goes up, and the light leaves it.
    private func sent() { if let id = brain.current?.id, brain.isJob(id), brain.current?.state == .working { close() } else { settle() } }
    /// When a job is done the light flows back in, and the island opens with the result,
    /// unless you're in the middle of something here.
    private func follow() {
        let before = brain.landed
        withObservationTracking { _ = brain.isWorking; _ = brain.landed } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if self.brain.landed != before { self.land() }
                self.settle()
                self.follow()
            }
        }
    }
    /// The light brightens once when a job is done.
    private(set) var isBlooming = false
    private func land() {
        isBlooming = true
        Task {
            try? await Task.sleep(for: .seconds(0.7))
            isBlooming = false
            try? await Task.sleep(for: .seconds(0.75))
            guard !isHearing, !isAdding, draft.isEmpty, let turn = brain.turns.last(where: { $0.state != .working && brain.unseen.contains($0.id) }) else { return }
            show(turn.id)
            isHeld = true
            settle()
        }
    }
    func show(_ id: UUID?) { (isReading, isAdding, spot) = (false, false, nil); brain.show(id) }
    func add() { isAdding = true; type() }
    public func close() {
        leaving?.cancel()
        if isHearing { ear.cancel() }
        (isHeld, isNear, isHearing, isReading, isAdding, draft, spot) = (false, false, false, false, false, "", nil)
        panel?.resignKey()
        panel?.orderFrontRegardless()
    }
    func escape() { if isHearing { ear.cancel(); isHearing = false } else { close() } }

    // MARK: Ideas: shelves across, sentences down

    /// The empty field, ready for a new task.
    var isHome: Bool { isOpen && brain.current == nil && brain.cards.isEmpty && !isHearing && !isAdding && !Clock.shared.isRinging }
    public var idea: Idea? { spot?.picked }
    /// One step. Right or down from the plain field opens the ideas, back past the first one closes them.
    @discardableResult
    public func look(across: Int = 0, down: Int = 0) -> Bool {
        guard isHome, draft.isEmpty else { return false }
        // Whoever moves has seen them, so Return counts again.
        offered = nil
        guard var next = spot else {
            guard across > 0 || down > 0 else { return false }
            spot = Browse(after: brain.asked)
            return true
        }
        spot = next.look(across: across, down: down) ? next : nil
        return true
    }
    /// A key in the island. True when it was meant for the ideas, or for going away.
    private func press(_ key: UInt16, _ isPlain: Bool) -> Bool {
        if key == 53 { if spot != nil { spot = nil } else { escape() }; return true }
        // Arrows also choose between characters while somebody writes Japanese or Chinese.
        guard isPlain, (panel?.firstResponder as? NSTextView)?.hasMarkedText() != true else { return false }
        return switch key { case 123: look(across: -1); case 124: look(across: 1); case 125: look(down: 1); case 126: look(down: -1); default: false }
    }
    /// Two fingers, or a wheel. The ideas go with the hand.
    private func slide(_ by: CGSize, isNew: Bool, far: CGFloat) {
        slid = isNew ? by : CGSize(width: slid.width + by.width, height: slid.height + by.height)
        let isAcross = abs(slid.width) > abs(slid.height), much = isAcross ? slid.width : slid.height
        guard abs(much) >= far else { return }
        slid = .zero
        if isAcross { look(across: much < 0 ? 1 : -1) } else { look(down: much < 0 ? 1 : -1) }
    }

    /// Opens for a new task.
    public func write() { show(nil); type() }
    /// Puts the cursor in the field.
    func type() {
        isHeld = true
        brain.refresh()
        panel?.makeKeyAndOrderFront(nil)
        focus += 1
    }

    // MARK: The shortcut: hold to talk, tap to type

    func shortcut(_ down: Bool) {
        if down {
            guard pressed == nil else { return }
            pressed = .now
            if let mouse = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) { place(mouse) }
            // Listening starts right away, so the first word is never lost.
            listen()
        } else if let since = pressed {
            pressed = nil
            if Date.now.timeIntervalSince(since) < 0.3 {
                ear.cancel()
                isHearing = false
                // The shortcut always means something new. Typing under a job adds to that one.
                if isHeld, draft.isEmpty { close() } else { write() }
            } else { heard() }
        }
    }
    public func listen(adding: Bool = false) {
        leaving?.cancel()
        (isAdding, spot) = (adding, nil)
        (isHearing, isHeld, isRemote) = (true, true, false)
        // An app's name is easier to hear when you expect it.
        ear.hints = Ear.hints(open: Apps.open, all: Apps.all.keys.sorted())
        Task { await ear.start() }
    }
    /// Somebody holds the button of their ESP32: yes starts, no sends it, nil forgets it.
    func remote(_ on: Bool?) {
        switch on {
        case true?:
            // Never in a room where nobody could see it. And you can hear that it starts.
            guard !isHearing, !Self.isLocked else { return }
            NSSound(named: "Pop")?.play()
            listen()
            isRemote = true
        // The keyboard's own hold isn't theirs to end.
        case false?: if isRemote { isRemote = false; heard() }
        case nil: if isRemote { (isRemote, isHearing) = (false, false); ear.cancel(); close() }
        }
    }
    private static var isLocked: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true }
    public func heard() {
        guard isHearing else { return }
        Task {
            let words = await ear.finish()
            isHearing = false
            if !words.isEmpty { ask(words) } else if ear.trouble == nil { close() } else { show(nil) }
        }
    }
    public func send() {
        // Nothing written? Then here's what you could say.
        if draft.isEmpty, spot == nil { look(down: 1); offered = .now; return type() }
        // Return twice in a hurry isn't a yes to the first idea.
        if draft.isEmpty, let offered, Date.now.timeIntervalSince(offered) < 0.6 { return }
        let words = draft.isEmpty ? idea?.words ?? "" : draft
        (draft, spot) = ("", nil)
        ask(words)
    }
    private func ask(_ words: String) {
        let following = isAdding ? brain.current?.id : nil
        (isAdding, isReading) = (false, false)
        if isNew { isNew = false; UserDefaults.standard.set(true, forKey: "asked") }
        brain.ask(words, following: following)
        sent()
    }
}

public struct SkyView: View {
    let island: Island, at: Double?, far: Double
    public init(island: Island, at: Double? = nil, far: Double = 1) { (self.island, self.at, self.far) = (island, at, far) }
    public var body: some View {
        let crown = island.crown, wide = crown.size.width + (crown.hasNotch ? 80 : 0)
        let mood: Light.Mood? = at != nil && island.mood == nil && island.brain.isWorking ? .working : island.mood
        Light(mood, dip: Light.Dip(size: CGSize(width: wide, height: crown.drop + crown.size.height), middle: at == nil ? crown.middle - island.screen.midX : 0), at: at, far: far)
    }
}

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    /// macOS pushes windows down from under the menu bar. This one belongs there.
    override func constrainFrameRect(_ frame: NSRect, to screen: NSScreen?) -> NSRect { frame }
}
private final class Host: NSHostingView<IslandView> {
    private var area: NSTrackingArea?
    /// SwiftUI's hover sleeps while another app is in front, which is all the time here.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        area = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited], owner: self)
        addTrackingArea(area!)
    }
    private func look(_ event: NSEvent) { Island.shared.pointer(Island.shared.shape.insetBy(dx: -4, dy: -4).contains(convert(event.locationInWindow, from: nil))) }
    override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); look(event) }
    override func mouseMoved(with event: NSEvent) { super.mouseMoved(with: event); look(event) }
    override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); Island.shared.pointer(false) }
    override func hitTest(_ point: NSPoint) -> NSView? { Island.shared.shape.contains(convert(point, from: superview)) ? super.hitTest(point) : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Black, with top corners that flare into the edge of the screen like the real one. No flare makes it a plain pill.
struct NotchShape: Shape {
    var flare: CGFloat, round: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> { get { .init(flare, round) } set { (flare, round) = (newValue.first, newValue.second) } }
    func path(in r: CGRect) -> Path {
        guard flare > 0 else { return Path(roundedRect: r, cornerRadius: min(round, r.height / 2), style: .continuous) }
        let c = min(round, r.height / 2), a = r.minX + flare, b = r.maxX - flare
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: a, y: r.minY + flare), control: CGPoint(x: a, y: r.minY))
        p.addLine(to: CGPoint(x: a, y: r.maxY - c))
        p.addQuadCurve(to: CGPoint(x: a + c, y: r.maxY), control: CGPoint(x: a, y: r.maxY))
        p.addLine(to: CGPoint(x: b - c, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: b, y: r.maxY - c), control: CGPoint(x: b, y: r.maxY))
        p.addLine(to: CGPoint(x: b, y: r.minY + flare))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: b, y: r.minY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Pointing at things

/// A ring around a spot on the screen, with a few words. Gone after a while.
@MainActor
final class Pointer {
    static let shared = Pointer()
    private var panel: NSPanel?, going: Task<Void, Never>?

    /// `spot` counts down from the top left of the first screen.
    func show(at spot: CGPoint, _ label: String) {
        going?.cancel()
        panel?.orderOut(nil)
        let size = CGSize(width: 320, height: 130), top = NSScreen.screens.first?.frame.maxY ?? 0
        let panel = NSPanel(contentRect: CGRect(x: spot.x - size.width / 2, y: top - spot.y - size.height + 45, width: size.width, height: size.height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        (panel.backgroundColor, panel.isOpaque, panel.hasShadow, panel.ignoresMouseEvents, panel.isReleasedWhenClosed) = (.clear, false, false, true, false)
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: PointerView(label: label))
        panel.orderFrontRegardless()
        self.panel = panel
        going = Task { try? await Task.sleep(for: .seconds(7)); if !Task.isCancelled { panel.orderOut(nil) } }
    }
}
private struct PointerView: View {
    let label: String
    @State private var isHere = false
    var body: some View {
        VStack(spacing: 6) {
            Circle().stroke(.white, lineWidth: 3).background(Circle().stroke(.black.opacity(0.4), lineWidth: 6)).frame(width: 50, height: 50)
                .scaleEffect(isHere ? 1 : 2.2).opacity(isHere ? 1 : 0).padding(.top, 20)
            Text(label).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).lineLimit(2).padding(.horizontal, 12).padding(.vertical, 6).background(.black.opacity(0.85), in: .rect(cornerRadius: 14))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { isHere = true } }
    }
}
