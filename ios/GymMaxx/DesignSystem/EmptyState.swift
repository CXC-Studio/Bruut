import SwiftUI
import UIKit

// MARK: - Empty-state art
//
// "Nothing here yet" shows one real object from the app's own art, quiet
// and still, over one honest line and one action (`EmptyState(art:...)`).
// At most a handful of screens get one; the rest keep the SF Symbol form.
// Every piece is decorative (hidden from VoiceOver: the title says it) and
// static: nothing animates, so Reduce Motion needs nothing extra.

/// The object an empty state shows.
nonisolated enum EmptyArt: Hashable, Sendable {
    /// A bare Olympic bar end, no plates: nothing loaded, no lifts yet.
    case bar
    /// One rendered hex dumbbell, no number on it: no history, no sets.
    case dumbbell
    /// The water bottle, empty: nothing drunk today.
    case bottle
    /// The gold record plate, dimmed: no records yet.
    case goldPlate
    /// The muscle figure, every muscle neutral: nothing worked yet.
    case muscles

    /// The SF Symbol for places that can't draw the art.
    var symbol: String {
        switch self {
        case .bar: "figure.strengthtraining.traditional"
        case .dumbbell: "dumbbell"
        case .bottle: "drop"
        case .goldPlate: "trophy"
        case .muscles: "figure.stand"
        }
    }
}

/// Draws one `EmptyArt` at its empty-state size (about 100 to 150 pt).
struct EmptyArtView: View {
    let art: EmptyArt

    var body: some View {
        content
            .accessibilityHidden(true)
    }

    @ViewBuilder private var content: some View {
        switch art {
        case .bar:
            BareBar()
        case .dumbbell:
            LoneDumbbell()
        case .bottle:
            WaterBottleView(fill: 0, style: .compact, tiltEnabled: false)
                .frame(height: 120)
        case .goldPlate:
            // Gold is for records: dimmed, it reads as one not yet earned.
            GoldPlateView()
                .frame(width: 104, height: 104)
                .saturation(0.5)
                .opacity(0.45)
        case .muscles:
            NeutralMuscleFigure()
                .frame(height: 150)
        }
    }
}

/// The bar end with no plates, cropped to the bar's band of the render.
private struct BareBar: View {
    private let width: CGFloat = 170

    var body: some View {
        let full: CGFloat = width / EquipmentGeometry.Bar.aspect
        BarbellLoadView(perSide: [Double](), animated: false)
            .frame(width: width, height: full)
            .frame(width: width, height: full * 0.36)
            .clipped()
    }
}

/// The hero dumbbell render on its own, without the engraved number.
private struct LoneDumbbell: View {
    var body: some View {
        let art: EquipmentGeometry.DumbbellArt = EquipmentGeometry.dumbbell(.hero, .medium)
        if let image = UIImage(named: art.asset) {
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(art.aspect, contentMode: .fit)
                .frame(width: 160)
        } else {
            Image(systemName: EmptyArt.dumbbell.symbol)
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(Sprint.dim)
        }
    }
}

// MARK: - Neutral muscle figure

/// The muscle map's front figure with every muscle at its neutral slate:
/// the same drawing as the map, no colours, no taps.
struct NeutralMuscleFigure: View {
    /// The figure and the gaps between plates (the map's body slate, #32353E).
    static let bodyColour = Color(red: 0.196, green: 0.208, blue: 0.243)
    /// A plate with nothing on it (the map's neutral slate, #525662).
    static let plateColour = Color(red: 0.322, green: 0.337, blue: 0.384)

