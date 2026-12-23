import Foundation
import AVFoundation
import CoreGraphics
import CoreText
import ImageIO
import AppKit

// MARK: - Data Models

struct TeamPoint: Decodable {
    struct FeaturedMeta: Decodable {
        let subtitle: String
        let color: String
        let order: Int
    }
    let team: String
    let conf: String
    let sets: Int
    let aces: Int
    let errors: Int
    let aces_per_set: Double
    let errors_per_set: Double
    let expected_aces: Double
    let residual: Double
    let featured: FeaturedMeta?
}

struct ChartData: Decodable {
    let n: Int
    let avg_errors: Double
    let avg_aces: Double
    let slope: Double
    let intercept: Double
    let r_squared: Double
    let errors_per_extra_ace: Double
    let x_min: Double
    let x_max: Double
    let y_min: Double
    let y_max: Double
    let teams: [TeamPoint]
}

struct BeatInfo: Decodable {
    let id: String
    let text: String
    let start: Double
    let end: Double
    let pause_after: Double
}

struct CaptionChunk: Decodable {
    let text: String
    let start: Double
    let end: Double
}

struct SceneInfo: Decodable {
    let id: String
    let label: String
    let scene_start: Double
    let vo_start: Double
    let vo_end: Double
    let scene_end: Double
    let beats: [BeatInfo]
    let captions: [CaptionChunk]
}

struct Timeline: Decodable {
    let total_duration: Double
    let sample_rate: Int
    let has_vo: Bool
    let voice: String?
    let total_words: Int
    let speaking_wpm: Double
    let overall_wpm: Double
    let scenes: [SceneInfo]
}

// MARK: - Constants & Palette

let outW: Int = 1080
let outH: Int = 1920
let fps: Int32 = 30

// Plot viewport in top-left screen coordinates (1080x1920)
let plotRectTop = CGRect(x: 132, y: 452, width: 876, height: 878)

func hexCG(_ hex: UInt32, alpha: CGFloat = 1.0) -> CGColor {
    return CGColor(
        red: CGFloat((hex >> 16) & 0xFF) / 255.0,
        green: CGFloat((hex >> 8) & 0xFF) / 255.0,
        blue: CGFloat(hex & 0xFF) / 255.0,
        alpha: alpha
    )
}

func hexNS(_ hex: UInt32, alpha: CGFloat = 1.0) -> NSColor {
    return NSColor(
        red: CGFloat((hex >> 16) & 0xFF) / 255.0,
        green: CGFloat((hex >> 8) & 0xFF) / 255.0,
        blue: CGFloat(hex & 0xFF) / 255.0,
        alpha: alpha
    )
}

// Luxury dark obsidian + champagne gold + jewel accents
let cObsidian  = hexCG(0x080D18)
let cMidnight  = hexCG(0x131E35)
let cGlass     = hexCG(0x0E1628, alpha: 0.88)
let cGlassLine = hexCG(0xE2E8F0, alpha: 0.16)
let cGold      = hexCG(0xF5C542)
let cGoldSoft  = hexCG(0xF5C542, alpha: 0.28)
let cEmerald   = hexCG(0x34D399)
let cSapphire  = hexCG(0x38BDF8)
let cAmethyst  = hexCG(0xC084FC)
let cSlateTxt  = hexNS(0x94A3B8)
let cOffWhite  = hexNS(0xF8FAFC)

// MARK: - Math & Easing

@inline(__always) func clamp(_ x: Double, _ lo: Double, _ hi: Double) -> Double {
    return min(hi, max(lo, x))
}

@inline(__always) func norm(_ t: Double, _ t0: Double, _ t1: Double) -> Double {
    if t1 <= t0 { return t >= t1 ? 1.0 : 0.0 }
    return clamp((t - t0) / (t1 - t0), 0.0, 1.0)
}

@inline(__always) func easeInOutCubic(_ u: Double) -> Double {
    let t = clamp(u, 0.0, 1.0)
    return t < 0.5 ? 4.0 * t * t * t : 1.0 - pow(-2.0 * t + 2.0, 3.0) / 2.0
}

@inline(__always) func easeOutCubic(_ u: Double) -> Double {
    let t = clamp(u, 0.0, 1.0)
    return 1.0 - pow(1.0 - t, 3.0)
}

@inline(__always) func easeInOutQuint(_ u: Double) -> Double {
    let t = clamp(u, 0.0, 1.0)
    return t < 0.5 ? 16.0 * t * t * t * t * t : 1.0 - pow(-2.0 * t + 2.0, 5.0) / 2.0
}

@inline(__always) func lerp(_ a: Double, _ b: Double, _ u: Double) -> Double {
    return a + (b - a) * u
}

@inline(__always) func cgY(_ yTop: CGFloat, height: CGFloat = 0) -> CGFloat {
    return CGFloat(outH) - yTop - height
}

// MARK: - Editorial Typography Helpers

func serifBold(_ size: CGFloat) -> NSFont {
    return NSFont(name: "Charter-Black", size: size)
        ?? NSFont(name: "Georgia-Bold", size: size)
        ?? NSFont.boldSystemFont(ofSize: size)
}

func serifTitle(_ size: CGFloat) -> NSFont {
    return NSFont(name: "Charter-Bold", size: size)
        ?? NSFont(name: "Georgia-Bold", size: size)
        ?? NSFont.boldSystemFont(ofSize: size)
}

func sansBold(_ size: CGFloat) -> NSFont {
    return NSFont(name: "AvenirNext-Bold", size: size)
        ?? NSFont(name: "HelveticaNeue-Bold", size: size)
        ?? NSFont.boldSystemFont(ofSize: size)
}

func sansDemi(_ size: CGFloat) -> NSFont {
    return NSFont(name: "AvenirNext-DemiBold", size: size)
        ?? NSFont(name: "HelveticaNeue-Medium", size: size)
        ?? NSFont.systemFont(ofSize: size, weight: .semibold)
}

func sansMed(_ size: CGFloat) -> NSFont {
    return NSFont(name: "AvenirNext-Medium", size: size)
        ?? NSFont(name: "HelveticaNeue", size: size)
        ?? NSFont.systemFont(ofSize: size, weight: .medium)
}

func sansReg(_ size: CGFloat) -> NSFont {
    return NSFont(name: "AvenirNext-Regular", size: size)
        ?? NSFont(name: "HelveticaNeue", size: size)
        ?? NSFont.systemFont(ofSize: size)
}

func makeAttr(_ text: String, font: NSFont, color: NSColor, align: NSTextAlignment = .left, kern: CGFloat = 0, lineSpacing: CGFloat = 2, shadowAlpha: CGFloat = 0) -> NSMutableAttributedString {
    let p = NSMutableParagraphStyle()
    p.alignment = align
    p.lineSpacing = lineSpacing
    var attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
        .paragraphStyle: p,
        .kern: kern,
    ]
    if shadowAlpha > 0 {
        let s = NSShadow()
        s.shadowColor = NSColor(red: 0, green: 0, blue: 0, alpha: shadowAlpha)
        s.shadowBlurRadius = 10
        s.shadowOffset = NSSize(width: 0, height: -2)
        attrs[.shadow] = s
    }
    return NSMutableAttributedString(string: text, attributes: attrs)
}

func drawText(_ ctx: CGContext, attr: NSAttributedString, x: CGFloat, yTop: CGFloat, w: CGFloat, h: CGFloat = 200, alpha: CGFloat = 1.0) {
    let rect = CGRect(x: x, y: cgY(yTop, height: h), width: w, height: h)
    let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(attr), CFRange(location: 0, length: attr.length), CGPath(rect: rect, transform: nil), nil)
    ctx.saveGState()
    ctx.setAlpha(alpha)
    CTFrameDraw(frame, ctx)
    ctx.restoreGState()
}

func measureText(_ attr: NSAttributedString, maxWidth: CGFloat = 920) -> CGSize {
    let fs = CTFramesetterCreateWithAttributedString(attr)
    return CTFramesetterSuggestFrameSizeWithConstraints(fs, CFRange(location: 0, length: attr.length), nil, CGSize(width: maxWidth, height: 600), nil)
}

func drawCenteredInRect(_ ctx: CGContext, attr: NSAttributedString, rectTop: CGRect, alpha: CGFloat = 1.0, yNudge: CGFloat = 0) {
    let sz = measureText(attr, maxWidth: rectTop.width - 12)
    let yTop = rectTop.minY + (rectTop.height - sz.height) / 2.0 + yNudge
    drawText(ctx, attr: attr, x: rectTop.minX + 6, yTop: yTop, w: rectTop.width - 12, h: sz.height + 6, alpha: alpha)
}

