// SPDX-License-Identifier: GPL-3.0-or-later
//
//  White on a clear sky, or white on black in the island. Figtree for
//  everything short, the system's font for longer reading. The bloom brings
//  the colour.

import PerchKit
import SwiftUI

public enum Ink {
    /// What stands on a white button.
    public static let deep = Color(hex: 0x04104F)
    public static let words = Color.white
    public static let soft = Color.white.opacity(0.74)
    public static let faint = Color.white.opacity(0.52)
    public static let wash = Color.white.opacity(0.17)
    /// The same on the sky, where white on white wouldn't show.
    public static let shade = Color(hex: 0x04104F).opacity(0.2)
    /// It worked, it wants an answer, it didn't work.
    public static let good = Color(hex: 0x8CF5D2)
    public static let ask = Color(hex: 0xFFC08A)
    public static let bad = Color(hex: 0xFFB3AC)
}

public extension Font {
    static func fig(_ size: CGFloat, bold: Bool = true) -> Font { .custom(bold ? "Figtree-SemiBold" : "Figtree-Medium", size: size) }
}

/// Behind a button that isn't the main one: light in the black island, dark on the bright sky.
public struct Wash: ShapeStyle {
    public func resolve(in environment: EnvironmentValues) -> Color { environment.isOnSky ? Ink.shade : Ink.wash }
}
public extension ShapeStyle where Self == Wash { static var wash: Wash { Wash() } }
public extension EnvironmentValues { @Entry var isOnSky = false }

/// What a job left behind, and one touch to be rid of it.
public struct TidyRow: View {
    let mess: Mess, icons: [Image], tall: CGFloat, act: (Tidy) -> Void
    public init(_ mess: Mess, icons: [Image] = [], tall: CGFloat = 32, act: @escaping (Tidy) -> Void) { (self.mess, self.icons, self.tall, self.act) = (mess, icons, tall, act) }
    public var body: some View {
        HStack(spacing: tall * 0.25) {
            if mess.windows > 0 {
                Button { act(.windows) } label: {
                    HStack(spacing: tall * 0.2) {
                        if icons.isEmpty { Image(systemName: "macwindow") } else {
                            HStack(spacing: -tall * 0.2) { ForEach(icons.indices, id: \.self) { icons[$0].resizable().frame(width: tall * 0.7, height: tall * 0.7) } }
                        }
                        Text("Close")
                    }
                }
                .buttonStyle(Pill(tall: tall)).accessibilityLabel("Close windows")
            }
            if mess.files > 0 { button("Delete", "trash", .files).accessibilityLabel("Delete files") }
            if mess.undo { button("Undo", "arrow.uturn.backward", .undo).accessibilityLabel("Undo delete") }
        }
    }
    private func button(_ name: String, _ symbol: String, _ what: Tidy) -> some View { Button { act(what) } label: { HStack(spacing: tall * 0.2) { Image(systemName: symbol); Text(name) } }.buttonStyle(Pill(tall: tall)) }
}

/// A round button with one symbol.
public struct Dot: ButtonStyle {
    let size: CGFloat, on: Bool
    @Environment(\.isEnabled) private var isEnabled
    public init(_ size: CGFloat = 30, on: Bool = false) { (self.size, self.on) = (size, on) }
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.labelStyle(.iconOnly).font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(on ? Ink.deep : Ink.words).frame(width: size, height: size)
            .background(on ? AnyShapeStyle(.white) : AnyShapeStyle(.wash), in: Circle()).contentShape(Circle())
            .opacity(isEnabled ? 1 : 0.35).scaleEffect(configuration.isPressed ? 0.92 : 1).animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A button with words. The main one is solid, the others are a wash.
public struct Pill: ButtonStyle {
    let main: Bool, tall: CGFloat
    @Environment(\.isEnabled) private var isEnabled
    public init(main: Bool = false, tall: CGFloat = 30) { (self.main, self.tall) = (main, tall) }
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.fig(tall * 0.44)).lineLimit(1).fixedSize()
            .foregroundStyle(main ? Ink.deep : Ink.words).padding(.horizontal, tall * 0.5).frame(height: tall)
            .background(main ? AnyShapeStyle(.white) : AnyShapeStyle(.wash), in: Capsule()).contentShape(Capsule())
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
                ZStack(alignment: .leading) { Color.white; sign(Ink.deep) }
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

public extension String {
    /// Bold, italics, code and links, with the line breaks kept.
    var rich: AttributedString { (try? AttributedString(markdown: self, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(self) }
}

/// Somebody wants a yes. A few words, and all of it one touch away.
public struct CardView: View {
    let card: Card, size: CGFloat, isWhole: Bool, answer: (Reply) -> Void
    @State private var isOpen = false
    public init(_ card: Card, size: CGFloat = 13, isWhole: Bool = false, answer: @escaping (Reply) -> Void) { (self.card, self.size, self.isWhole, self.answer) = (card, size, isWhole, answer) }

    public var body: some View {
        VStack(alignment: .leading, spacing: size) {
            Button { isOpen.toggle() } label: {
                HStack(spacing: size * 0.9) {
                    Bloom(.asking).frame(width: size * 3.2, height: size * 3.2)
                    Text(card.headline).font(.fig(size * 1.45)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    if !card.whole.isEmpty, !isWhole { Image(systemName: "ellipsis").font(.system(size: size * 1.1, weight: .semibold)).foregroundStyle(Ink.soft) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityHint(card.whole)
            HStack(spacing: 8) {
                choice("No", "xmark") { answer(.no) }
                if card.offersAlways { Button("Always") { answer(.always) }.buttonStyle(Pill(tall: size * 3)) }
                choice("Yes", "checkmark", main: true) { answer(.yes) }
            }
            if isOpen || isWhole, !card.whole.isEmpty {
                // Never cut: a long command hiding its end is how people get fooled.
                ScrollView { Text(card.whole).font(.system(size: size * 0.95, weight: .medium, design: .monospaced)).foregroundStyle(Ink.words).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    .scrollBounceBehavior(.basedOnSize).frame(maxHeight: size * 10).fixedSize(horizontal: false, vertical: true).padding(.bottom, size * 0.7).transition(.opacity)
            }
        }
        .foregroundStyle(Ink.words).animation(.spring(response: 0.36, dampingFraction: 1), value: isOpen)
    }
    private func choice(_ name: String, _ symbol: String, main: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: size * 1.2, weight: .bold)).foregroundStyle(main ? Ink.deep : Ink.words).frame(maxWidth: .infinity).frame(height: size * 3).background(main ? AnyShapeStyle(.white) : AnyShapeStyle(.wash), in: Capsule()).contentShape(Capsule()) }
            .buttonStyle(.plain).accessibilityLabel(name)
    }
}

public struct TimerText: View {
    let ends: Date
    public init(ends: Date) { self.ends = ends }
    public var body: some View { Text(timerInterval: min(.now, ends)...ends, countsDown: true).monospacedDigit() }
}
