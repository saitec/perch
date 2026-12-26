// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Ink on paper: black on pale grey, or white on black in the island and at
//  night. Pacifico for the name, small spaced capitals for labels, the
//  system's font for everything you read. The bird brings the colour.

import PerchKit
import SwiftUI

public enum Ink {
    public static let paper = either(Color(red: 0.937, green: 0.933, blue: 0.953), .black)
    public static let solid = either(Color(white: 0.04), Color(white: 0.95))
    public static let words = solid
    public static let soft = either(.black.opacity(0.62), .white.opacity(0.6))
    public static let faint = either(.black.opacity(0.42), .white.opacity(0.36))
    public static let wash = either(.black.opacity(0.065), .white.opacity(0.09))
    /// It worked, it wants an answer, it didn't work.
    public static let good = either(Color(red: 0.16, green: 0.53, blue: 0.32), Color(red: 0.45, green: 0.80, blue: 0.56))
    public static let ask = either(Color(red: 0.80, green: 0.34, blue: 0.08), Color(red: 1.0, green: 0.58, blue: 0.30))
    public static let bad = either(Color(red: 0.75, green: 0.16, blue: 0.13), Color(red: 0.95, green: 0.48, blue: 0.44))

    private static func either(_ day: Color, _ night: Color) -> Color {
        #if os(macOS)
            Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(night) : NSColor(day) })
        #else
            Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(night) : UIColor(day) })
        #endif
    }
}

public extension Font {
    /// Only for the name and one big word on a page.
    static func script(_ size: CGFloat) -> Font { .custom("Pacifico-Regular", size: size) }
}

/// A small label in spaced capitals.
public struct Caps: View {
    let words: String, size: CGFloat
    public init(_ words: String, size: CGFloat = 10) { (self.words, self.size) = (words, size) }
    public var body: some View { Text(words).font(.custom("SpaceGrotesk-Bold", size: size)).tracking(size * 0.14).textCase(.uppercase).lineLimit(1) }
}

/// A round button with one symbol.
public struct Dot: ButtonStyle {
    let size: CGFloat, on: Bool
    @Environment(\.isEnabled) private var isEnabled
    public init(_ size: CGFloat = 30, on: Bool = false) { (self.size, self.on) = (size, on) }
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.labelStyle(.iconOnly).font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(on ? Ink.paper : Ink.words).frame(width: size, height: size)
            .background(on ? Ink.solid : Ink.wash, in: Circle()).contentShape(Circle())
            .opacity(isEnabled ? 1 : 0.35).scaleEffect(configuration.isPressed ? 0.92 : 1).animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A button with words. The main one is solid, the others are a wash.
public struct Pill: ButtonStyle {
    let main: Bool, tall: CGFloat
    @Environment(\.isEnabled) private var isEnabled
    public init(main: Bool = false, tall: CGFloat = 30) { (self.main, self.tall) = (main, tall) }
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: tall * 0.42, weight: .semibold)).lineLimit(1).fixedSize()
            .foregroundStyle(main ? Ink.paper : Ink.words).padding(.horizontal, tall * 0.5).frame(height: tall)
            .background(main ? Ink.solid : Ink.wash, in: Capsule()).contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.35).scaleEffect(configuration.isPressed ? 0.95 : 1).animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A thick slider you can grab anywhere, like the ones in Control Center.
public struct Bar: View {
    @Binding var value: Double
    let symbol: String, name: String, tall: CGFloat
    @State private var held: Double?
    public init(_ name: String, symbol: String, value: Binding<Double>, tall: CGFloat = 30) { (self.name, self.symbol, _value, self.tall) = (name, symbol, value, tall) }

    private func sign(_ ink: Color) -> some View { Text(Image(systemName: symbol)).font(.system(size: tall * 0.42, weight: .semibold)).foregroundStyle(ink).frame(width: tall).padding(.leading, tall * 0.18) }

    public var body: some View {
        let shown = held ?? value
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(Ink.wash)
                sign(Ink.soft)
                // The solid part carries its own symbol, so the edge can pass right through it.
                ZStack(alignment: .leading) { Ink.solid; sign(Ink.paper) }
                    .mask(alignment: .leading) { Rectangle().frame(width: space.size.width * shown) }
            }
            .clipShape(Capsule()).contentShape(Capsule())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                held = min(max(drag.location.x / space.size.width, 0), 1)
                value = held!
            }.onEnded { _ in held = nil })
        }
        .frame(height: tall).animation(held == nil ? .smooth(duration: 0.2) : nil, value: shown)
        .accessibilityElement().accessibilityLabel(name).accessibilityValue("\(Int(value * 100)) percent")
        .accessibilityAdjustableAction { value = min(max(value + ($0 == .increment ? 0.1 : -0.1), 0), 1) }
    }
}