func drawRounded(_ ctx: CGContext, rectTop: CGRect, radius: CGFloat, fill: CGColor? = nil, stroke: CGColor? = nil, lineWidth: CGFloat = 0) {
    let rect = CGRect(x: rectTop.minX, y: cgY(rectTop.minY, height: rectTop.height), width: rectTop.width, height: rectTop.height)
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.addPath(path)
    if let f = fill, let s = stroke, lineWidth > 0 {
        ctx.setFillColor(f)
        ctx.setStrokeColor(s)
        ctx.setLineWidth(lineWidth)
        ctx.drawPath(using: .fillStroke)
    } else if let f = fill {
        ctx.setFillColor(f)
        ctx.fillPath()
    } else if let s = stroke, lineWidth > 0 {
        ctx.setStrokeColor(s)
        ctx.setLineWidth(lineWidth)
        ctx.strokePath()
    }
}

func captionWordColor(_ raw: String) -> NSColor? {
    let w = raw.lowercased().trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.symbols))
    switch w {
    case "0.25", "four", "curve", "yellow", "slope", "ace", "system":
        return hexNS(0xF5C542)
    case "nebraska", "0.12", "#1":
        return hexNS(0x34D399)
    case "penn", "state", "0.26":
        return hexNS(0x38BDF8)
    case "texas", "a&m", "0.31", "worst", "champions", "farthest":
        return hexNS(0xC084FC)
    default:
        return nil
    }
}

func buildLuxuryCaption(_ text: String, fontSize: CGFloat = 39) -> NSMutableAttributedString {
    let font = sansDemi(fontSize)
    let p = NSMutableParagraphStyle()
    p.alignment = .center
    p.lineSpacing = 4
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(red: 0, green: 0, blue: 0, alpha: 0.72)
    shadow.shadowBlurRadius = 8
    shadow.shadowOffset = NSSize(width: 0, height: -1)

    let out = NSMutableAttributedString()
    let words = text.split(separator: " ").map(String.init)
    for (i, w) in words.enumerated() {
        var col = captionWordColor(w) ?? hexNS(0xF8FAFC)
        if w.lowercased().contains("a&m") { col = hexNS(0xC084FC) }
        if w == "out" && i + 2 < words.count && words[i+1].lowercased() == "of" && words[i+2].lowercased().hasPrefix("system") {
            col = hexNS(0xF5C542)
        }
        if w.lowercased() == "of" && i > 0 && words[i-1].lowercased() == "out" && i + 1 < words.count && words[i+1].lowercased().hasPrefix("system") {
            col = hexNS(0xF5C542)
        }
        let seg = i < words.count - 1 ? "\(w) " : w
        out.append(NSAttributedString(string: seg, attributes: [
            .font: font,
            .foregroundColor: col,
            .paragraphStyle: p,
            .shadow: shadow,
        ]))
    }
    return out
}

// MARK: - Data-Space Viewport (True Vector Zoom)

struct DataView {
    var xMin: Double
    var xMax: Double
    var yMin: Double
    var yMax: Double
}

func dataToTopLeft(_ dx: Double, _ dy: Double, view: DataView) -> CGPoint {
    let u = (dx - view.xMin) / (view.xMax - view.xMin)
    let v = (dy - view.yMin) / (view.yMax - view.yMin)
    return CGPoint(
        x: plotRectTop.minX + CGFloat(u) * plotRectTop.width,
        y: plotRectTop.maxY - CGFloat(v) * plotRectTop.height
    )
}

func dataToCG(_ dx: Double, _ dy: Double, view: DataView) -> CGPoint {
    let p = dataToTopLeft(dx, dy, view: view)
    return CGPoint(x: p.x, y: cgY(p.y))
}

func lerpView(_ a: DataView, _ b: DataView, _ u: Double) -> DataView {
    return DataView(
        xMin: lerp(a.xMin, b.xMin, u),
        xMax: lerp(a.xMax, b.xMax, u),
        yMin: lerp(a.yMin, b.yMin, u),
        yMax: lerp(a.yMax, b.yMax, u)
    )
}

// MARK: - Subtle Procedural Grain Texture (1 time, cached)

func makeGrainImage(w: Int = 270, h: Int = 480) -> CGImage {
    var pixels = [UInt8](repeating: 0, count: w * h * 4)
    var seed: UInt64 = 0xDEADBEEF12345678
    for i in 0..<(w * h) {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        let val = UInt8((seed >> 56) & 0xFF)
        let o = i * 4
        pixels[o] = val
        pixels[o + 1] = val
        pixels[o + 2] = val
        pixels[o + 3] = 7 // ~2.7% ultra-subtle velvet film grain
    }
    let cs = CGColorSpaceCreateDeviceRGB()
    let prov = CGDataProvider(data: Data(pixels) as CFData)!
    return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: cs, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: prov, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
}

// MARK: - Team Leader Pill (Crisp, Zero-Overlap)

func drawTeamCallout(
    _ ctx: CGContext,
    team: TeamPoint,
    displayName: String,
    subtitle: String,
    accentCG: CGColor,
    accentNS: NSColor,
    view: DataView,
    dotOffsetX: CGFloat,
    dotOffsetY: CGFloat,
    alignRight: Bool,
    alpha: CGFloat
) {
    if alpha <= 0.01 { return }
    let p = dataToTopLeft(team.errors_per_set, team.aces_per_set, view: view)
    let pillW: CGFloat = 246
    let pillH: CGFloat = 86

    let pillX = alignRight ? (p.x + dotOffsetX - pillW) : (p.x + dotOffsetX)
    let pillY = p.y + dotOffsetY - pillH / 2.0

    // Clamp cleanly inside canvas safe area so nothing EVER clips off-screen
    let clampedX = min(1038 - pillW, max(124, pillX))
    let clampedY = min(1335 - pillH, max(458, pillY))
    let rectTop = CGRect(x: clampedX, y: clampedY, width: pillW, height: pillH)

    // Delicate leader hairline from dot to nearest edge of pill
    let dotCG = CGPoint(x: p.x, y: cgY(p.y))
    let anchorX = clampedX + (p.x < clampedX ? 0 : (p.x > clampedX + pillW ? pillW : pillW / 2.0))
    let anchorY = clampedY + (p.y < clampedY ? 0 : (p.y > clampedY + pillH ? pillH : pillH / 2.0))
    let anchorCG = CGPoint(x: anchorX, y: cgY(anchorY))

    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.setStrokeColor(accentCG.copy(alpha: 0.55)!)
    ctx.setLineWidth(1.8)
    ctx.move(to: dotCG)
    ctx.addLine(to: anchorCG)
    ctx.strokePath()

    // Soft glass pill
    ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 18, color: hexCG(0x000000, alpha: 0.55))
    drawRounded(ctx, rectTop: rectTop, radius: 14, fill: hexCG(0x0C1324, alpha: 0.90), stroke: accentCG.copy(alpha: 0.60), lineWidth: 1.8)
    ctx.setShadow(offset: .zero, blur: 0, color: nil)

    // Left accent vertical stripe inside pill
    let stripeTop = CGRect(x: rectTop.minX + 10, y: rectTop.minY + 14, width: 4, height: rectTop.height - 28)
    drawRounded(ctx, rectTop: stripeTop, radius: 2, fill: accentCG)

    let nameAttr = makeAttr(displayName, font: sansBold(22), color: cOffWhite, kern: 0.2)
    drawText(ctx, attr: nameAttr, x: rectTop.minX + 24, yTop: rectTop.minY + 11, w: pillW - 32, h: 38)

    let resStr = String(format: "−%.2f", abs(team.residual))
    let rowAttr = NSMutableAttributedString()
    rowAttr.append(makeAttr(resStr + " ", font: serifBold(25), color: accentNS))
    rowAttr.append(makeAttr(subtitle, font: sansMed(16), color: cSlateTxt))
    drawText(ctx, attr: rowAttr, x: rectTop.minX + 24, yTop: rectTop.minY + 41, w: pillW - 30, h: 42)
    ctx.restoreGState()
}

