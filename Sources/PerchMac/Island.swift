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
    public private(set) var isNear = false
    public var draft = ""
    /// The words are on their way from your mouth, not from your fingers.
    public private(set) var isHearing = false
    /// Goes up when the text field should take the keyboard.
    private(set) var focus = 0
    @ObservationIgnored var shape = CGRect.zero
    @ObservationIgnored private var panel: Panel?
    @ObservationIgnored private var cooling: Task<Void, Never>?
    @ObservationIgnored private var leaving: Task<Void, Never>?
    @ObservationIgnored private var pressed: Date?
    @ObservationIgnored private var watch: [Any] = []

    public init(brain: Brain, ear: Ear? = nil) { (self.brain, self.ear) = (brain, ear ?? Ear()); isHearing = ear?.isOn == true }

    public var isOpen: Bool { isHeld || isNear || isHearing || !brain.cards.isEmpty || Clock.shared.isRinging }

    // MARK: Coming and going

    func start() {
        place(NSScreen.screens.first)
        let changed: @Sendable (Notification) -> Void = { _ in MainActor.assumeIsolated { Island.shared.place(NSScreen.screens.first) } }
        watch.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main, using: changed))
        watch.append(NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 53, event.window is Panel else { return event }
            MainActor.assumeIsolated { Island.shared.escape() }
            return nil
        } as Any)
        panel?.orderFrontRegardless()
        brain.watch { [weak self] in self?.isOpen == true || Phones.shared.isWatched }
        follow()
    }
    private func place(_ screen: NSScreen?) {
        guard let screen else { return }
        let panel = panel ?? make()
        crown = Crown.on(screen)
        panel.setFrame(CGRect(x: (crown.middle - Self.room.width / 2).rounded(), y: screen.frame.maxY - Self.room.height, width: Self.room.width, height: Self.room.height), display: true)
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
            if inside { brain.refresh() } else { settle() }
        }
    }
    /// After an answer it stays long enough to read, then goes back up.
    private func settle() {
        leaving?.cancel()
        guard isHeld, !isNear, draft.isEmpty, let turn = brain.current, turn.state != .working else { return }
        leaving = Task {
            try? await Task.sleep(for: .seconds(min(4 + Double(turn.answer.count) / 18, 25)))
            if !Task.isCancelled, !isNear, !isHearing, draft.isEmpty { close() }
        }
    }
    /// A job goes on without you: the island shows that it heard, then goes back up and glows.
    private func tuck() {
        settle()
        guard let id = brain.current?.id, brain.isJob(id) else { return }
        leaving?.cancel()
        leaving = Task {
            try? await Task.sleep(for: .seconds(1.4))
            if !Task.isCancelled, !isNear, !isHearing, draft.isEmpty, brain.current?.state == .working { close() }
        }
    }
    /// A finished job opens the island with its result, unless you're in the middle of something here.
    private func follow() {
        let before = brain.landed
        withObservationTracking { _ = brain.isWorking; _ = brain.landed } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if self.brain.landed != before {
                    self.bloom()
                    if !self.isHearing, self.draft.isEmpty, let turn = self.brain.turns.last(where: { $0.state != .working && self.brain.unseen.contains($0.id) }) { self.brain.show(turn.id); self.isHeld = true }
                }
                self.settle()
                self.follow()
            }
        }
    }
    /// The glow brightens once when a job is done.
    private(set) var isBlooming = false
    private func bloom() { isBlooming = true; Task { try? await Task.sleep(for: .seconds(2.2)); isBlooming = false } }
    public func close() {
        leaving?.cancel()
        if isHearing { ear.cancel() }
        (isHeld, isNear, isHearing, draft) = (false, false, false, "")
        panel?.resignKey()
        panel?.orderFrontRegardless()
    }
    func escape() { if isHearing { ear.cancel(); isHearing = false } else { close() } }

    /// Opens with the cursor in the field.
    public func write() {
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
                if isHeld, draft.isEmpty { close() } else { brain.show(nil); write() }
            } else { heard() }
        }
    }
    public func listen() {
        leaving?.cancel()
        (isHearing, isHeld) = (true, true)
        Task { await ear.start() }
    }
    public func heard() {
        guard isHearing else { return }
        Task {
            let words = await ear.finish()
            isHearing = false
            if !words.isEmpty { brain.ask(words); tuck() } else if ear.trouble == nil { close() }
        }
    }
    func send() {
        let words = draft
        draft = ""
        // Typed under an answer, it goes on with that one.
        brain.ask(words, following: brain.current?.id)
        tuck()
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