    var body: some View {
        // Canvas closures are nonisolated: read everything they need here.
        let bodyFill: Color = Self.bodyColour
        let plateFill: Color = Self.plateColour
        let outline: [Path] = NeutralFigurePaths.body
        let plates: [Path] = NeutralFigurePaths.plates
        let aspect: CGFloat = CGFloat(MuscleArt.aspect)
        Canvas { ctx, size in
            let scale: CGFloat = max(1, min(size.height, size.width / aspect))
            let dx: CGFloat = (size.width - aspect * scale) / 2
            let dy: CGFloat = (size.height - scale) / 2
            ctx.translateBy(x: dx, y: dy)
            ctx.scaleBy(x: scale, y: scale)
            for p in outline {
                ctx.fill(p, with: .color(bodyFill))
            }
            let gap = StrokeStyle(lineWidth: max(0.0051, 0.6 / scale), lineJoin: .round)
            let silhouette: Path = outline.first ?? Path()
            ctx.drawLayer { layer in
                layer.clip(to: silhouette)
                for p in plates {
                    layer.fill(p, with: .color(plateFill))
                    layer.stroke(p, with: .color(bodyFill), style: gap)
                }
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
    }
}

/// MuscleArt's front side decoded once into paths in the unit box.
nonisolated enum NeutralFigurePaths {
    /// The silhouette first, then the head.
    static let body: [Path] = MuscleArt.frontBody.map { decode($0) }
    static let plates: [Path] = MuscleArt.front.map { decode($0.path) }

    /// 0 move x y, 1 line x y, 2 curve c1x c1y c2x c2y x y, 3 close.
    static func decode(_ d: [Double]) -> Path {
        var p = Path()
        var i = 0
        while i < d.count {
            let op = Int(d[i])
            if (op == 0) && (i + 2 < d.count) {
                p.move(to: CGPoint(x: d[i + 1], y: d[i + 2]))
                i += 3
            } else if (op == 1) && (i + 2 < d.count) {
                p.addLine(to: CGPoint(x: d[i + 1], y: d[i + 2]))
                i += 3
            } else if (op == 2) && (i + 6 < d.count) {
                p.addCurve(to: CGPoint(x: d[i + 5], y: d[i + 6]),
                           control1: CGPoint(x: d[i + 1], y: d[i + 2]),
                           control2: CGPoint(x: d[i + 3], y: d[i + 4]))
                i += 7
            } else {
                p.closeSubpath()
                i += 1
            }
        }
        return p
    }
}

/// "Nothing here yet": an icon, a title, one line and an optional action in
/// the secondary button style. Replaces the ad hoc empty states in the
/// exercise library, monthly recap, profile, Eat and Train Together.
///
/// `EmptyState(art:title:...)` shows one real object from the app's art in
/// place of the icon (below): the bare bar, a dumbbell, the
/// empty bottle, the dimmed gold plate or the neutral muscle figure. Keep it
/// to the few first-run screens a new lifter sees; the rest use a symbol.
struct EmptyState: View {
    /// An SF Symbol name. With `art`, the art's stand-in symbol.
    let systemImage: String
    let title: String
    /// The one line under the title; empty for none.
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    /// A rendered object drawn in place of the symbol.
    var art: EmptyArt? = nil

    /// An SF Symbol, a title, a line and an optional action.
    init(systemImage: String, title: String, message: String,
         actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
        self.art = nil
    }

    /// One real object, a short title, an optional line and one action:
    /// `EmptyState(art: .dumbbell, title: "Your first set lands here")`.
    init(art: EmptyArt, title: String, message: String? = nil,
         actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.systemImage = art.symbol
        self.title = title
        self.message = message ?? ""
        self.actionTitle = actionTitle
        self.action = action
        self.art = art
    }

    var body: some View {
        VStack(spacing: Space.g3) {
            if let art {
                EmptyArtView(art: art)
                    .padding(.bottom, Space.g1)
            } else {
                Image(systemName: systemImage)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .accessibilityHidden(true)
            }
            VStack(spacing: Space.g1) {
                Text(title).tTitle()
                if !message.isEmpty {
                    Text(message).tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.sprint(.secondary, .medium))
                    .padding(.top, Space.g1)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.g6)
        .accessibilityElement(children: .contain)
    }
}

#Preview("Empty states") {
    ScrollView {
        VStack(spacing: Space.g4) {
            EmptyState(art: .dumbbell, title: "Your first set lands here", actionTitle: "Start a workout") {}
                .padding(Space.g4).boardCard()
            EmptyState(art: .bar, title: "Your first gold plate is one set away")
                .padding(Space.g4).boardCard()
            EmptyState(art: .goldPlate, title: "No records yet", message: "Beat a set you've done before.")
                .padding(Space.g4).boardCard()
            EmptyState(art: .bottle, title: "Nothing logged today", message: "Tap an amount above.")
                .padding(Space.g4).boardCard()
            EmptyState(art: .muscles, title: "No sets logged yet", message: "Finish a workout and the muscles it worked fill in here.")
                .padding(Space.g4).boardCard()
            EmptyState(systemImage: "calendar", title: "No workouts this month", message: "Swipe to see another month.")
                .padding(Space.g4).boardCard()
        }
        .padding(Space.gutter)
    }
    .bruutBackground()
}