func drawResidualAndDot(
    _ ctx: CGContext,
    team: TeamPoint,
    accentCG: CGColor,
    view: DataView,
    dotRadius: CGFloat,
    traceProgress: Double,
    pulseLocalT: Double,
    alpha: CGFloat,
    glowStrength: Double
) {
    if alpha <= 0.01 { return }
    let pDot = dataToCG(team.errors_per_set, team.aces_per_set, view: view)
    let pExp = dataToCG(team.errors_per_set, team.expected_aces, view: view)

    ctx.saveGState()
    ctx.setAlpha(alpha)

    // Dashed vertical residual dropping smoothly from trendline to dot
    if traceProgress > 0.01 {
        let curY = pExp.y + (pDot.y - pExp.y) * CGFloat(traceProgress)
        // Soft luminous backing
        ctx.saveGState()
        ctx.setStrokeColor(accentCG.copy(alpha: CGFloat(0.24 * glowStrength))!)
        ctx.setLineWidth(10)
        ctx.setLineCap(.round)
        ctx.move(to: pExp)
        ctx.addLine(to: CGPoint(x: pExp.x, y: curY))
        ctx.strokePath()
        ctx.restoreGState()

        // Crisp dashed vector line
        ctx.saveGState()
        ctx.setStrokeColor(accentCG.copy(alpha: 0.92)!)
        ctx.setLineWidth(3.0)
        ctx.setLineDash(phase: 0, lengths: [7, 6])
        ctx.move(to: pExp)
        ctx.addLine(to: CGPoint(x: pExp.x, y: curY))
        ctx.strokePath()
        ctx.restoreGState()

        // Small gold anchor node right on the regression curve
        ctx.setFillColor(cGold)
        ctx.addEllipse(in: CGRect(x: pExp.x - 4.5, y: pExp.y - 4.5, width: 9, height: 9))
        ctx.fillPath()
    }

    // Soft concentric jewel bloom
    let breathe = pulseLocalT >= 0 ? (0.5 + 0.5 * sin(pulseLocalT * 3.4)) : 0.3
    let haloR = dotRadius * CGFloat(2.9 + 0.85 * breathe * glowStrength)
    let cs = CGColorSpaceCreateDeviceRGB()
    let cols = [accentCG.copy(alpha: CGFloat(0.45 * glowStrength))!, accentCG.copy(alpha: 0.0)!] as CFArray
    if let g = CGGradient(colorsSpace: cs, colors: cols, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(g, startCenter: pDot, startRadius: 0, endCenter: pDot, endRadius: haloR, options: [])
    }

    // Expanding elegant sonar rings on reveal
    if pulseLocalT >= 0 {
        for k in 0..<2 {
            let rt = pulseLocalT - Double(k) * 0.42
            if rt > 0 && rt < 1.65 {
                let u = easeOutCubic(rt / 1.65)
                let rad = dotRadius + CGFloat(54.0 * u)
                ctx.saveGState()
                ctx.setStrokeColor(accentCG.copy(alpha: CGFloat((1.0 - u) * 0.80))!)
                ctx.setLineWidth(CGFloat(2.6 * (1.0 - 0.55 * u)))
                ctx.addEllipse(in: CGRect(x: pDot.x - rad, y: pDot.y - rad, width: rad * 2, height: rad * 2))
                ctx.strokePath()
                ctx.restoreGState()
            }
        }
    }

    // Core jewel dot with crisp obsidian inner keyline + pure white rim
    ctx.setFillColor(accentCG)
    ctx.addEllipse(in: CGRect(x: pDot.x - dotRadius, y: pDot.y - dotRadius, width: dotRadius * 2, height: dotRadius * 2))
    ctx.fillPath()

    ctx.setStrokeColor(hexCG(0xFFFFFF, alpha: 0.96))
    ctx.setLineWidth(2.6)
    ctx.addEllipse(in: CGRect(x: pDot.x - dotRadius, y: pDot.y - dotRadius, width: dotRadius * 2, height: dotRadius * 2))
    ctx.strokePath()

    ctx.restoreGState()
}

// MARK: - Pixel Buffer Helper

func makePixelBuffer(pool: CVPixelBufferPool, draw: (CGContext) -> Void) -> CVPixelBuffer {
    var maybeBuf: CVPixelBuffer?
    let st = CVPixelBufferPoolCreatePixelBuffer(nil, pool, &maybeBuf)
    guard st == kCVReturnSuccess, let pb = maybeBuf else {
        fatalError("Failed to create CVPixelBuffer: \(st)")
    }
    CVPixelBufferLockBaseAddress(pb, [])
    let base = CVPixelBufferGetBaseAddress(pb)!
    let bpr = CVPixelBufferGetBytesPerRow(pb)
    let cs = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    let ctx = CGContext(data: base, width: outW, height: outH, bitsPerComponent: 8, bytesPerRow: bpr, space: cs, bitmapInfo: info)!
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    draw(ctx)
    CVPixelBufferUnlockBaseAddress(pb, [])
    return pb
}

// MARK: - Main

