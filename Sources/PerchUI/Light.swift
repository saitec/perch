// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The light around the whole screen. It runs out of the notch when a job
//  starts, stays as a faint edge while it's worked on, goes warm when it
//  needs you, and flows back into the notch when the job is done.

import SwiftUI

public struct Light: View {
    public enum Mood: Equatable, Sendable { case working, asking, done }
    /// What the light runs around at the top: the notch.
    public struct Dip: Equatable, Sendable {
        let size: CGSize, middle: CGFloat
        public init(size: CGSize, middle: CGFloat = 0) { (self.size, self.middle) = (size, middle) }
    }
    let mood: Mood?, dip: Dip, round: CGFloat
    /// For a picture of one moment: the time, and how far around it has come.
    let at: Double?, far: Double
    @State private var lit: Mood?
    @Environment(\.accessibilityReduceMotion) private var still

    public init(_ mood: Mood?, dip: Dip = Dip(size: .zero), round: CGFloat = 12, at: Double? = nil, far: Double = 1) { (self.mood, self.dip, self.round, self.at, self.far) = (mood, dip, round, at, far) }

    public var body: some View {
        let mood: Mood? = at == nil ? lit : self.mood
        Edge(far: mood == nil ? 0 : far, heat: mood == .asking ? 1 : 0, shine: mood == .done ? 1 : 0, dip: dip, round: round, at: at, still: still && at == nil)
            .animation(still ? .easeInOut(duration: 0.5) : .timingCurve(0.35, 0, 0.2, 1, duration: 1.15), value: mood)
            .onChange(of: self.mood, initial: true) { lit = self.mood }
            .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct Edge: View, Animatable {
    var far: Double, heat: Double, shine: Double
    let dip: Light.Dip, round: CGFloat, at: Double?, still: Bool
    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { .init(far, .init(heat, shine)) }
        set { (far, heat, shine) = (newValue.first, newValue.second.first, newValue.second.second) }
    }
    /// Light this soft needs no detail, so it's drawn small and stretched. That keeps it nearly free.
    private static let small: CGFloat = 5

    var body: some View {
        GeometryReader { space in
            TimelineView(.animation(minimumInterval: 1 / 15, paused: still || at != nil || far == 0)) { now in
                Canvas { canvas, size in draw(&canvas, size, at ?? now.date.timeIntervalSinceReferenceDate) }
                    .frame(width: space.size.width / Self.small, height: space.size.height / Self.small)
                    .scaleEffect(Self.small, anchor: .topLeading)
            }
        }
    }

    private func draw(_ canvas: inout GraphicsContext, _ size: CGSize, _ time: Double) {
        guard far > 0.001 else { return }
        let half = side(size), other = half.applying(CGAffineTransform(translationX: 2 * middle(size), y: 0).scaledBy(x: -1, y: 1))
        let run = still ? 1 : far, breath = still ? 0.5 : 0.5 + 0.5 * sin(time * 0.8)
        let turn = Angle.degrees(still ? 0 : (time * 14).truncatingRemainder(dividingBy: 360))
        let paint = GraphicsContext.Shading.conicGradient(Gradient(colors: colors), center: CGPoint(x: size.width / 2, y: size.height / 2), angle: turn)
        let strength = (still ? far : 1) * (0.6 + 0.1 * breath + 0.05 * heat + 0.3 * shine)
        for (width, blur, share) in [(56.0, 34.0, 0.75), (14.0, 8.0, 1.0)] {
            canvas.drawLayer { layer in
                layer.opacity = strength * share
                layer.addFilter(.blur(radius: blur / Self.small))
                for path in [half, other] { layer.stroke(path.trimmedPath(from: 0, to: run), with: paint, lineWidth: width / Self.small) }
            }
        }
        // While it travels, the front of it is brightest.
        guard run < 0.995 else { return }
        canvas.drawLayer { layer in
            layer.opacity = 0.8 * min(1, (1 - run) * 6)
            layer.addFilter(.blur(radius: 10 / Self.small))
            for path in [half, other] { layer.stroke(path.trimmedPath(from: max(0, run - 0.07), to: run), with: .color(.white), lineWidth: 16 / Self.small) }
        }
    }
    private func middle(_ size: CGSize) -> CGFloat { size.width / 2 + dip.middle / Self.small }
    /// From the notch, along the right side, to the middle of the bottom.
    private func side(_ size: CGSize) -> Path {
        let start = middle(size), wide = dip.size.width / 2 / Self.small, deep = dip.size.height / Self.small, corner = round / Self.small, bend = min(corner, deep / 2)
        var path = Path()
        path.move(to: CGPoint(x: start, y: deep))
        if deep > 0 {
            path.addArc(tangent1End: CGPoint(x: start + wide, y: deep), tangent2End: CGPoint(x: start + wide, y: 0), radius: bend)
            path.addLine(to: CGPoint(x: start + wide, y: 0))
        }
        path.addArc(tangent1End: CGPoint(x: size.width, y: 0), tangent2End: CGPoint(x: size.width, y: size.height), radius: corner)
        path.addArc(tangent1End: CGPoint(x: size.width, y: size.height), tangent2End: CGPoint(x: 0, y: size.height), radius: corner)
        path.addLine(to: CGPoint(x: start, y: size.height))
        return path
    }
    /// The bloom's own colours: cyan, azure and indigo, or a warm evening when it asks.
    private var colors: [Color] {
        let day = [0x6FE1FC, 0x34A9F4, 0x5B6EF5, 0x34A9F4, 0x6FE1FC], evening = [0xFFD27D, 0xFF9A5F, 0xF0649A, 0xFF9A5F, 0xFFD27D]
        return zip(day, evening).map { Color(hex: $0).mix(with: Color(hex: $1), by: heat).mix(with: .white, by: shine * 0.45) }
    }
}

/// The light around the open island, inside its edge and spilling over it. The middle stays black, for the words.
/// It goes around once when the island opens, and keeps turning only while `isBusy`. Otherwise it stands still.
public struct Glow<Outline: Shape>: View {
    let outline: Outline, much: Double, isWarm: Bool, isBusy: Bool, along: Double, hasNotch: Bool, at: Double?
    @State private var turned = 0.0
    @Environment(\.accessibilityReduceMotion) private var still
    /// `along` is how far you are in the ideas, 0 to 1. Pass a moment for a light that stands still.
    public init(_ outline: Outline, much: Double = 1, isWarm: Bool = false, isBusy: Bool = false, along: Double = 0, hasNotch: Bool = true, at: Double? = nil) {
        (self.outline, self.much, self.isWarm, self.isBusy, self.along, self.hasNotch, self.at) = (outline, much, isWarm, isBusy, along, hasNotch, at)
    }
    public var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: !isBusy || still || at != nil)) { now in
            let time = isBusy && !still ? at ?? now.date.timeIntervalSinceReferenceDate : 0
            Ring(turn: turned + along * 140, heat: isWarm ? 1 : 0, much: much, time: time, outline: outline, hasNotch: hasNotch)
        }
        .animation(.easeInOut(duration: 0.5), value: isWarm).animation(.easeInOut(duration: 0.4), value: much).animation(still ? nil : .timingCurve(0.16, 1, 0.3, 1, duration: 0.6), value: along)
        .onAppear { if !still, at == nil { withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 1.4)) { turned = 360 } } }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct Ring<Outline: Shape>: View, Animatable {
    var turn: Double, heat: Double, much: Double
    let time: Double, outline: Outline, hasNotch: Bool
    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { .init(turn, .init(heat, much)) }
        set { (turn, heat, much) = (newValue.first, newValue.second.first, newValue.second.second) }
    }
    /// How far it spills over, and how small it's drawn.
    private static var spill: CGFloat { 44 }
    private static var small: CGFloat { 2 }

    var body: some View {
        GeometryReader { space in
            let whole = CGSize(width: space.size.width + 2 * Self.spill, height: space.size.height + 2 * Self.spill)
            Canvas { canvas, _ in draw(&canvas, space.size, whole) }
                .frame(width: whole.width / Self.small, height: whole.height / Self.small)
                .scaleEffect(Self.small, anchor: .topLeading)
                .offset(x: -Self.spill, y: -Self.spill)
        }
    }
    private func draw(_ canvas: inout GraphicsContext, _ size: CGSize, _ whole: CGSize) {
        canvas.scaleBy(x: 1 / Self.small, y: 1 / Self.small)
        // Nothing along the top of the screen: the light comes up from under the edge.
        if hasNotch { canvas.clip(to: Path(CGRect(x: 0, y: Self.spill + 1, width: whole.width, height: whole.height))) }
        let path = outline.path(in: CGRect(x: Self.spill, y: Self.spill - (hasNotch ? 30 : 0), width: size.width, height: size.height + (hasNotch ? 30 : 0)))
        let angle = Angle.degrees((turn + time * 40).truncatingRemainder(dividingBy: 360) + 200)
        let paint = GraphicsContext.Shading.conicGradient(Gradient(colors: colors), center: CGPoint(x: whole.width / 2, y: whole.height / 2), angle: angle)
        let breath = time == 0 ? 1 : 0.9 + 0.1 * sin(time * 1.6)
        for (width, blur, share) in [(30.0, 18.0, 0.8), (9.0, 6.0, 0.9), (2.5, 0.8, 1.0)] {
            canvas.drawLayer { layer in
                layer.opacity = much * share * breath
                layer.addFilter(.blur(radius: blur / Self.small))
                layer.stroke(path, with: paint, lineWidth: width)
            }
        }
    }
    /// The bloom's colours, and violet between them. Warm is only for a question.
    private var colors: [Color] {
        let day = [0x6FE1FC, 0x34A9F4, 0x5B6EF5, 0x9A6BFF, 0xC98BFF, 0x5B6EF5, 0x34A9F4, 0x6FE1FC], evening = [0xFFD27D, 0xFF9A5F, 0xF0649A, 0xC65AD6, 0xF0649A, 0xFF9A5F, 0xFFB46B, 0xFFD27D]
        return zip(day, evening).map { Color(hex: $0).mix(with: Color(hex: $1), by: heat) }
    }
}

/// What a job has done so far, as symbols. The last one is now.
public struct Trail: View {
    let symbols: [String], size: CGFloat
    public init(_ symbols: [String], size: CGFloat = 13) { (self.symbols, self.size) = (symbols, size) }
    public var body: some View {
        HStack(spacing: size * 0.75) {
            ForEach(Array(symbols.suffix(7).enumerated()), id: \.offset) { index, symbol in
                Image(systemName: symbol).font(.system(size: size, weight: .semibold)).foregroundStyle(index == min(symbols.count, 7) - 1 ? Ink.words : Ink.faint).contentTransition(.symbolEffect(.replace))
            }
        }
        .frame(height: size * 1.4).animation(.smooth(duration: 0.3), value: symbols).accessibilityHidden(true)
    }
}
