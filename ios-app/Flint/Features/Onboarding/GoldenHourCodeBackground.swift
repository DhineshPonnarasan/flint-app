import SwiftUI

/// Golden Hour welcome background: a still photographic plate (the approved
/// landscape frame) with every motion drawn in code on one 12-second periodic
/// clock - a rippling downstream river with glints, flying bird flocks in
/// the upper sky and tagline-sun corridor, and wind-bent foreground grass.
/// The tree is deliberately static (leaves cannot be separated from branches
/// on a photographic plate). No video file. Under Reduce Motion the clock
/// holds a still frame with no birds.
///
/// Decorative only; the caller hides it from accessibility.
struct WelcomeCodeBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            ZStack {
                plate()
                Canvas { context, size in
                    GoldenHourMotion.draw(in: context, size: size, t: 3.25, plate: GoldenHourMotion.patchedPlate, showBirds: false)
                }
            }
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 12)
                ZStack {
                    plate()
                    Canvas { context, size in
                        GoldenHourMotion.draw(in: context, size: size, t: t, plate: GoldenHourMotion.patchedPlate)
                    }
                }
            }
        }
    }

    private func plate() -> some View {
        GoldenHourMotion.patchedPlate
            .resizable()
            .scaledToFill()
            .scaleEffect(1.035)
            .accessibilityHidden(true)
    }
}

private struct FlyBird {
    var yFrac: CGFloat
    var sizeRef: CGFloat
    var period: CGFloat
    var phase: CGFloat
    var bob: CGFloat
    var start: CGFloat
    var drift: CGFloat
    var flapHz: CGFloat
    var boutSec: CGFloat
    var wobbleRef: CGFloat
    var leftToRight: Bool
}

private struct Sparkle {
    var row: CGFloat
    var offset: CGFloat
    var length: CGFloat
    var shade: Int
    var phase: CGFloat
    var twinklePeriod: CGFloat
    var flowCycles: Int
    var lateralPeriod: CGFloat
}

/// Deterministic generator so the scene is identical on every frame and launch.
private struct Seeded {
    var state: UInt64
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double((state >> 33) & 0xFF_FFFF) / Double(0x100_0000)
    }
}

/// Maps plate pixels (720x1280) to canvas points exactly like the cropped,
/// slightly over-scaled plate image, so overlays and warped tiles share one
/// coordinate system at any screen size.
private struct PlateMapping {
    static let scale: CGFloat = 1.035

    let cover: CGFloat
    private let cropX: CGFloat
    private let cropY: CGFloat
    private let centre: CGPoint

    init(size: CGSize) {
        cover = max(size.width / 720, size.height / 1280)
        cropX = (720 * cover - size.width) / 2
        cropY = (1280 * cover - size.height) / 2
        centre = CGPoint(x: size.width / 2, y: size.height / 2)
    }

    func x(_ px: CGFloat) -> CGFloat { centre.x + (px * cover - cropX - centre.x) * Self.scale }
    func y(_ py: CGFloat) -> CGFloat { centre.y + (py * cover - cropY - centre.y) * Self.scale }
}

private enum GoldenHourMotion {
    private static let refW: CGFloat = 390