func main() {
    let args = CommandLine.arguments
    if args.count < 5 {
        fputs("Usage: render_reel <chart_data.json> <timeline.json> <master_mix.wav> <output.mp4>\n", stderr)
        exit(1)
    }
    let chartData = try! JSONDecoder().decode(ChartData.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
    let timeline = try! JSONDecoder().decode(Timeline.self, from: Data(contentsOf: URL(fileURLWithPath: args[2])))
    let audioPath = args[3]
    let outputPath = args[4]

    let grainImg = makeGrainImage()

    let bgTeams = chartData.teams.filter { $0.featured == nil }
    let nebraska = chartData.teams.first { $0.team == "Nebraska" }!
    let pennSt   = chartData.teams.first { $0.team == "Penn St." }!
    let tamu     = chartData.teams.first { $0.team == "Texas A&M" }!

    var sceneById: [String: SceneInfo] = [:]
    var beatById: [String: BeatInfo] = [:]
    for s in timeline.scenes {
        sceneById[s.id] = s
        for b in s.beats { beatById[b.id] = b }
    }

    let s1 = sceneById["scene1_hook"]!
    let s2 = sceneById["scene2_baseline"]!
    let s3i = sceneById["scene3_twist_intro"]!
    let s3n = sceneById["scene3_nebraska"]!
    let s3p = sceneById["scene3_pennst"]!
    let s3t = sceneById["scene3_tamu"]!
    let s4 = sceneById["scene4_insight"]!
    let s5 = sceneById["scene5_cta"]!

    let bS2b = beatById["s2_b"]!
    let bS2c = beatById["s2_c"]!
    let bS3Neb = beatById["s3_neb"]!
    let bS3Psu = beatById["s3_psu"]!
    let bS3TamuA = beatById["s3_tamu_a"]!
    let bS4c = beatById["s4_c"]!
    let bS4d = beatById["s4_d"]!
    let bS5b = beatById["s5_b"]!

    let fullView = DataView(xMin: 0.78, xMax: 4.30, yMin: 0.78, yMax: 2.40)
    let zoomCluster = DataView(xMin: 1.40, xMax: 3.55, yMin: 1.05, yMax: 1.90)
    let zoomNeb = DataView(xMin: 1.38, xMax: 3.50, yMin: 1.07, yMax: 1.88)
    let zoomTamu = DataView(xMin: 1.45, xMax: 3.55, yMin: 1.06, yMax: 1.85)

    func viewAt(_ t: Double) -> DataView {
        if t < s2.scene_start {
            let u = easeInOutCubic(norm(t, s1.scene_start, s1.scene_end))
            return lerpView(fullView, DataView(xMin: 0.84, xMax: 4.24, yMin: 0.81, yMax: 2.37), u)
        } else if t < s3i.scene_start {
            let u = easeInOutCubic(norm(t, s2.scene_start, s2.scene_end))
            return lerpView(DataView(xMin: 0.84, xMax: 4.24, yMin: 0.81, yMax: 2.37), fullView, u)
        } else if t < s3n.scene_start {
            let u = easeInOutQuint(norm(t, s3i.scene_start + 0.35, s3i.scene_end))
            return lerpView(fullView, zoomCluster, u)
        } else if t < s3p.scene_start {
            let u = easeInOutCubic(norm(t, s3n.scene_start, s3n.scene_start + 1.0))
            return lerpView(zoomCluster, zoomNeb, u)
        } else if t < s3t.scene_start {
            let u = easeInOutCubic(norm(t, s3p.scene_start, s3p.scene_start + 0.9))
            return lerpView(zoomNeb, zoomCluster, u)
        } else if t < s4.scene_start {
            let u = easeInOutCubic(norm(t, s3t.scene_start, s3t.scene_end - 0.5))
            return lerpView(zoomCluster, zoomTamu, u)
        } else if t < s5.scene_start {
            let u = easeInOutQuint(norm(t, s4.scene_start, s4.scene_start + 1.45))
            return lerpView(zoomTamu, fullView, u)
        } else {
            let u = easeInOutCubic(norm(t, s5.scene_start, s5.scene_end))
            let b = 0.02 * sin(u * .pi)
            return DataView(xMin: fullView.xMin + b * 2, xMax: fullView.xMax - b * 2, yMin: fullView.yMin + b, yMax: fullView.yMax - b)
        }
    }

    let totalDur = timeline.total_duration
    let totalFrames = Int(ceil(totalDur * Double(fps)))

    let tmpVideoPath = outputPath + ".silent.mov"
    let fm = FileManager.default
    try? fm.removeItem(atPath: tmpVideoPath)
    try? fm.removeItem(atPath: outputPath)

    let writer = try! AVAssetWriter(outputURL: URL(fileURLWithPath: tmpVideoPath), fileType: .mov)
    let videoSettings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: outW,
        AVVideoHeightKey: outH,
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 3_600_000,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            AVVideoMaxKeyFrameIntervalKey: 30,
            AVVideoExpectedSourceFrameRateKey: 30,
        ]
    ]
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
    input.expectsMediaDataInRealTime = false
    let pbAttrs: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: outW,
        kCVPixelBufferHeightKey as String: outH,
        kCVPixelBufferCGImageCompatibilityKey as String: true,
        kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
    ]
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: pbAttrs)
    writer.add(input)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)

    print("Rendering \(totalFrames) luxury vector frames (\(String(format: "%.2f", totalDur))s @ \(fps)fps, \(String(format: "%.1f", timeline.overall_wpm)) overall WPM)...")

    for frameIdx in 0..<totalFrames {
        while !input.isReadyForMoreMediaData {
            Thread.sleep(forTimeInterval: 0.004)
        }
        let t = Double(frameIdx) / Double(fps)
        let view = viewAt(t)
        let zoomFactor = (fullView.xMax - fullView.xMin) / (view.xMax - view.xMin) // ~1.0 wide -> ~1.67 zoomed

        // Dynamic opacities
        let inScene3 = easeInOutCubic(norm(t, s3i.scene_start + 0.35, s3i.scene_end))
        let outScene3 = 1.0 - easeInOutCubic(norm(t, s4.scene_start, s4.scene_start + 1.0))
        let spotlight = inScene3 * outScene3 // 0 = wide, 1 = zoomed spotlight

        let bgCloudAlpha = lerp(0.42, 0.16, spotlight)
        let headerAlpha = CGFloat(lerp(1.0, 0.0, easeInOutCubic(norm(t, s3i.scene_start + 0.45, s3n.scene_start - 0.1)) * outScene3))

        let pb = makePixelBuffer(pool: adaptor.pixelBufferPool!) { ctx in
            let cs = CGColorSpaceCreateDeviceRGB()

            // 1. Atmospheric Obsidian-Midnight Canvas
            ctx.setFillColor(cObsidian)
            ctx.fill(CGRect(x: 0, y: 0, width: outW, height: outH))

            let radCols = [cMidnight, cObsidian] as CFArray
            if let g = CGGradient(colorsSpace: cs, colors: radCols, locations: [0.0, 1.0]) {
                ctx.drawRadialGradient(g, startCenter: CGPoint(x: 560, y: cgY(880)), startRadius: 0, endCenter: CGPoint(x: 560, y: cgY(880)), endRadius: 960, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }

            // Ultra-subtle film grain overlay
            ctx.draw(grainImg, in: CGRect(x: 0, y: 0, width: outW, height: outH))

            // 2. Refined Editorial Header (visible in Scenes 1, 2, 4, 5)
            if headerAlpha > 0.02 {
                ctx.saveGState()
                ctx.setAlpha(headerAlpha)
                // Delicate champagne gold accent rule
                drawRounded(ctx, rectTop: CGRect(x: 82, y: 80, width: 58, height: 4), radius: 2, fill: cGold)
                let eyebrow = makeAttr("2025 NCAA DIVISION I  ·  WOMEN'S VOLLEYBALL", font: sansDemi(19), color: hexNS(0x94A3B8), kern: 2.8)
                drawText(ctx, attr: eyebrow, x: 82, yTop: 100, w: 920, h: 32)
                let title = makeAttr("Who Beats the\nServing Curve?", font: serifBold(62), color: cOffWhite, kern: -0.6, lineSpacing: 0)
                drawText(ctx, attr: title, x: 80, yTop: 132, w: 920, h: 156)
                let sub = makeAttr("Service errors vs. aces per set across all 348 programs", font: sansReg(24), color: hexNS(0x94A3B8))
                drawText(ctx, attr: sub, x: 82, yTop: 292, w: 920, h: 38)
                ctx.restoreGState()
            }

            // 3. Minimal Hairline Gridlines & Axis Ticks (always razor sharp!)
            let yStep = zoomFactor > 1.3 ? 0.2 : 0.2
            var yVal = ceil(view.yMin / yStep) * yStep
            while yVal <= view.yMax + 0.001 {
                let pLeft = dataToCG(view.xMin, yVal, view: view)
                let pRight = dataToCG(view.xMax, yVal, view: view)
                ctx.saveGState()
                ctx.setStrokeColor(hexCG(0x94A3B8, alpha: 0.11))
                ctx.setLineWidth(1.2)
                ctx.move(to: pLeft)
                ctx.addLine(to: pRight)
                ctx.strokePath()
                ctx.restoreGState()

                let pTop = dataToTopLeft(view.xMin, yVal, view: view)
                let lbl = makeAttr(String(format: "%.1f", yVal), font: sansMed(20), color: hexNS(0x94A3B8, alpha: 0.85), align: .right)
                drawText(ctx, attr: lbl, x: 60, yTop: pTop.y - 13, w: 58, h: 28)
                yVal += yStep
            }

            let xStep = zoomFactor > 1.3 ? 0.5 : 0.5
            var xVal = ceil(view.xMin / xStep) * xStep
            while xVal <= view.xMax + 0.001 {
                let pBot = dataToCG(xVal, view.yMin, view: view)
                ctx.saveGState()
                ctx.setStrokeColor(hexCG(0x94A3B8, alpha: 0.22))
                ctx.setLineWidth(1.2)
                ctx.move(to: CGPoint(x: pBot.x, y: pBot.y))
                ctx.addLine(to: CGPoint(x: pBot.x, y: pBot.y - 7))
                ctx.strokePath()
                ctx.restoreGState()

                let pTop = dataToTopLeft(xVal, view.yMin, view: view)
                let lbl = makeAttr(String(format: "%.1f", xVal), font: sansMed(20), color: hexNS(0x94A3B8, alpha: 0.85), align: .center)
                drawText(ctx, attr: lbl, x: pTop.x - 32, yTop: plotRectTop.maxY + 12, w: 64, h: 28)
                xVal += xStep
            }

            // Whisper-thin baseline X & Y axes
            ctx.saveGState()
            ctx.setStrokeColor(hexCG(0x94A3B8, alpha: 0.25))
            ctx.setLineWidth(1.5)
            let originCG = CGPoint(x: plotRectTop.minX, y: cgY(plotRectTop.maxY))
            ctx.move(to: originCG)
            ctx.addLine(to: CGPoint(x: plotRectTop.maxX, y: originCG.y))
            ctx.move(to: originCG)
            ctx.addLine(to: CGPoint(x: originCG.x, y: cgY(plotRectTop.minY)))
            ctx.strokePath()
            ctx.restoreGState()

            // Axis Titles
            let xTitle = makeAttr("SERVICE ERRORS PER SET", font: sansDemi(18), color: hexNS(0xCBD5E1, alpha: 0.78), align: .center, kern: 2.2)
            drawText(ctx, attr: xTitle, x: plotRectTop.minX, yTop: plotRectTop.maxY + 52, w: plotRectTop.width, h: 30)

            ctx.saveGState()
            ctx.translateBy(x: 38, y: cgY(plotRectTop.midY))
            ctx.rotate(by: .pi / 2)
            let yTitle = makeAttr("ACES PER SET", font: sansDemi(18), color: hexNS(0xCBD5E1, alpha: 0.78), align: .center, kern: 2.2)
            let ySz = measureText(yTitle, maxWidth: 400)
            let yRect = CGRect(x: -ySz.width / 2, y: -ySz.height / 2, width: ySz.width, height: ySz.height)
            let yFrame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(yTitle), CFRange(location: 0, length: yTitle.length), CGPath(rect: yRect, transform: nil), nil)
            CTFrameDraw(yFrame, ctx)
            ctx.restoreGState()

            // 4. Clipped Vector Plot Area
            ctx.saveGState()
            let clipCG = CGRect(x: plotRectTop.minX - 6, y: cgY(plotRectTop.maxY + 6), width: plotRectTop.width + 12, height: plotRectTop.height + 12)
            ctx.clip(to: clipCG)

            // Subtle D1 345 background glass nodes
            let dotR: CGFloat = CGFloat(lerp(5.2, 6.8, spotlight))
            for team in bgTeams {
                let p = dataToCG(team.errors_per_set, team.aces_per_set, view: view)
                let rect = CGRect(x: p.x - dotR, y: p.y - dotR, width: dotR * 2, height: dotR * 2)
                ctx.setFillColor(hexCG(0x8CA4C4, alpha: CGFloat(bgCloudAlpha * 0.58)))
                ctx.addEllipse(in: rect)
                ctx.fillPath()
                ctx.setStrokeColor(hexCG(0xCBD5E1, alpha: CGFloat(bgCloudAlpha * 0.42)))
                ctx.setLineWidth(0.9)
                ctx.addEllipse(in: rect)
                ctx.strokePath()
            }

            // Champagne Gold Linear Regression Line (draws smoothly in Scene 2, already softly visible in Scene 1)
            let lineDrawU: Double
            if t < s2.scene_start {
                lineDrawU = 1.0
            } else if t < bS2b.start - 0.15 {
                // Wipe cleanly out before redrawing on cue
                lineDrawU = 1.0 - easeInOutCubic(norm(t, s2.scene_start + 0.1, s2.scene_start + 0.85))
            } else if t < s3i.scene_start {
                lineDrawU = easeInOutCubic(norm(t, bS2b.start - 0.15, bS2b.start + 1.45))
            } else {
                lineDrawU = 1.0
            }

            if lineDrawU > 0.01 {
                let x0 = chartData.x_min - 0.05
                let x1 = lerp(x0, chartData.x_max + 0.05, lineDrawU)
                let p0 = dataToCG(x0, chartData.slope * x0 + chartData.intercept, view: view)
                let p1 = dataToCG(x1, chartData.slope * x1 + chartData.intercept, view: view)
                let lineIntensity = t >= bS2b.start - 0.15 && t < s3i.scene_start ? 1.0 : 0.90

                // Soft warm golden glow
                ctx.saveGState()
                ctx.setLineCap(.round)
                ctx.setStrokeColor(cGold.copy(alpha: CGFloat(0.20 * lineIntensity))!)
                ctx.setLineWidth(18)
                ctx.move(to: p0)
                ctx.addLine(to: p1)
                ctx.strokePath()
                ctx.setStrokeColor(cGold.copy(alpha: CGFloat(lineIntensity))!)
                ctx.setLineWidth(4.2)
                ctx.move(to: p0)
                ctx.addLine(to: p1)
                ctx.strokePath()

                // Delicate glowing spark while sweeping in Scene 2
                if t >= bS2b.start - 0.15 && lineDrawU < 0.99 {
                    let spCols = [hexCG(0xFFFFFF, alpha: 0.95), cGold.copy(alpha: 0.45)!, cGold.copy(alpha: 0.0)!] as CFArray
                    if let g = CGGradient(colorsSpace: cs, colors: spCols, locations: [0.0, 0.35, 1.0]) {
                        ctx.drawRadialGradient(g, startCenter: p1, startRadius: 0, endCenter: p1, endRadius: 34, options: [])
                    }
                }
                ctx.restoreGState()
            }

            // Scene 2: Luxury Rise/Run Slope Triangle right on the curve (+1.00 Errors -> +0.25 Aces)
            if t >= bS2b.start + 0.65 && t < s3i.scene_start + 0.15 {
                let triIn = easeOutCubic(norm(t, bS2b.start + 0.65, bS2b.start + 1.45))
                let triOut = 1.0 - easeInOutCubic(norm(t, s3i.scene_start - 0.45, s3i.scene_start + 0.15))
                let triA = CGFloat(triIn * triOut)
                let rx0 = 2.85
                let rx1 = 3.85
                let ry0 = chartData.slope * rx0 + chartData.intercept
                let ry1 = chartData.slope * rx1 + chartData.intercept
                let pA = dataToCG(rx0, ry0, view: view)
                let pB = dataToCG(lerp(rx0, rx1, triIn), ry0, view: view)
                let pC = dataToCG(rx1, lerp(ry0, ry1, easeOutCubic(norm(t, bS2b.start + 1.25, bS2b.start + 1.85))), view: view)

                ctx.saveGState()
                ctx.setAlpha(triA)
                ctx.setStrokeColor(cGold.copy(alpha: 0.82)!)
                ctx.setLineWidth(2.4)
                ctx.setLineDash(phase: 0, lengths: [6, 5])
                ctx.move(to: pA)
                ctx.addLine(to: pB)
                ctx.strokePath()
                if t >= bS2b.start + 1.25 {
                    ctx.move(to: CGPoint(x: pC.x, y: pA.y))
                    ctx.addLine(to: pC)
                    ctx.strokePath()
                }
                ctx.restoreGState()

                let pMidBot = dataToTopLeft((rx0 + rx1) / 2.0, ry0, view: view)
                let runLbl = makeAttr("+1.0 Error", font: sansDemi(18), color: hexNS(0xF5C542), align: .center)
                drawText(ctx, attr: runLbl, x: pMidBot.x - 65, yTop: pMidBot.y + 10, w: 130, h: 26, alpha: triA)

                let pMidR = dataToTopLeft(rx1, (ry0 + ry1) / 2.0, view: view)
                let riseLbl = makeAttr("+0.25\nAce", font: sansDemi(18), color: hexNS(0xF5C542), align: .left, lineSpacing: 0)
                drawText(ctx, attr: riseLbl, x: pMidR.x + 14, yTop: pMidR.y - 26, w: 80, h: 58, alpha: triA * CGFloat(easeOutCubic(norm(t, bS2b.start + 1.3, bS2b.start + 1.8))))
            }

            // Featured Dots & Residual Traces
            let baseDotR: CGFloat = CGFloat(lerp(11.5, 14.5, spotlight))
            let showAllStatic = (t < s2.scene_start) || (t >= s4.scene_start + 0.6)
            let preStaticFade = 1.0 - easeInOutCubic(norm(t, s2.scene_start, s2.scene_start + 0.65))
            let postStaticFade = easeInOutCubic(norm(t, s4.scene_start + 0.6, s4.scene_start + 1.4))

            if t < s3n.scene_start {
                let quietAlpha = CGFloat(max(preStaticFade, 0.25))
                drawResidualAndDot(ctx, team: nebraska, accentCG: cEmerald, view: view, dotRadius: baseDotR, traceProgress: t < s2.scene_start ? 1.0 : 0.0, pulseLocalT: -1, alpha: t < s2.scene_start ? 0.95 : quietAlpha, glowStrength: t < s2.scene_start ? 0.65 : 0.22)
                drawResidualAndDot(ctx, team: pennSt, accentCG: cSapphire, view: view, dotRadius: baseDotR, traceProgress: t < s2.scene_start ? 1.0 : 0.0, pulseLocalT: -1, alpha: t < s2.scene_start ? 0.95 : quietAlpha, glowStrength: t < s2.scene_start ? 0.65 : 0.22)
                drawResidualAndDot(ctx, team: tamu, accentCG: cAmethyst, view: view, dotRadius: baseDotR, traceProgress: t < s2.scene_start ? 1.0 : 0.0, pulseLocalT: -1, alpha: t < s2.scene_start ? 0.95 : quietAlpha, glowStrength: t < s2.scene_start ? 0.65 : 0.22)
            } else if showAllStatic {
                let a = CGFloat(max(postStaticFade, 0.95))
                drawResidualAndDot(ctx, team: nebraska, accentCG: cEmerald, view: view, dotRadius: baseDotR, traceProgress: 1.0, pulseLocalT: -1, alpha: a, glowStrength: 0.55)
                drawResidualAndDot(ctx, team: pennSt, accentCG: cSapphire, view: view, dotRadius: baseDotR, traceProgress: 1.0, pulseLocalT: -1, alpha: a, glowStrength: 0.55)
                drawResidualAndDot(ctx, team: tamu, accentCG: cAmethyst, view: view, dotRadius: baseDotR, traceProgress: 1.0, pulseLocalT: -1, alpha: a, glowStrength: 0.65)
            } else {
                // Sequential spotlight reveal in Scene 3
                let nebTrace = easeOutCubic(norm(t, bS3Neb.start, bS3Neb.start + 0.75))
                let psuTrace = easeOutCubic(norm(t, bS3Psu.start, bS3Psu.start + 0.70))
                let tamuTrace = easeOutCubic(norm(t, bS3TamuA.start + 0.15, bS3TamuA.start + 0.95))
                let nebGlow = (t >= bS3Neb.start && t < bS3Psu.start) ? 1.0 : 0.45
                let psuGlow = (t >= bS3Psu.start && t < bS3TamuA.start) ? 1.0 : 0.45
                let tamuGlow = t >= bS3TamuA.start ? 1.05 : 0.30

                drawResidualAndDot(ctx, team: nebraska, accentCG: cEmerald, view: view, dotRadius: baseDotR, traceProgress: nebTrace, pulseLocalT: t - bS3Neb.start, alpha: t >= bS3Neb.start - 0.1 ? 1.0 : 0.28, glowStrength: nebGlow)
                drawResidualAndDot(ctx, team: pennSt, accentCG: cSapphire, view: view, dotRadius: baseDotR, traceProgress: psuTrace, pulseLocalT: t - bS3Psu.start, alpha: t >= bS3Psu.start - 0.1 ? 1.0 : 0.28, glowStrength: psuGlow)
                drawResidualAndDot(ctx, team: tamu, accentCG: cAmethyst, view: view, dotRadius: baseDotR, traceProgress: tamuTrace, pulseLocalT: t - bS3TamuA.start, alpha: t >= bS3TamuA.start - 0.1 ? 1.0 : 0.28, glowStrength: tamuGlow)
            }

            ctx.restoreGState() // end plot clip

            // 5. Crisp Dynamic Leader Pills (rendered OUTSIDE clip so never cropped!)
            let widePillsA: CGFloat
            if t < s2.scene_start {
                widePillsA = CGFloat(easeOutCubic(norm(t, 0.25, 0.75)) * (1.0 - easeInOutCubic(norm(t, s1.scene_end - 0.45, s1.scene_end))))
            } else if t >= s5.scene_start {
                widePillsA = CGFloat(easeOutCubic(norm(t, s5.scene_start + 0.2, s5.scene_start + 0.85)))
            } else {
                widePillsA = 0
            }

            if widePillsA > 0.01 {
                drawTeamCallout(ctx, team: nebraska, displayName: "Nebraska", subtitle: "#1 Seed", accentCG: cEmerald, accentNS: hexNS(0x34D399), view: view, dotOffsetX: -24, dotOffsetY: 78, alignRight: true, alpha: widePillsA)
                drawTeamCallout(ctx, team: pennSt, displayName: "Penn St.", subtitle: "#25", accentCG: cSapphire, accentNS: hexNS(0x38BDF8), view: view, dotOffsetX: 34, dotOffsetY: -6, alignRight: false, alpha: widePillsA)
                drawTeamCallout(ctx, team: tamu, displayName: "Texas A&M", subtitle: "Champ", accentCG: cAmethyst, accentNS: hexNS(0xC084FC), view: view, dotOffsetX: -12, dotOffsetY: 88, alignRight: false, alpha: widePillsA)
            }

            // Scene 3 floating leader pills appearing as each team is called out
            if t >= bS3Neb.start - 0.05 && t < s4.scene_start + 0.35 {
                let s3Out = 1.0 - easeInOutCubic(norm(t, s4.scene_start - 0.15, s4.scene_start + 0.35))
                let nebA = CGFloat(easeOutCubic(norm(t, bS3Neb.start, bS3Neb.start + 0.45)) * s3Out)
                let psuA = CGFloat(easeOutCubic(norm(t, bS3Psu.start, bS3Psu.start + 0.45)) * s3Out)
                let tamuA = CGFloat(easeOutCubic(norm(t, bS3TamuA.start + 0.1, bS3TamuA.start + 0.55)) * s3Out)

                drawTeamCallout(ctx, team: nebraska, displayName: "Nebraska", subtitle: "#1 Seed", accentCG: cEmerald, accentNS: hexNS(0x34D399), view: view, dotOffsetX: 16, dotOffsetY: 96, alignRight: true, alpha: nebA)
                drawTeamCallout(ctx, team: pennSt, displayName: "Penn St.", subtitle: "#25", accentCG: cSapphire, accentNS: hexNS(0x38BDF8), view: view, dotOffsetX: 36, dotOffsetY: -12, alignRight: false, alpha: psuA)
                drawTeamCallout(ctx, team: tamu, displayName: "Texas A&M", subtitle: "Champ", accentCG: cAmethyst, accentNS: hexNS(0xC084FC), view: view, dotOffsetX: -18, dotOffsetY: 98, alignRight: false, alpha: tamuA)
            }

            // 6. Scene 1 Hook Pill (dedicated empty band below subtitle)
            if t < s2.scene_start {
                let aIn = easeOutCubic(norm(t, 0.08, 0.55))
                let aOut = 1.0 - easeInOutCubic(norm(t, s1.scene_end - 0.45, s1.scene_end))
                let a = CGFloat(aIn * aOut)
                let slide = CGFloat((1.0 - aIn) * 18.0)
                let pill = CGRect(x: 82, y: 348 + slide, width: 576, height: 66)
                ctx.saveGState()
                ctx.setAlpha(a)
                ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 18, color: hexCG(0x000000, alpha: 0.45))
                drawRounded(ctx, rectTop: pill, radius: 14, fill: cGlass, stroke: cAmethyst.copy(alpha: 0.52), lineWidth: 1.8)
                ctx.setShadow(offset: .zero, blur: 0, color: nil)
                let badge = CGRect(x: pill.minX + 10, y: pill.minY + 10, width: 158, height: 46)
                drawRounded(ctx, rectTop: badge, radius: 10, fill: cAmethyst)
                drawCenteredInRect(ctx, attr: makeAttr("WORST", font: sansBold(27), color: hexNS(0x0B0F1C), align: .center, kern: 1.8), rectTop: badge, yNudge: -1)
                drawCenteredInRect(ctx, attr: makeAttr("SERVING RATIO?", font: sansBold(27), color: cOffWhite, align: .center, kern: 1.8), rectTop: CGRect(x: pill.minX + 178, y: pill.minY, width: 388, height: 66), yNudge: -1)
                ctx.restoreGState()
            }

            // 7. Scene 2 Legend Pill + Equation Callout (dedicated band)
            if t >= s2.scene_start - 0.1 && t < s3i.scene_start + 0.1 {
                let aIn = easeOutCubic(norm(t, s2.scene_start + 0.25, s2.scene_start + 0.85))
                let aOut = 1.0 - easeInOutCubic(norm(t, s3i.scene_start - 0.40, s3i.scene_start + 0.1))
                let glowOn = easeOutCubic(norm(t, bS2b.start - 0.2, bS2b.start + 0.4)) * (1.0 - easeOutCubic(norm(t, bS2c.end, bS2c.end + 0.6)))
                let pill = CGRect(x: 82, y: 348, width: 690, height: 58)
                ctx.saveGState()
                ctx.setAlpha(CGFloat(aIn * aOut))
                if glowOn > 0.02 {
                    ctx.setShadow(offset: .zero, blur: 18, color: cGold.copy(alpha: CGFloat(0.45 * glowOn))!)
                }
                drawRounded(ctx, rectTop: pill, radius: 14, fill: cGlass, stroke: glowOn > 0.05 ? cGold.copy(alpha: CGFloat(0.35 + 0.55 * glowOn)) : cGlassLine, lineWidth: glowOn > 0.05 ? 2.2 : 1.5)
                ctx.setShadow(offset: .zero, blur: 0, color: nil)
                drawRounded(ctx, rectTop: CGRect(x: pill.minX + 20, y: pill.minY + 26, width: 34, height: 6), radius: 3, fill: cGold)
                let eq = NSMutableAttributedString()
                eq.append(makeAttr("D1 Avg Trend  ·  ", font: sansDemi(22), color: cOffWhite))
                eq.append(makeAttr("y = 0.25x + 0.95", font: sansBold(22), color: hexNS(0xF5C542)))
                eq.append(makeAttr("  ·  R² = 0.20", font: sansMed(21), color: cSlateTxt))
                drawText(ctx, attr: eq, x: pill.minX + 68, yTop: pill.minY + 13, w: 604, h: 36)
                ctx.restoreGState()

                // Sleek floating slope takeaway badge in upper-right clear space
                if t >= bS2c.start - 0.15 {
                    let sIn = easeOutCubic(norm(t, bS2c.start - 0.15, bS2c.start + 0.45))
                    let sSlide = CGFloat((1.0 - sIn) * 16.0)
                    let box = CGRect(x: 496, y: 468 + sSlide, width: 496, height: 108)
                    ctx.saveGState()
                    ctx.setAlpha(CGFloat(sIn * aOut))
                    ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 18, color: hexCG(0x000000, alpha: 0.45))
                    drawRounded(ctx, rectTop: box, radius: 18, fill: hexCG(0x0E1628, alpha: 0.92), stroke: cGold.copy(alpha: 0.72), lineWidth: 2.0)
                    ctx.setShadow(offset: .zero, blur: 0, color: nil)
                    drawCenteredInRect(ctx, attr: makeAttr("SLOPE  =  0.25", font: serifBold(32), color: hexNS(0xF5C542), align: .center, kern: 1.0), rectTop: CGRect(x: box.minX, y: box.minY + 8, width: box.width, height: 48))
                    drawCenteredInRect(ctx, attr: makeAttr("≈ 4.0 missed serves per 1 extra ace", font: sansMed(22), color: cOffWhite, align: .center), rectTop: CGRect(x: box.minX, y: box.minY + 54, width: box.width, height: 42))
                    ctx.restoreGState()
                }
            }

            // 8. Scene 3 Luxury Leaderboard Card (replaces header smoothly during zoom)
            if t >= bS3Neb.start - 0.25 && t < s4.scene_start + 0.35 {
                let cOut = 1.0 - easeInOutCubic(norm(t, s4.scene_start - 0.15, s4.scene_start + 0.35))
                let rows: [(Double, String, String, Double, NSColor, CGColor)] = [
                    (bS3Neb.start, "Nebraska", "#1 Seed", -0.12, hexNS(0x34D399), cEmerald),
                    (bS3Psu.start, "Penn St.", "#25", -0.26, hexNS(0x38BDF8), cSapphire),
                    (bS3TamuA.start + 0.1, "Texas A&M", "2025 Champ", -0.31, hexNS(0xC084FC), cAmethyst),
                ]
                var count = 0
                for r in rows { if t >= r.0 - 0.18 { count += 1 } }
                let rowH: CGFloat = 68
                let headerH: CGFloat = 46
                let pad: CGFloat = 14
                let cardW: CGFloat = 820
                let cardH = headerH + CGFloat(max(1, count)) * rowH + pad
                let cardX = (CGFloat(outW) - cardW) / 2.0
                let cardY: CGFloat = 96
                let cardRect = CGRect(x: cardX, y: cardY, width: cardW, height: cardH)

                ctx.saveGState()
                ctx.setAlpha(CGFloat(cOut))
                ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 24, color: hexCG(0x000000, alpha: 0.55))
                drawRounded(ctx, rectTop: cardRect, radius: 22, fill: hexCG(0x0C1425, alpha: 0.92), stroke: cGlassLine, lineWidth: 1.8)
                ctx.setShadow(offset: .zero, blur: 0, color: nil)

                let hdr = makeAttr("ACES PER SET VS. D1 CURVE", font: sansDemi(16), color: cSlateTxt, kern: 2.4)
                drawText(ctx, attr: hdr, x: cardX + 28, yTop: cardY + 13, w: cardW - 56, h: 32)
                // Thin divider under card title
                ctx.setFillColor(hexCG(0x94A3B8, alpha: 0.16))
                ctx.fill(CGRect(x: cardX + 24, y: cgY(cardY + headerH, height: 1.2), width: cardW - 48, height: 1.2))

                for (i, r) in rows.enumerated() {
                    let ru = easeOutCubic(norm(t, r.0 - 0.15, r.0 + 0.40))
                    if ru <= 0.01 { continue }
                    let ry = cardY + headerH + CGFloat(i) * rowH + 6
                    let rSlide = CGFloat((1.0 - ru) * 14.0)
                    ctx.saveGState()
                    ctx.setAlpha(CGFloat(ru * cOut))

                    // Jewel indicator dot
                    let dyCG = cgY(ry + 28 + rSlide)
                    ctx.setFillColor(r.5)
                    ctx.addEllipse(in: CGRect(x: cardX + 28, y: dyCG - 8, width: 16, height: 16))
                    ctx.fillPath()

                    let nm = NSMutableAttributedString()
                    nm.append(makeAttr(r.1 + "  ", font: sansBold(26), color: cOffWhite))
                    nm.append(makeAttr(r.2, font: sansMed(20), color: cSlateTxt))
                    drawText(ctx, attr: nm, x: cardX + 58, yTop: ry + 11 + rSlide, w: 340, h: 38)

                    // Animated micro-bar residual meter
                    let maxBarW: CGFloat = 200
                    let barW = maxBarW * CGFloat(abs(r.3) / 0.36) * CGFloat(ru)
                    let trackTop = CGRect(x: cardX + 438, y: ry + 24 + rSlide, width: maxBarW, height: 8)
                    drawRounded(ctx, rectTop: trackTop, radius: 4, fill: hexCG(0x334155, alpha: 0.55))
                    let fillTop = CGRect(x: trackTop.maxX - barW, y: trackTop.minY, width: max(4, barW), height: 8)
                    drawRounded(ctx, rectTop: fillTop, radius: 4, fill: r.5)

                    let valAttr = makeAttr(String(format: "−%.2f", abs(r.3)), font: serifBold(29), color: r.4, align: .right)
                    drawText(ctx, attr: valAttr, x: cardX + cardW - 148, yTop: ry + 8 + rSlide, w: 120, h: 42)
                    ctx.restoreGState()
                }
                ctx.restoreGState()
            }

            // 9. Scene 4 Frosted Insight Cards (gentle dim behind chart so full D1 cloud breathes)
            if t >= s4.scene_start + 0.45 && t < s5.scene_start + 0.25 {
                let s4Out = 1.0 - easeInOutCubic(norm(t, s4.scene_end - 0.55, s5.scene_start + 0.2))
                let dimA = CGFloat(0.42 * easeInOutCubic(norm(t, s4.scene_start + 0.45, s4.scene_start + 1.25)) * s4Out)
                if dimA > 0.005 {
                    ctx.setFillColor(hexCG(0x080D18, alpha: dimA))
                    ctx.fill(CGRect(x: 0, y: 0, width: outW, height: outH))
                }

                let c1U = easeOutCubic(norm(t, bS4c.start - 0.15, bS4c.start + 0.55))
                let c2U = easeOutCubic(norm(t, bS4d.start - 0.15, bS4d.start + 0.55))

                if c1U > 0.01 {
                    let slide = CGFloat((1.0 - c1U) * 24.0)
                    let rect = CGRect(x: 96, y: 580 + slide, width: 888, height: 152)
                    ctx.saveGState()
                    ctx.setAlpha(CGFloat(c1U * s4Out))
                    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 26, color: hexCG(0x000000, alpha: 0.55))
                    drawRounded(ctx, rectTop: rect, radius: 24, fill: hexCG(0x0D1526, alpha: 0.93), stroke: cSapphire.copy(alpha: 0.65), lineWidth: 2.0)
                    ctx.setShadow(offset: .zero, blur: 0, color: nil)
                    drawRounded(ctx, rectTop: CGRect(x: rect.minX + 26, y: rect.minY + 30, width: 6, height: 92), radius: 3, fill: cSapphire)
                    drawText(ctx, attr: makeAttr("01  ·  OPPONENT QUALITY", font: sansDemi(18), color: hexNS(0x38BDF8), kern: 2.2), x: rect.minX + 54, yTop: rect.minY + 25, w: 790, h: 34)
                    drawText(ctx, attr: makeAttr("Tougher Passers", font: serifBold(42), color: cOffWhite), x: rect.minX + 54, yTop: rect.minY + 53, w: 790, h: 60)
                    drawText(ctx, attr: makeAttr("Top programs face elite serve-receive units every match", font: sansReg(22), color: hexNS(0xCBD5E1)), x: rect.minX + 54, yTop: rect.minY + 105, w: 790, h: 38)
                    ctx.restoreGState()
                }
                if c2U > 0.01 {
                    let slide = CGFloat((1.0 - c2U) * 24.0)
                    let rect = CGRect(x: 96, y: 766 + slide, width: 888, height: 152)
                    ctx.saveGState()
                    ctx.setAlpha(CGFloat(c2U * s4Out))
                    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 26, color: hexCG(0x000000, alpha: 0.55))
                    drawRounded(ctx, rectTop: rect, radius: 24, fill: hexCG(0x0D1526, alpha: 0.93), stroke: cGold.copy(alpha: 0.65), lineWidth: 2.0)
                    ctx.setShadow(offset: .zero, blur: 0, color: nil)
                    drawRounded(ctx, rectTop: CGRect(x: rect.minX + 26, y: rect.minY + 30, width: 6, height: 92), radius: 3, fill: cGold)
                    drawText(ctx, attr: makeAttr("02  ·  STRATEGIC GOAL", font: sansDemi(18), color: hexNS(0xF5C542), kern: 2.2), x: rect.minX + 54, yTop: rect.minY + 25, w: 790, h: 34)
                    drawText(ctx, attr: makeAttr("Out-of-System Pressure", font: serifBold(40), color: cOffWhite), x: rect.minX + 54, yTop: rect.minY + 53, w: 790, h: 60)
                    drawText(ctx, attr: makeAttr("Disrupt opponents so the block & defense take over", font: sansReg(22), color: hexNS(0xCBD5E1)), x: rect.minX + 54, yTop: rect.minY + 105, w: 790, h: 38)
                    ctx.restoreGState()
                }
            }

            // 10. Scene 5 Luxury Call-to-Action Card (upper open plot zone — zero dot overlap!)
            if t >= s5.scene_start + 0.1 {
                let aIn = easeOutCubic(norm(t, s5.scene_start + 0.2, s5.scene_start + 0.85))
                let slide = CGFloat((1.0 - aIn) * 20.0)
                let bounce = CGFloat(sin((t - bS5b.start) * 4.6) * 5.0)
                let box = CGRect(x: 150, y: 472 + slide, width: 780, height: 136)
                ctx.saveGState()
                ctx.setAlpha(CGFloat(aIn))
                ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 24, color: cGold.copy(alpha: 0.22)!)
                drawRounded(ctx, rectTop: box, radius: 24, fill: hexCG(0x0D1526, alpha: 0.93), stroke: cGold.copy(alpha: 0.78), lineWidth: 2.2)
                ctx.setShadow(offset: .zero, blur: 0, color: nil)
                drawCenteredInRect(ctx, attr: makeAttr("Comment your team", font: serifBold(40), color: cOffWhite, align: .center), rectTop: CGRect(x: box.minX, y: box.minY + 12, width: box.width - 44, height: 58))
                drawCenteredInRect(ctx, attr: makeAttr("Next: aggressive serving vs. opponent hitting %", font: sansMed(22), color: hexNS(0xCBD5E1), align: .center), rectTop: CGRect(x: box.minX, y: box.minY + 72, width: box.width - 44, height: 42))

                // Delicate animated gold chevron
                let ax: CGFloat = box.maxX - 58
                let ayCG = cgY(box.minY + 68 + bounce)
                ctx.setStrokeColor(cGold)
                ctx.setLineWidth(4.0)
                ctx.setLineCap(.round)
                ctx.setLineJoin(.round)
                ctx.move(to: CGPoint(x: ax - 12, y: ayCG + 6))
                ctx.addLine(to: CGPoint(x: ax, y: ayCG - 6))
                ctx.addLine(to: CGPoint(x: ax + 12, y: ayCG + 6))
                ctx.strokePath()
                ctx.restoreGState()
            }

            // 11. Sleek Translucent Dynamic Captions (lower third above IG/TikTok UI)
            for sc in timeline.scenes {
                for ch in sc.captions {
                    if t >= ch.start && t < ch.end + 0.08 {
                        let cIn = easeOutCubic(norm(t, ch.start, ch.start + 0.16))
                        let cOut = 1.0 - easeOutCubic(norm(t, ch.end - 0.04, ch.end + 0.08))
                        let alpha = CGFloat(min(cIn, cOut))
                        let lift = CGFloat((1.0 - cIn) * 8.0)

                        let attr = buildLuxuryCaption(ch.text, fontSize: 38)
                        let sz = measureText(attr, maxWidth: 850)
                        let pillW = min(930, max(250, ceil(sz.width) + 56))
                        let pillH = max(72, ceil(sz.height) + 30)
                        let pillTop = CGRect(x: (CGFloat(outW) - pillW) / 2.0, y: 1515 - pillH / 2.0 + lift, width: pillW, height: pillH)

                        ctx.saveGState()
                        ctx.setAlpha(alpha)
                        ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 18, color: hexCG(0x000000, alpha: 0.45))
                        drawRounded(ctx, rectTop: pillTop, radius: 18, fill: hexCG(0x0C1324, alpha: 0.86), stroke: hexCG(0xE2E8F0, alpha: 0.14), lineWidth: 1.4)
                        ctx.setShadow(offset: .zero, blur: 0, color: nil)
                        drawCenteredInRect(ctx, attr: attr, rectTop: pillTop, yNudge: -1)
                        ctx.restoreGState()
                        break
                    }
                }
            }

            // 12. Subtle Editorial Footer & Ultra-Thin Progress Bar
            let footer = makeAttr("Source: 2025 NCAA D1 Women's Volleyball Team Stats (N = 348)", font: sansReg(19), color: hexNS(0x64748B), align: .center, kern: 0.4)
            drawText(ctx, attr: footer, x: 80, yTop: 1812, w: 920, h: 30)

            let prog = CGFloat(clamp(t / totalDur, 0.0, 1.0))
            ctx.setFillColor(hexCG(0x334155, alpha: 0.35))
            ctx.fill(CGRect(x: 0, y: CGFloat(outH - 4), width: CGFloat(outW), height: 4))
            ctx.setFillColor(cGold)
            ctx.fill(CGRect(x: 0, y: CGFloat(outH - 4), width: CGFloat(outW) * prog, height: 4))
        }

        let pts = CMTime(value: Int64(frameIdx), timescale: fps)
        adaptor.append(pb, withPresentationTime: pts)
        if frameIdx % 180 == 0 {
            print("  frame \(frameIdx)/\(totalFrames) (\(String(format: "%.1f", t))s)")
        }
    }

    input.markAsFinished()
    let sem = DispatchSemaphore(value: 0)
    writer.finishWriting { sem.signal() }
    sem.wait()
    if writer.status != .completed {
        fatalError("Video writer failed: \(String(describing: writer.error))")
    }

    // Mux video + audio to H.264/AAC MP4
    let comp = AVMutableComposition()
    let vAsset = AVURLAsset(url: URL(fileURLWithPath: tmpVideoPath))
    let aAsset = AVURLAsset(url: URL(fileURLWithPath: audioPath))
    let loadSem = DispatchSemaphore(value: 0)
    var vTracks: [AVAssetTrack] = []
    var aTracks: [AVAssetTrack] = []
    var vDur: CMTime = .zero
    var aDur: CMTime = .zero
    Task {
        vTracks = try await vAsset.loadTracks(withMediaType: .video)
        aTracks = try await aAsset.loadTracks(withMediaType: .audio)
        vDur = try await vAsset.load(.duration)
        aDur = try await aAsset.load(.duration)
        loadSem.signal()
    }
    loadSem.wait()

    let finalDur = CMTimeMinimum(vDur, aDur)
    let vComp = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
    try! vComp.insertTimeRange(CMTimeRange(start: .zero, duration: finalDur), of: vTracks[0], at: .zero)
    let aComp = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
    try! aComp.insertTimeRange(CMTimeRange(start: .zero, duration: finalDur), of: aTracks[0], at: .zero)

    let exporter = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality)!
    exporter.outputURL = URL(fileURLWithPath: outputPath)
    exporter.outputFileType = .mp4
    exporter.shouldOptimizeForNetworkUse = true
    let expSem = DispatchSemaphore(value: 0)
    exporter.exportAsynchronously { expSem.signal() }
    expSem.wait()
    if exporter.status != .completed {
        fatalError("MP4 export failed: \(String(describing: exporter.error))")
    }
    try? fm.removeItem(atPath: tmpVideoPath)
    print("DONE -> \(outputPath) (\(String(format: "%.2f", CMTimeGetSeconds(finalDur)))s)")
}

main()
