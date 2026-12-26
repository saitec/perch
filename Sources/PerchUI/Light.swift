// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The light around the whole screen. It runs out of the notch when a job
//  starts, stays as a faint edge while it's worked on, turns orange when it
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
    /// The bird's own blue and orange.
    private var colors: [Color] {
        let orange = Color(red: 1.0, green: 0.52, blue: 0.26), blue = Color(red: 0.36, green: 0.60, blue: 1.0).mix(with: orange, by: heat), pale = Color(red: 0.66, green: 0.80, blue: 1.0).mix(with: orange, by: heat)
        return [blue, pale, orange, pale, blue].map { $0.mix(with: .white, by: shine * 0.45) }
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
