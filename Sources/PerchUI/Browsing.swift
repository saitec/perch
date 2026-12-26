// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The ideas, on the Mac and on the phone. Shelves slide across, sentences
//  slide up, and the place you look at never moves. Nothing here moves unless
//  you move it.

import PerchKit
import SwiftUI

/// How the ideas move, timed like the menu of a PlayStation: every step takes ten frames of sixty.
private enum Step {
    static let move = Animation.timingCurve(0.5, 1, 0.89, 1, duration: 0.167), scale = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.167), fade = Animation.timingCurve(0, 0.55, 0.45, 1, duration: 0.18)
}
private struct Drift: ViewModifier {
    let x: CGFloat, dim: Double
    func body(content: Content) -> some View { content.opacity(dim).offset(x: x) }
}

/// The shelves, side by side. The one you're on has its middle at zero, so put zero where people look.
public struct Rail: View {
    let spot: Browse, wide: CGFloat, go: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var still
    public init(_ spot: Browse, wide: CGFloat = 52, go: @escaping (Int) -> Void) { (self.spot, self.wide, self.go) = (spot, wide, go) }
    public var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(spot.shelves.enumerated()), id: \.element.name) { index, shelf in
                let isOn = index == spot.shelf
                Button { go(index - spot.shelf) } label: {
                    Image(systemName: shelf.symbol).font(.system(size: wide * 0.35, weight: .semibold)).scaleEffect(isOn ? 1.2 : 0.86).animation(still ? nil : Step.scale, value: isOn)
                        .opacity(isOn ? 1 : 0.5).shadow(color: .white.opacity(isOn ? 0.8 : 0), radius: 6).frame(width: wide, height: wide * 0.7).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(shelf.name).accessibilityLabel(shelf.name).accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .fixedSize().offset(x: -(CGFloat(spot.shelf) + 0.5) * wide).animation(still ? nil : Step.move, value: spot.shelf).frame(width: 0, alignment: .leading)
    }
}

/// The sentences of one shelf: the one you're on, and the next one under it. With `pick`, a tap on the first says it.
public struct Column: View {
    let spot: Browse, tall: CGFloat, isCentred: Bool, go: (Int) -> Void, pick: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var still
    public init(_ spot: Browse, tall: CGFloat = 36, isCentred: Bool = false, pick: (() -> Void)? = nil, go: @escaping (Int) -> Void) { (self.spot, self.tall, self.isCentred, self.pick, self.go) = (spot, tall, isCentred, pick, go) }
    public var body: some View {
        ZStack(alignment: isCentred ? .center : .leading) {
            ForEach(Array(spot.ideas.enumerated()), id: \.offset) { index, idea in
                // Below: the next ones, a row each. Above: gone, behind the shelves.
                let away = index - spot.idea, row = CGFloat(away) * tall + CGFloat(away.signum() * 6)
                Button { if away == 0 { pick?() } else { go(away) } } label: {
                    HStack(spacing: 0) {
                        Image(systemName: idea.symbol).font(.system(size: tall * 0.42, weight: .semibold)).frame(width: tall * 1.22)
                        Text(idea.words).font(.fig(isCentred ? 22 : 16)).lineLimit(1).minimumScaleFactor(0.7).scaleEffect(away == 0 || isCentred ? 1 : 0.88, anchor: .leading).animation(still ? nil : Step.scale, value: away)
                    }
                    .padding(.trailing, isCentred ? tall * 0.4 : 0).scaleEffect(away != 0 && isCentred ? 0.88 : 1).animation(still ? nil : Step.scale, value: away).frame(maxWidth: isCentred ? .infinity : nil).frame(height: tall).contentShape(Rectangle())
                }
                .buttonStyle(.plain).opacity(away == 0 ? 1 : away == 1 ? 0.7 : 0).allowsHitTesting(away == 1 || away == 0 && pick != nil).accessibilityHidden(away != 0)
                .accessibilityAdjustableAction { if $0 == .increment { go(1) } else if spot.idea > 0 { go(-1) } }
                .offset(y: row)
            }
        }
        .animation(still ? nil : Step.move, value: spot.idea)
        .id(spot.shelf).transition(.asymmetric(insertion: .modifier(active: Drift(x: still ? 0 : spot.way * 20, dim: 0.25), identity: Drift(x: 0, dim: 1)).animation(Step.fade), removal: .identity))
    }
}

/// Liquid glass from light and shadow alone (SwiftUI's own is called Glass). It never blurs what's behind it, so it costs next to nothing.
public struct Lens: View {
    public init() {}
    public var body: some View {
        Capsule().fill(Color.white.opacity(0.12)
            .shadow(.inner(color: .white.opacity(0.5), radius: 1, x: 1, y: -1)).shadow(.inner(color: .white.opacity(0.45), radius: 1, x: -1, y: -1))
            .shadow(.inner(color: Ink.deep.opacity(0.45), radius: 1, x: 1, y: 1)).shadow(.inner(color: Ink.deep.opacity(0.3), radius: 5, x: -6, y: 4)))
    }
}