    /// Birds cross the full sky in both directions; periods and flap rates are
    /// multiples of the 12 s loop so the motion wraps without a jump.
    private static let birds: [FlyBird] = [
        // 13 birds: 10 upper (solo, pair, trio, flock of 4) / 3 lower (trio).
        // Flock periods divide the 12s loop: 12s slow, 6s moderate, 4s fast.
        FlyBird(yFrac: 0.075, sizeRef: 8, period: 12, phase: 0.0, bob: 1.6, start: 0.555, drift: 5, flapHz: 9.0 / 12, boutSec: 6, wobbleRef: 6, leftToRight: true),
        FlyBird(yFrac: 0.098, sizeRef: 11.5, period: 6, phase: 1.4, bob: 1.7, start: 0.295, drift: 6, flapHz: 11.0 / 12, boutSec: 4, wobbleRef: 5, leftToRight: true),
        FlyBird(yFrac: 0.112, sizeRef: 10.5, period: 6, phase: 3.2, bob: 1.4, start: 0.257, drift: 4, flapHz: 13.0 / 12, boutSec: 3, wobbleRef: 8, leftToRight: true),
        FlyBird(yFrac: 0.147, sizeRef: 10, period: 4, phase: 4.1, bob: 1.5, start: 0.536, drift: 4, flapHz: 14.0 / 12, boutSec: 4, wobbleRef: 5, leftToRight: false),
        FlyBird(yFrac: 0.135, sizeRef: 9, period: 4, phase: 5.6, bob: 1.2, start: 0.496, drift: 3, flapHz: 12.0 / 12, boutSec: 6, wobbleRef: 7, leftToRight: false),
        FlyBird(yFrac: 0.160, sizeRef: 8.5, period: 4, phase: 0.8, bob: 1.8, start: 0.461, drift: 5, flapHz: 15.0 / 12, boutSec: 3, wobbleRef: 9, leftToRight: false),
        FlyBird(yFrac: 0.110, sizeRef: 13, period: 12, phase: 2.5, bob: 2.0, start: 0.007, drift: 7, flapHz: 10.0 / 12, boutSec: 4, wobbleRef: 5, leftToRight: true),
        FlyBird(yFrac: 0.098, sizeRef: 12, period: 12, phase: 4.3, bob: 1.6, start: 0.972, drift: 5, flapHz: 12.0 / 12, boutSec: 6, wobbleRef: 7, leftToRight: true),
        FlyBird(yFrac: 0.122, sizeRef: 12.5, period: 12, phase: 5.9, bob: 1.9, start: 0.967, drift: 6, flapHz: 9.0 / 12, boutSec: 3, wobbleRef: 6, leftToRight: true),
        FlyBird(yFrac: 0.112, sizeRef: 11, period: 12, phase: 1.9, bob: 1.4, start: 0.922, drift: 4, flapHz: 13.0 / 12, boutSec: 6, wobbleRef: 9, leftToRight: true),
        FlyBird(yFrac: 0.385, sizeRef: 7.5, period: 12, phase: 3.3, bob: 1.2, start: 0.783, drift: 4, flapHz: 11.0 / 12, boutSec: 4, wobbleRef: 5, leftToRight: true),
        FlyBird(yFrac: 0.372, sizeRef: 7, period: 12, phase: 5.1, bob: 1.0, start: 0.743, drift: 3, flapHz: 13.0 / 12, boutSec: 6, wobbleRef: 7.5, leftToRight: true),
        FlyBird(yFrac: 0.397, sizeRef: 6.5, period: 12, phase: 0.7, bob: 1.3, start: 0.713, drift: 5, flapHz: 10.0 / 12, boutSec: 3, wobbleRef: 8.5, leftToRight: true),
    ]

    /// The welcome plate asset, pre-patched to remove the three baked-in bird
    /// silhouettes (upper-center core x330-338 y341-349, lower-center core
    /// x309-319 y394-400, right-edge core x693-710 y375-390 in plate pixels).
    /// Each tight rectangle was filled by row-wise interpolation between the
    /// untouched sky pixels just outside it, verified against the original at
    /// full resolution. The asset must stay exactly plate size 720x1280.
    static let patchedPlate: Image = Image("WelcomePlate")

    private static let sparkles: [Sparkle] = {
        var rng = Seeded(state: 123)
        let twinkles: [CGFloat] = [2, 3, 4]
        let laterals: [CGFloat] = [3, 4, 6]
        return (0..<32).map { _ in
            Sparkle(
                row: CGFloat(rng.next()),
                offset: (CGFloat(rng.next()) - 0.5) * 2,
                length: 5 + CGFloat(rng.next()) * 22,
                shade: Int(rng.next() * 4),
                phase: CGFloat(rng.next()) * 2 * .pi,
                twinklePeriod: twinkles[Int(rng.next() * Double(twinkles.count)) % twinkles.count],
                flowCycles: rng.next() < 0.5 ? 1 : 2,
                lateralPeriod: laterals[Int(rng.next() * Double(laterals.count)) % laterals.count],
            )
        }
    }()