/// What you asked, what it's doing, what came of it.
public struct TurnView: View {
    let turn: Turn, size: CGFloat, mood: Orb.Mood?, at: Double?
    /// `mood` puts the orb beside it; nil for turns that are over.
    public init(_ turn: Turn, size: CGFloat = 14, mood: Orb.Mood? = nil, at: Double? = nil) { (self.turn, self.size, self.mood, self.at) = (turn, size, mood, at) }

    public var body: some View {
        VStack(alignment: .leading, spacing: size * 0.6) {
            HStack(alignment: .top, spacing: size * 0.7) {
                if let mood { Orb(mood, at: at).frame(width: size * 2.2, height: size * 2.2) }
                Spacer(minLength: 0)
                Text(turn.ask).font(.system(size: size)).foregroundStyle(Ink.words).padding(.horizontal, size * 0.85).padding(.vertical, size * 0.5)
                    .background(Ink.wash, in: .rect(cornerRadius: size * 1.05, style: .continuous))
            }
            if let step = turn.step, turn.state == .working {
                HStack(spacing: 7) {
                    Circle().fill(Ink.good).frame(width: 6, height: 6)
                    Text(step).font(.system(size: size * 0.86)).foregroundStyle(Ink.soft).lineLimit(1).contentTransition(.opacity)
                }
                .transition(.opacity)
            }
            if !turn.answer.isEmpty {
                Text(Self.rich(turn.answer)).font(.system(size: size)).lineSpacing(size * 0.18).foregroundStyle(turn.state == .failed ? Ink.bad : Ink.words)
                    .textSelection(.enabled).tint(Ink.words).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            } else if turn.state == .stopped { Text("Stopped").font(.system(size: size)).foregroundStyle(Ink.soft) }
        }
        .animation(.smooth(duration: 0.25), value: turn)
    }

    /// Bold, italics, code and links, with the line breaks kept.
    public static func rich(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }
}

/// Somebody wants a yes. The exact command is always in sight.
public struct CardView: View {
    let card: Card, size: CGFloat, answer: (Reply) -> Void
    public init(_ card: Card, size: CGFloat = 13, answer: @escaping (Reply) -> Void) { (self.card, self.size, self.answer) = (card, size, answer) }

    public var body: some View {
        VStack(alignment: .leading, spacing: size * 0.75) {
            HStack(spacing: size * 0.7) {
                Orb(.asking, at: 1).frame(width: size * 1.9, height: size * 1.9)
                VStack(alignment: .leading, spacing: 1) {
                    Text(card.title).font(.system(size: size * 1.1, weight: .semibold)).foregroundStyle(Ink.words).lineLimit(2)
                    Caps(card.from, size: size * 0.68).foregroundStyle(Ink.soft)
                }
            }
            if !card.detail.isEmpty {
                // Never cut: a long command hiding its end is how people get fooled.
                ScrollView { Text(card.detail).font(.system(size: size * 0.9, design: .monospaced)).foregroundStyle(Ink.words).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(size * 0.75) }
                    .scrollBounceBehavior(.basedOnSize).frame(maxHeight: size * 8).fixedSize(horizontal: false, vertical: true)
                    .background(Ink.wash, in: .rect(cornerRadius: size * 0.8, style: .continuous))
            }
            HStack(spacing: 8) {
                Button("No") { answer(.no) }.buttonStyle(Pill(tall: size * 2.4))
                Spacer(minLength: 0)
                if card.offersAlways { Button("Always") { answer(.always) }.buttonStyle(Pill(tall: size * 2.4)) }
                Button("Yes") { answer(.yes) }.buttonStyle(Pill(main: true, tall: size * 2.4))
            }
        }
    }
}

public struct SessionRow: View {
    let session: Session, size: CGFloat
    public init(_ session: Session, size: CGFloat = 13) { (self.session, self.size) = (session, size) }
    public var body: some View {
        HStack(spacing: size * 0.75) {
            Group {
                switch session.state {
                case .working: Orb(.thinking)
                case .waiting: Orb(.asking)
                case .done: Image(systemName: "checkmark.circle.fill").resizable().foregroundStyle(Ink.good).padding(3)
                case .idle: Orb(.resting)
                }
            }
            .frame(width: size * 1.7, height: size * 1.7)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.folder).font(.system(size: size, weight: .semibold)).foregroundStyle(Ink.words).lineLimit(1)
                if !session.last.isEmpty { Text(session.last).font(.system(size: size * 0.88)).foregroundStyle(Ink.soft).lineLimit(1) }
            }
            Spacer(minLength: 0)
            Caps(word, size: size * 0.68).foregroundStyle(session.state == .waiting ? Ink.ask : Ink.soft)
        }
        .accessibilityElement(children: .combine)
    }
    private var word: String {
        switch session.state {
        case .working: "Working"
        case .waiting: "Needs you"
        case .done: "Done"
        case .idle: "Ready"
        }
    }
}

public struct TimerText: View {
    let ends: Date
    public init(ends: Date) { self.ends = ends }
    public var body: some View { Text(timerInterval: min(.now, ends)...ends, countsDown: true).monospacedDigit() }
}