    private static func c(_ hex: UInt32, _ opacity: Double = 1) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity,
        )
    }

    static func draw(in context: GraphicsContext, size: CGSize, t: Double, plate: Image, showBirds: Bool = true) {
        guard size.width > 0, size.height > 0 else { return }
        let s = size.width / refW
        let map = PlateMapping(size: size)

        // River: perspective ripple over the water band (plate y845-965).
        // Overlapping slices whose displacement is one smooth field across
        // the whole width (no independent rectangular sections), fading
        // toward zero at the band edges (sampled at tile centres, so the
        // outermost tiles retain a subpixel offset against the static plate).
        warpRegion(in: context, plate: plate, size: size,
                   srcX: 0, srcY: 845, srcW: 720, srcH: 120,
                   rows: 7, cols: 2, overlap: 12) { band, col in
            let bump = pow(sin(Double(band) * .pi), 0.8)
            let persp = 0.35 + 0.65 * Double(band)
            return CGPoint(
                x: CGFloat(sin(t * 2 * .pi / 6 - Double(band) * 4.6 + Double(col) * 1.4) * bump * persp * 2.4 * Double(s)),
                y: CGFloat(sin(t * 2 * .pi / 4 - Double(band) * 6.2 + Double(col) * 0.9) * bump * 1.1 * Double(s)),
            )
        }

        // The tree is deliberately static: no canopy warp is applied, so
        // trunks and branches can never shrink, stretch or deform.

        // Foreground grass: travelling gusts, anchored at the ground.
        warpRegion(in: context, plate: plate, size: size,
                   srcX: 0, srcY: 870, srcW: 720, srcH: 410,
                   rows: 6, cols: 4, overlap: 18) { band, col in
            let topRaw = min(max(Double(band) / 0.35, 0), 1)
            let topFade = topRaw * topRaw * (3 - 2 * topRaw)
            let rootRaw = min(max((Double(band) - 0.62) / 0.38, 0), 1)
            let rootFade = 1 - rootRaw * rootRaw * (3 - 2 * rootRaw)
            let weight = topFade * rootFade
            let gust = sin(t * 2 * .pi / 3 - Double(col) * 2.8 + Double(band) * 1.6) * 0.6
                + sin(t * 2 * .pi / 6 - Double(col) * 1.3 + Double(band) * 2.7) * 0.4
            return CGPoint(
                x: CGFloat(gust * weight * 2.4 * Double(s)),
                y: CGFloat(sin(t * 2 * .pi / 4 - Double(col) * 3.4 + Double(band) * 2.2) * weight * 0.7 * Double(s)),
            )
        }

        // River glints: downstream flow along the sun's reflection, mapped
        // through the same plate coordinates as the water band, so they stay
        // inside the river at any screen size. Each glint has its own speed,
        // twinkle and lateral sway; spread, length and alpha grow toward the
        // viewer, and the bank fade keeps them off the shoreline.
        let sparkleColors: [UInt32] = [0xFFC36B, 0xFFE3A3, 0xD98A4C, 0x8A5A34]
        let sunX = size.width * 0.5
        for spark in sparkles {
            let flow = (Double(spark.row) + t * Double(spark.flowCycles) / 12).truncatingRemainder(dividingBy: 1)
            let y = map.y(862 + CGFloat(pow(flow, 1.35)) * 98)
            let spread = (22 + CGFloat(flow) * 250) * s
            let lateral = CGFloat(sin(t * 2 * .pi / Double(spark.lateralPeriod) + Double(spark.phase))) * 2.2 * s
            let cx = sunX + spark.offset * spread + lateral
            let len = (spark.length * 0.5 + CGFloat(flow) * 12) * s
            let tilt = CGFloat(sin(Double(spark.phase) + flow * 2)) * s
            let twinkle = 0.6 + 0.4 * sin(t * 2 * .pi / Double(spark.twinklePeriod) + Double(spark.phase) * 1.7)
            let edge = sin(flow * .pi)
            let bank = 1 - min(max(Double(spark.offset * spark.offset), 0), 1) * 0.7
            let alpha = (0.05 + flow * 0.22) * twinkle * edge * bank
            var line = Path()
            line.move(to: CGPoint(x: cx - len / 2, y: y - tilt))
            line.addLine(to: CGPoint(x: cx + len / 2, y: y + tilt))
            context.stroke(
                line,
                with: .color(c(sparkleColors[spark.shade % sparkleColors.count], alpha)),
                lineWidth: (0.7 + CGFloat(flow) * 1.1) * s,
            )
        }

        // Birds in the upper sky and the tagline-sun corridor.
        if showBirds { flyingBirds(in: context, t: t, s: s, size: size) }
    }

    private static func warpRegion(
        in context: GraphicsContext,
        plate: Image,
        size: CGSize,
        srcX: CGFloat,
        srcY: CGFloat,
        srcW: CGFloat,
        srcH: CGFloat,
        rows: Int,
        cols: Int,
        overlap: CGFloat,
        offset: (CGFloat, CGFloat) -> CGPoint,
    ) {
        let plateW: CGFloat = 720
        let plateH: CGFloat = 1280
        let map = PlateMapping(size: size)
        let tileH = srcH / CGFloat(rows)
        let tileW = srcW / CGFloat(cols)
        for row in 0..<rows {
            let bandFrac = rows == 1 ? 0 : (CGFloat(row) + 0.5) / CGFloat(rows)
            let sy = srcY + CGFloat(row) * tileH
            let sh = min(tileH + overlap, plateH - sy)
            for col in 0..<cols {
                let colFrac = cols == 1 ? 0 : (CGFloat(col) + 0.5) / CGFloat(cols)
                let sx = srcX + CGFloat(col) * tileW
                let sw = min(tileW + overlap, plateW - sx)
                if sw <= 0 || sh <= 0 { continue }
                let d = offset(bandFrac, colFrac)
                // GraphicsContext has no drawImage(from:to:): clip to the tile,
                // then draw the whole plate at its mapped position.
                let dest = CGRect(
                    x: map.x(sx) + d.x,
                    y: map.y(sy) + d.y,
                    width: sw * map.cover * PlateMapping.scale,
                    height: sh * map.cover * PlateMapping.scale,
                )
                var tile = context
                tile.clip(to: Path(dest))
                tile.draw(
                    plate,
                    in: CGRect(
                        x: map.x(0) + d.x,
                        y: map.y(0) + d.y,
                        width: plateW * map.cover * PlateMapping.scale,
                        height: plateH * map.cover * PlateMapping.scale,
                    ),
                )
            }
        }
    }

    private static func flyingBirds(in context: GraphicsContext, t: Double, s: CGFloat, size: CGSize) {
        let margin: CGFloat = 90 * s
        let travel = size.width + margin * 2
        for (index, bird) in birds.enumerated() {
            let p = (t / Double(bird.period) + Double(bird.start)).truncatingRemainder(dividingBy: 1)
            // Along-track wobble: spacing breathes and speed surges gently.
            let wobble = CGFloat(sin(t * 2 * .pi / Double(bird.boutSec) + Double(bird.phase))) * bird.wobbleRef * s
            let xBase = bird.leftToRight
                ? -margin + CGFloat(p) * travel
                : size.width + margin - CGFloat(p) * travel
            let x = xBase + wobble
            let arc = CGFloat(sin(p * .pi)) * bird.drift * s
            let y = bird.yFrac * size.height + arc
                + CGFloat(sin(t * (2 * .pi / 6) + Double(bird.phase))) * bird.bob * s
            if x < -margin || x > size.width + margin { continue }
            let fx = x / size.width
            let fy = y / size.height
            // Upper birds keep out of the mark/Flint glyph boxes; lower birds
            // keep out of the tagline band and sun disc. Lanes are designed
            // clear of both, so these only fire on unusual aspect ratios.
            if bird.yFrac < 0.30 {
                let inMark = fx >= 0.42 && fx <= 0.58 && fy >= 0.185 && fy <= 0.235
                let inFlint = fx >= 0.34 && fx <= 0.68 && fy >= 0.230 && fy <= 0.295
                if inMark || inFlint { continue }
            } else {
                let inTagline = fx >= 0.14 && fx <= 0.86 && fy < 0.345
                let inSun = fx >= 0.28 && fx <= 0.82 && fy > 0.440
                if inTagline || inSun { continue }
            }
            // Fade upper birds over the top-left canopy instead of drawing
            // them on top of the leaves.
            var canopyFade: CGFloat = 1
            if bird.yFrac < 0.30 && fy < 0.22 {
                let edge: CGFloat = 0.40 - fy * 0.8
                var f0 = (fx - edge) / 0.12 + 0.5
                f0 = min(max(f0, 0), 1)
                canopyFade = f0 * f0 * (3 - 2 * f0)
                if canopyFade <= 0.01 { continue }
            }

            let variation = CGFloat((index * 37) % 5) / 4
            let chordScale: CGFloat = 0.90 + 0.20 * variation
            let tailScale: CGFloat = 0.92 + 0.16 * variation
            let wHalf = bird.sizeRef * s
            let dir: CGFloat = bird.leftToRight ? 1 : -1
            let depth = min(max(bird.sizeRef / 13, 0.45), 1)
            let alphaBase: CGFloat = bird.yFrac < 0.30
                ? 0.74 + 0.26 * depth
                : 0.48 + 0.30 * depth
            let alpha = alphaBase * canopyFade

            // Flap/glide envelope: flapping bursts alternate with glides held
            // in a shallow dihedral; each bird has its own bout and phase.
            let boutRaw = 0.5 + 0.5 * sin(t * 2 * .pi / Double(bird.boutSec) + Double(bird.phase) * 1.31)
            let bout = boutRaw * boutRaw * (3 - 2 * boutRaw)
            let flapAmp = 0.10 + 0.90 * bout
            let flap = sin(t * 2 * .pi * Double(bird.flapHz) + Double(bird.phase))
            let lift = 0.24 + flapAmp * flap * 0.62
            let bodyDy = flapAmp * flap * Double(wHalf) * 0.05
            let bankAngle = sin(t * 2 * .pi / 12 + Double(bird.phase) * 0.7) * 0.16 * Double(dir)
            let cosB = cos(bankAngle)
            let sinB = sin(bankAngle)
            func pt(_ lx: CGFloat, _ ly: CGFloat) -> CGPoint {
                let yy = Double(ly) + bodyDy
                return CGPoint(
                    x: CGFloat(Double(x) + Double(lx) * cosB - yy * sinB),
                    y: CGFloat(Double(y) + Double(lx) * sinB + yy * cosB),
                )
            }

            // Front/below-view silhouette as one filled outline: tapered wings
            // with natural curvature, central body, head bump leaning into the
            // direction of travel, and a notched fan tail. Recognizable at
            // every point of the flap cycle.
            let tipX = wHalf * CGFloat(0.97 + 0.03 * flapAmp * flap)
            let tipY = CGFloat(-lift) * wHalf
            let lt = pt(-tipX, tipY)
            let rt = pt(tipX, tipY)
            let lShoulderTop = pt(-0.10 * wHalf, -0.10 * wHalf)
            let headL = pt(-0.06 * wHalf, -0.20 * wHalf)
            let headTop = pt(dir * 0.03 * wHalf, -0.26 * wHalf)
            let headR = pt(0.10 * wHalf, -0.08 * wHalf)
            let rShoulderTop = pt(0.10 * wHalf, -0.10 * wHalf)
            let rBodyLow = pt(0.13 * wHalf, 0.17 * wHalf)
            let tailR = pt(0.17 * wHalf * tailScale, 0.32 * wHalf * tailScale)
            let tailNotch = pt(0, 0.25 * wHalf * tailScale)
            let tailL = pt(-0.17 * wHalf * tailScale, 0.32 * wHalf * tailScale)
            let lBodyLow = pt(-0.13 * wHalf, 0.17 * wHalf)
            var path = Path()
            path.move(to: lt)
            path.addQuadCurve(
                to: lShoulderTop,
                control: pt(-0.55 * wHalf, CGFloat(-lift * 0.55 - 0.10) * wHalf),
            )
            path.addQuadCurve(to: headTop, control: headL)
            path.addQuadCurve(to: rShoulderTop, control: headR)
            path.addQuadCurve(
                to: rt,
                control: pt(0.55 * wHalf, CGFloat(-lift * 0.55 - 0.10) * wHalf),
            )
            path.addQuadCurve(
                to: rBodyLow,
                control: pt(0.55 * wHalf, CGFloat(-lift * 0.45 + Double(chordScale) * 0.20) * wHalf),
            )
            path.addQuadCurve(
                to: tailR,
                control: pt(0.12 * wHalf, 0.27 * wHalf * tailScale),
            )
            path.addQuadCurve(
                to: tailNotch,
                control: pt(0.05 * wHalf, 0.30 * wHalf * tailScale),
            )
            path.addQuadCurve(
                to: tailL,
                control: pt(-0.05 * wHalf, 0.30 * wHalf * tailScale),
            )
            path.addQuadCurve(
                to: lBodyLow,
                control: pt(-0.12 * wHalf, 0.27 * wHalf * tailScale),
            )
            path.addQuadCurve(
                to: lt,
                control: pt(-0.55 * wHalf, CGFloat(-lift * 0.45 + Double(chordScale) * 0.20) * wHalf),
            )
            path.closeSubpath()
            context.fill(path, with: .color(c(0x14161F, Double(alpha))))
        }
    }
}
