import Foundation
import AVFoundation
import CoreGraphics
import CoreText
import ImageIO
import AppKit

// MARK: - Models

struct CaptionChunk: Decodable {
    let text: String
    let start: Double
    let end: Double
}

struct SceneInfo: Decodable {
    let id: String
    let label: String
    let vo_text: String
    let scene_start: Double
    let vo_start: Double
    let vo_end: Double
    let scene_end: Double
    let captions: [CaptionChunk]
}

struct Timeline: Decodable {
    let total_duration: Double
    let sample_rate: Int
    let has_vo: Bool
    let voice: String?
    let scenes: [SceneInfo]
}

// MARK: - Color & Easing Helpers

func hexColor(_ hex: UInt32, alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return CGColor(red: r, green: g, blue: b, alpha: alpha)
}

func nsHexColor(_ hex: UInt32, alpha: CGFloat = 1.0) -> NSColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return NSColor(red: r, green: g, blue: b, alpha: alpha)
}

let cBg      = hexColor(0x0F172A)
let cWhite   = hexColor(0xFFFFFF)
let cSlate   = hexColor(0xCBD5E1)
let cDarkBg  = hexColor(0x0B1222, alpha: 0.88)
let cYellow  = hexColor(0xFACC15)
let cGreen   = hexColor(0x22C55E)
let cSky     = hexColor(0x38BDF8)
let cPurple  = hexColor(0xA855F7)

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

@inline(__always) func lerp(_ a: Double, _ b: Double, _ u: Double) -> Double {
    return a + (b - a) * u
}

// MARK: - Font & Text Helpers

func boldFont(_ size: CGFloat) -> NSFont {
    if let f = NSFont(name: "HelveticaNeue-CondensedBlack", size: size) { return f }
    if let f = NSFont(name: "HelveticaNeue-Bold", size: size) { return f }
    return NSFont.boldSystemFont(ofSize: size)
}

func uiBoldFont(_ size: CGFloat) -> NSFont {
    if let f = NSFont(name: "HelveticaNeue-Bold", size: size) { return f }
    return NSFont.boldSystemFont(ofSize: size)
}

func uiMediumFont(_ size: CGFloat) -> NSFont {
    if let f = NSFont(name: "HelveticaNeue-Medium", size: size) { return f }
    return NSFont.systemFont(ofSize: size, weight: .medium)
}

func drawRoundedRect(_ ctx: CGContext, rect: CGRect, radius: CGFloat, fill: CGColor?, stroke: CGColor? = nil, lineWidth: CGFloat = 0) {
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

/// Convert top-left screen coords (1080x1920) to CoreGraphics bottom-left coords.
@inline(__always) func cgY(_ yTop: CGFloat, height: CGFloat, canvasH: CGFloat = 1920.0) -> CGFloat {
    return canvasH - yTop - height
}

func drawCenteredText(_ ctx: CGContext, attr: NSAttributedString, centerX: CGFloat, centerYTop: CGFloat, maxWidth: CGFloat = 960, alpha: CGFloat = 1.0) {
    let framesetter = CTFramesetterCreateWithAttributedString(attr)
    let suggested = CTFramesetterSuggestFrameSizeWithConstraints(framesetter, CFRange(location: 0, length: attr.length), nil, CGSize(width: maxWidth, height: 600), nil)
    let w = ceil(suggested.width) + 4
    let h = ceil(suggested.height) + 4
    let rect = CGRect(x: centerX - w / 2.0, y: cgY(centerYTop - h / 2.0, height: h), width: w, height: h)
    let path = CGPath(rect: rect, transform: nil)
    let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: attr.length), path, nil)
    ctx.saveGState()
    ctx.setAlpha(alpha)
    CTFrameDraw(frame, ctx)
    ctx.restoreGState()
}

func makeAttributed(_ text: String, font: NSFont, color: NSColor, align: NSTextAlignment = .center, kern: CGFloat = 0.0) -> NSMutableAttributedString {
    let pStyle = NSMutableParagraphStyle()
    pStyle.alignment = align
    pStyle.lineSpacing = 4
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(red: 0, green: 0, blue: 0, alpha: 0.72)
    shadow.shadowBlurRadius = 10
    shadow.shadowOffset = NSSize(width: 0, height: -2)
    return NSMutableAttributedString(string: text, attributes: [
        .font: font,
        .foregroundColor: color,
        .paragraphStyle: pStyle,
        .kern: kern,
        .shadow: shadow
    ])
}

func keywordHighlightColor(for rawWord: String) -> NSColor? {
    let cleaned = rawWord.lowercased().trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.symbols))
    switch cleaned {
    case "0.25", "four", "curve", "yellow", "slope", "one", "extra", "ace", "out-of-system":
        return nsHexColor(0xFACC15)
    case "nebraska", "0.12":
        return nsHexColor(0x22C55E)
    case "penn", "state", "0.26":
        return nsHexColor(0x38BDF8)
    case "texas", "0.31", "worst", "champions", "farthest":
        return nsHexColor(0xA855F7)
    default:
        return nil
    }
}

func buildCaptionAttributed(_ phrase: String, fontSize: CGFloat = 52) -> NSMutableAttributedString {
    let font = uiBoldFont(fontSize)
    let pStyle = NSMutableParagraphStyle()
    pStyle.alignment = .center
    pStyle.lineSpacing = 4
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(red: 0, green: 0, blue: 0, alpha: 0.85)
    shadow.shadowBlurRadius = 12
    shadow.shadowOffset = NSSize(width: 0, height: -2)

    let out = NSMutableAttributedString()
    let words = phrase.split(separator: " ").map(String.init)
    for (idx, w) in words.enumerated() {
        var col = keywordHighlightColor(for: w) ?? NSColor.white
        // Highlight "A and M" right after "Texas" in purple
        if idx > 0 && words[idx - 1].lowercased().contains("texas") && w == "A" { col = nsHexColor(0xA855F7) }
        if idx > 1 && words[idx - 2].lowercased().contains("texas") && (w == "and" || w == "M") { col = nsHexColor(0xA855F7) }
        if idx > 2 && words[idx - 3].lowercased().contains("texas") && w.hasPrefix("M") { col = nsHexColor(0xA855F7) }
        let piece = idx < words.count - 1 ? "\(w) " : w
        out.append(NSAttributedString(string: piece, attributes: [
            .font: font,
            .foregroundColor: col,
            .paragraphStyle: pStyle,
            .shadow: shadow
        ]))
    }
    return out
}

// MARK: - Chart Coordinates (in source 1200x2134 top-left px)

struct Camera {
    var cx: Double
    var cy: Double
    var zoom: Double
}

let srcW: Double = 1200.0
let srcH: Double = 2134.0
let outW: Int = 1080
let outH: Int = 1920
let fps: Int32 = 30

let lineStart = (x: 218.0, y: 1569.0)
let lineEnd   = (x: 1065.0, y: 812.0)
let legendBox = (x0: 191.0, y0: 438.0, x1: 791.0, y1: 515.0)

let dotNebraska = (x: 489.0, y: 1445.0, resTopY: 1332.0, color: cGreen)
let dotPennSt   = (x: 723.0, y: 1368.0, resTopY: 1122.0, color: cSky)
let dotTAMU     = (x: 707.0, y: 1436.0, resTopY: 1134.0, color: cPurple)

func srcToScreen(_ sx: Double, _ sy: Double, cam: Camera) -> CGPoint {
    // Base scale fits entire 1200x2134 image into 1080x1920 preserving aspect
    let baseScale = min(Double(outW) / srcW, Double(outH) / srcH)
    let scale = baseScale * cam.zoom
    let dx = (sx - cam.cx) * scale + Double(outW) / 2.0
    let dyTop = (sy - cam.cy) * scale + Double(outH) / 2.0
    return CGPoint(x: dx, y: Double(outH) - dyTop)
}

func drawPulseDot(_ ctx: CGContext, sx: Double, sy: Double, resTopY: Double, color: CGColor, cam: Camera, localT: Double, stayGlow: Double) {
    if localT < 0 { return }
    let baseScale = min(Double(outW) / srcW, Double(outH) / srcH)
    let scale = baseScale * cam.zoom
    let pDot = srcToScreen(sx, sy, cam: cam)
    let pTop = srcToScreen(sx, resTopY, cam: cam)

    // Animated residual trace from curve down to dot
    let traceU = easeOutCubic(norm(localT, 0.0, 0.45))
    let pCurY = pTop.y + (pDot.y - pTop.y) * CGFloat(traceU)
    ctx.saveGState()
    let glowAlpha = CGFloat(0.28 + 0.35 * max(0.0, 1.0 - localT / 1.4)) * CGFloat(stayGlow)
    ctx.setStrokeColor(color.copy(alpha: glowAlpha)!)
    ctx.setLineWidth(CGFloat(14.0 * cam.zoom / 1.9))
    ctx.setLineCap(.round)
    ctx.move(to: pTop)
    ctx.addLine(to: CGPoint(x: pDot.x, y: pCurY))
    ctx.strokePath()

    ctx.setStrokeColor(color.copy(alpha: CGFloat(0.95 * stayGlow))!)
    ctx.setLineWidth(CGFloat(5.0 * cam.zoom / 1.9))
    ctx.setLineDash(phase: 0, lengths: [10, 8])
    ctx.move(to: pTop)
    ctx.addLine(to: CGPoint(x: pDot.x, y: pCurY))
    ctx.strokePath()
    ctx.restoreGState()

    // Radial soft halo behind dot
    let pulse = 0.5 + 0.5 * sin(localT * 5.2)
    let haloR = CGFloat((46.0 + 18.0 * pulse) * scale)
    ctx.saveGState()
    let colorspace = CGColorSpaceCreateDeviceRGB()
    let grads = [color.copy(alpha: CGFloat(0.55 * stayGlow))!, color.copy(alpha: 0.0)!] as CFArray
    if let g = CGGradient(colorsSpace: colorspace, colors: grads, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(g, startCenter: pDot, startRadius: 0, endCenter: pDot, endRadius: haloR, options: [])
    }
    ctx.restoreGState()

    // Two expanding sonar rings
    for ringIdx in 0..<2 {
        let rt = localT - Double(ringIdx) * 0.32
        if rt > 0 && rt < 1.35 {
            let u = easeOutCubic(rt / 1.35)
            let rad = CGFloat((17.0 + 52.0 * u) * scale)
            let alpha = CGFloat((1.0 - u) * 0.92 * stayGlow)
            ctx.saveGState()
            ctx.setStrokeColor(color.copy(alpha: alpha)!)
            ctx.setLineWidth(CGFloat(4.5 * (1.0 - 0.5 * u)))
            ctx.addEllipse(in: CGRect(x: pDot.x - rad, y: pDot.y - rad, width: rad * 2, height: rad * 2))
            ctx.strokePath()
            ctx.restoreGState()
        }
    }

    // Bright ring highlight hugging the dot border
    let ringR = CGFloat(20.5 * scale)
    ctx.saveGState()
    ctx.setStrokeColor(cWhite.copy(alpha: CGFloat(0.85 * stayGlow))!)
    ctx.setLineWidth(3.5)
    ctx.addEllipse(in: CGRect(x: pDot.x - ringR, y: pDot.y - ringR, width: ringR * 2, height: ringR * 2))
    ctx.strokePath()
    ctx.restoreGState()
}

func drawTrendSweep(_ ctx: CGContext, cam: Camera, progress: Double, intensity: Double) {
    if intensity <= 0.01 { return }
    let p0 = srcToScreen(lineStart.x, lineStart.y, cam: cam)
    let p1 = srcToScreen(lineEnd.x, lineEnd.y, cam: cam)
    let dx = p1.x - p0.x
    let dy = p1.y - p0.y

    ctx.saveGState()
    // Warm glow along whole line so far
    let sweepEnd = CGPoint(x: p0.x + dx * CGFloat(progress), y: p0.y + dy * CGFloat(progress))
    ctx.setLineCap(.round)
    ctx.setStrokeColor(cYellow.copy(alpha: CGFloat(0.28 * intensity))!)
    ctx.setLineWidth(26)
    ctx.move(to: p0)
    ctx.addLine(to: sweepEnd)
    ctx.strokePath()

    ctx.setStrokeColor(cYellow.copy(alpha: CGFloat(0.85 * intensity))!)
    ctx.setLineWidth(7)
    ctx.move(to: p0)
    ctx.addLine(to: sweepEnd)
    ctx.strokePath()

    // Traveling bright spark head
    if progress > 0.01 && progress < 0.99 {
        let cs = CGColorSpaceCreateDeviceRGB()
        let cols = [hexColor(0xFFFFFF, alpha: 0.95), cYellow.copy(alpha: 0.55)!, cYellow.copy(alpha: 0.0)!] as CFArray
        if let g = CGGradient(colorsSpace: cs, colors: cols, locations: [0.0, 0.35, 1.0]) {
            ctx.drawRadialGradient(g, startCenter: sweepEnd, startRadius: 0, endCenter: sweepEnd, endRadius: 56, options: [])
        }
    }
    ctx.restoreGState()
}

func loadCGImage(path: String) -> CGImage {
    let url = URL(fileURLWithPath: path)
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        fatalError("Failed to load image: \(path)")
    }
    return img
}

func pixelBufferFromImageDrawing(pool: CVPixelBufferPool, draw: (CGContext) -> Void) -> CVPixelBuffer {
    var maybeBuf: CVPixelBuffer?
    let status = CVPixelBufferPoolCreatePixelBuffer(nil, pool, &maybeBuf)
    guard status == kCVReturnSuccess, let pb = maybeBuf else {
        fatalError("Failed to create CVPixelBuffer: \(status)")
    }
    CVPixelBufferLockBaseAddress(pb, [])
    let base = CVPixelBufferGetBaseAddress(pb)!
    let bpr = CVPixelBufferGetBytesPerRow(pb)
    let cs = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    let ctx = CGContext(data: base, width: outW, height: outH, bitsPerComponent: 8, bytesPerRow: bpr, space: cs, bitmapInfo: bitmapInfo)!
    ctx.interpolationQuality = .high
    draw(ctx)
    CVPixelBufferUnlockBaseAddress(pb, [])
    return pb
}

// MARK: - Main Render Pipeline

func main() {
    let args = CommandLine.arguments
    if args.count < 5 {
        fputs("Usage: render_reel <chart.png> <timeline.json> <master_mix.wav> <output.mp4>\n", stderr)
        exit(1)
    }
    let chartPath = args[1]
    let timelinePath = args[2]
    let audioPath = args[3]
    let outputPath = args[4]

    let chartImg = loadCGImage(path: chartPath)
    let tlData = try! Data(contentsOf: URL(fileURLWithPath: timelinePath))
    let timeline = try! JSONDecoder().decode(Timeline.self, from: tlData)

    var byId: [String: SceneInfo] = [:]
    for s in timeline.scenes { byId[s.id] = s }

    let s1 = byId["scene1_hook"]!
    let s2 = byId["scene2_baseline"]!
    let s3i = byId["scene3_twist_intro"]!
    let s3n = byId["scene3_nebraska"]!
    let s3p = byId["scene3_pennst"]!
    let s3t = byId["scene3_tamu"]!
    let s4 = byId["scene4_insight"]!
    let s5 = byId["scene5_cta"]!

    let totalDur = timeline.total_duration
    let totalFrames = Int(ceil(totalDur * Double(fps)))

    let tmpVideoPath = outputPath + ".silent.mov"
    let fm = FileManager.default
    try? fm.removeItem(atPath: tmpVideoPath)
    try? fm.removeItem(atPath: outputPath)

    // Set up AVAssetWriter for H.264 High Profile
    let writer = try! AVAssetWriter(outputURL: URL(fileURLWithPath: tmpVideoPath), fileType: .mov)
    let videoSettings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: outW,
        AVVideoHeightKey: outH,
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 4_500_000,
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

    let slopeCueT = s2.vo_start + (s2.vo_end - s2.vo_start) * 0.48
    let baseScale = min(Double(outW) / srcW, Double(outH) / srcH)

    // Camera timeline function
    func cameraAt(_ t: Double) -> Camera {
        let fullCenter = Camera(cx: srcW / 2.0, cy: srcH / 2.0, zoom: 1.0)
        if t < s2.scene_start {
            let u = easeInOutCubic(norm(t, s1.scene_start, s1.scene_end))
            return Camera(cx: 600, cy: lerp(1067, 1080, u), zoom: lerp(1.00, 1.04, u))
        } else if t < s3i.scene_start {
            // Gentle pan along the yellow trendline left -> right without cropping title awkwardly
            let p1 = easeInOutCubic(norm(t, s2.scene_start, s2.scene_start + 1.6))
            let p2 = easeInOutCubic(norm(t, s2.scene_start + 1.6, s2.scene_end - 1.2))
            let p3 = easeInOutCubic(norm(t, s2.scene_end - 1.2, s2.scene_end))
            var cx = lerp(600, 560, p1)
            var cy = lerp(1080, 1110, p1)
            var z  = lerp(1.04, 1.08, p1)
            if t >= s2.scene_start + 1.6 {
                cx = lerp(560, 625, p2)
                cy = lerp(1110, 1055, p2)
                z  = lerp(1.08, 1.08, p2)
            }
            if t >= s2.scene_end - 1.2 {
                cx = lerp(625, 600, p3)
                cy = lerp(1055, 1067, p3)
                z  = lerp(1.08, 1.03, p3)
            }
            return Camera(cx: cx, cy: cy, zoom: z)
        } else if t < s3n.scene_start {
            // Smooth zoom into highlighted cluster (wide enough so all 3 team labels stay in frame)
            let u = easeInOutCubic(norm(t, s3i.scene_start, s3i.scene_end))
            return Camera(cx: lerp(600, 545, u), cy: lerp(1067, 1345, u), zoom: lerp(1.03, 1.54, u))
        } else if t < s3p.scene_start {
            // Gentle nudge left toward Nebraska while keeping cluster visible
            let u = easeInOutCubic(norm(t, s3n.scene_start, s3n.scene_start + 0.7))
            return Camera(cx: lerp(545, 530, u), cy: lerp(1345, 1358, u), zoom: lerp(1.54, 1.56, u))
        } else if t < s3t.scene_start {
            // Gentle slide toward Penn St. (all 3 dots remain visible)
            let u = easeInOutCubic(norm(t, s3p.scene_start, s3p.scene_start + 0.65))
            return Camera(cx: lerp(530, 595, u), cy: lerp(1358, 1320, u), zoom: lerp(1.56, 1.60, u))
        } else if t < s4.scene_start {
            // Subtle push-in on Texas A&M (longest residual)
            let u = easeInOutCubic(norm(t, s3t.scene_start, s3t.scene_start + 0.75))
            let hold = easeInOutCubic(norm(t, s3t.scene_start + 0.75, s3t.scene_end))
            let z = lerp(1.60, 1.64, u) + 0.04 * hold
            return Camera(cx: lerp(595, 585, u), cy: lerp(1320, 1335, u), zoom: z)
        } else if t < s5.scene_start {
            // Smooth zoom-out back to full D1 cloud
            let u = easeInOutCubic(norm(t, s4.scene_start, s4.scene_start + 1.05))
            return Camera(cx: lerp(585, 600, u), cy: lerp(1335, 1067, u), zoom: lerp(1.68, 1.00, u))
        } else {
            // Subtle breathing hold on full chart
            let u = easeInOutCubic(norm(t, s5.scene_start, s5.scene_end))
            let breath = sin(u * .pi)
            return Camera(cx: fullCenter.cx, cy: fullCenter.cy, zoom: 1.00 + 0.025 * breath)
        }
    }

    print("Rendering \(totalFrames) frames (\(String(format: "%.2f", totalDur))s @ \(fps)fps, \(outW)x\(outH))...")

    for frameIdx in 0..<totalFrames {
        while !input.isReadyForMoreMediaData {
            Thread.sleep(forTimeInterval: 0.004)
        }
        let t = Double(frameIdx) / Double(fps)
        let cam = cameraAt(t)

        let pb = pixelBufferFromImageDrawing(pool: adaptor.pixelBufferPool!) { ctx in
            // 1. Background canvas (#0F172A)
            ctx.setFillColor(cBg)
            ctx.fill(CGRect(x: 0, y: 0, width: outW, height: outH))

            // 2. Transformed chart image
            let scale = baseScale * cam.zoom
            let drawW = CGFloat(srcW * scale)
            let drawH = CGFloat(srcH * scale)
            let drawX = CGFloat(Double(outW) / 2.0 - cam.cx * scale)
            let drawYTop = CGFloat(Double(outH) / 2.0 - cam.cy * scale)
            let chartRect = CGRect(x: drawX, y: cgY(drawYTop, height: drawH), width: drawW, height: drawH)
            ctx.draw(chartImg, in: chartRect)

            // 3. Very subtle dark vignette at bottom edge for caption readability (keep chart title bright!)
            let cs = CGColorSpaceCreateDeviceRGB()
            let botGradColors = [hexColor(0x0B1222, alpha: 0.44), hexColor(0x0B1222, alpha: 0.0)] as CFArray
            if let g = CGGradient(colorsSpace: cs, colors: botGradColors, locations: [0.0, 1.0]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: 540, y: 0), end: CGPoint(x: 540, y: 420), options: [])
            }

            // 4. Scene 2: Yellow trendline sweep & legend highlight
            if t >= s2.scene_start && t < s3i.scene_start {
                let sweepProg = easeInOutCubic(norm(t, slopeCueT - 0.35, slopeCueT + 1.05))
                let fadeOut = 1.0 - easeOutCubic(norm(t, s2.scene_end - 0.65, s2.scene_end))
                let sweepAlpha = t >= slopeCueT - 0.35 ? fadeOut : 0.0
                drawTrendSweep(ctx, cam: cam, progress: sweepProg, intensity: sweepAlpha)

                // Legend highlight box pulse
                let legIn = easeOutCubic(norm(t, slopeCueT - 0.5, slopeCueT - 0.1))
                let legOut = 1.0 - easeOutCubic(norm(t, slopeCueT + 1.5, slopeCueT + 2.0))
                let legAlpha = legIn * legOut
                if legAlpha > 0.01 {
                    let pA = srcToScreen(legendBox.x0 - 8, legendBox.y0 - 8, cam: cam)
                    let pB = srcToScreen(legendBox.x1 + 8, legendBox.y1 + 8, cam: cam)
                    let rect = CGRect(x: pA.x, y: pB.y, width: pB.x - pA.x, height: pA.y - pB.y)
                    ctx.saveGState()
                    ctx.setShadow(offset: .zero, blur: 18, color: cYellow.copy(alpha: CGFloat(0.65 * legAlpha))!)
                    drawRoundedRect(ctx, rect: rect, radius: 12, fill: nil, stroke: cYellow.copy(alpha: CGFloat(0.95 * legAlpha)), lineWidth: 4.5)
                    ctx.restoreGState()
                }
            }

            // 5. Scene 3: Pulsing team dots + residual traces
            if t >= s3n.scene_start && t < s4.scene_start + 0.45 {
                let endFade = 1.0 - easeInOutCubic(norm(t, s4.scene_start, s4.scene_start + 0.45))
                drawPulseDot(ctx, sx: dotNebraska.x, sy: dotNebraska.y, resTopY: dotNebraska.resTopY, color: dotNebraska.color, cam: cam, localT: t - s3n.vo_start, stayGlow: endFade)
                drawPulseDot(ctx, sx: dotPennSt.x, sy: dotPennSt.y, resTopY: dotPennSt.resTopY, color: dotPennSt.color, cam: cam, localT: t - s3p.vo_start, stayGlow: endFade)
                drawPulseDot(ctx, sx: dotTAMU.x, sy: dotTAMU.y, resTopY: dotTAMU.resTopY, color: dotTAMU.color, cam: cam, localT: t - s3t.vo_start, stayGlow: endFade)
            }

            // 6. Scene 4: Dim overlay behind takeaway callout so D1 cloud stays visible subtly
            if t >= s4.scene_start && t < s5.scene_start + 0.6 {
                let dimIn = easeInOutCubic(norm(t, s4.scene_start + 0.35, s4.scene_start + 1.0))
                let dimOut = 1.0 - easeInOutCubic(norm(t, s5.scene_start - 0.1, s5.scene_start + 0.6))
                let dimAlpha = 0.36 * dimIn * dimOut
                if dimAlpha > 0.005 {
                    ctx.setFillColor(hexColor(0x0F172A, alpha: CGFloat(dimAlpha)))
                    ctx.fill(CGRect(x: 0, y: 0, width: outW, height: outH))
                }
            }

            // 7. Scene-specific On-Screen Overlays

            // SCENE 1: "WORST SERVING RATIO?" with purple box behind WORST (placed in clean open band below chart subtitle)
            if t < s2.scene_start {
                let aIn = easeOutCubic(norm(t, 0.05, 0.38))
                let aOut = 1.0 - easeInOutCubic(norm(t, s1.scene_end - 0.32, s1.scene_end))
                let alpha = CGFloat(aIn * aOut)
                let slide = CGFloat((1.0 - aIn) * 26.0)

                let pillRect = CGRect(x: 112, y: cgY(282 + slide, height: 76), width: 856, height: 76)
                ctx.saveGState()
                ctx.setAlpha(alpha)
                drawRoundedRect(ctx, rect: pillRect, radius: 18, fill: hexColor(0x0B1222, alpha: 0.92), stroke: cPurple.copy(alpha: 0.78), lineWidth: 2.5)
                // Purple highlight box behind "WORST"
                let worstBox = CGRect(x: 138, y: cgY(293 + slide, height: 54), width: 204, height: 54)
                drawRoundedRect(ctx, rect: worstBox, radius: 12, fill: cPurple)
                drawCenteredText(ctx, attr: makeAttributed("WORST", font: boldFont(44), color: .white, kern: 1.2), centerX: 240, centerYTop: 325 + slide, maxWidth: 210)
                drawCenteredText(ctx, attr: makeAttributed("SERVING RATIO?", font: boldFont(44), color: .white, kern: 1.2), centerX: 642, centerYTop: 325 + slide, maxWidth: 590)
                ctx.restoreGState()
            }

            // SCENE 2: "Slope = 0.25" -> "≈ 4.0 Errors per 1 Ace"
            if t >= s2.scene_start + 0.35 && t < s3i.scene_start {
                let aIn = easeOutCubic(norm(t, s2.scene_start + 0.35, s2.scene_start + 0.75))
                let aOut = 1.0 - easeInOutCubic(norm(t, s2.scene_end - 0.35, s2.scene_end))
                let showArrow = easeOutCubic(norm(t, slopeCueT, slopeCueT + 0.45))
                let alpha = CGFloat(aIn * aOut)
                let slide = CGFloat((1.0 - aIn) * 20.0)

                let cardH: CGFloat = showArrow > 0.05 ? 116 : 68
                let cardW: CGFloat = 530
                let cardX: CGFloat = 468
                let cardYTop: CGFloat = 530 + slide
                ctx.saveGState()
                ctx.setAlpha(alpha)
                let rect = CGRect(x: cardX, y: cgY(cardYTop, height: cardH), width: cardW, height: cardH)
                drawRoundedRect(ctx, rect: rect, radius: 18, fill: hexColor(0x0B1222, alpha: 0.92), stroke: cYellow, lineWidth: 3.0)
                drawCenteredText(ctx, attr: makeAttributed("SLOPE = 0.25", font: boldFont(40), color: nsHexColor(0xFACC15), kern: 1.0), centerX: cardX + cardW / 2.0, centerYTop: cardYTop + 39, maxWidth: cardW - 24)
                if showArrow > 0.02 {
                    drawCenteredText(ctx, attr: makeAttributed("→  ≈ 4.0 Errors per 1 Ace", font: uiBoldFont(31), color: .white), centerX: cardX + cardW / 2.0, centerYTop: cardYTop + 86, maxWidth: cardW - 24, alpha: CGFloat(showArrow))
                }
                ctx.restoreGState()
            }

            // SCENE 3: Color-coded mini-list appearing line-by-line
            if t >= s3n.vo_start - 0.12 && t < s4.scene_start + 0.18 {
                let cardOut = 1.0 - easeInOutCubic(norm(t, s4.scene_start - 0.18, s4.scene_start + 0.18))
                let items: [(Double, String, String, NSColor, CGColor)] = [
                    (s3n.vo_start, "Nebraska (#1)", "-0.12", nsHexColor(0x22C55E), cGreen),
                    (s3p.vo_start, "Penn St. (#25)", "-0.26", nsHexColor(0x38BDF8), cSky),
                    (s3t.vo_start, "Texas A&M (Champ)", "-0.31", nsHexColor(0xA855F7), cPurple),
                ]
                var visibleCount = 0
                for it in items { if t >= it.0 - 0.10 { visibleCount += 1 } }
                let rowH: CGFloat = 68
                let pad: CGFloat = 18
                let cardH = CGFloat(visibleCount) * rowH + pad * 2
                let cardW: CGFloat = 680
                let cardX: CGFloat = (1080 - cardW) / 2.0
                let cardYTop: CGFloat = 148
                ctx.saveGState()
                ctx.setAlpha(CGFloat(cardOut))
                drawRoundedRect(ctx, rect: CGRect(x: cardX, y: cgY(cardYTop, height: cardH), width: cardW, height: cardH), radius: 22, fill: hexColor(0x0B1222, alpha: 0.91), stroke: hexColor(0x334155, alpha: 0.95), lineWidth: 2.5)
                for (i, it) in items.enumerated() {
                    let rowU = easeOutCubic(norm(t, it.0 - 0.10, it.0 + 0.25))
                    if rowU <= 0.01 { continue }
                    let ryTop = cardYTop + pad + CGFloat(i) * rowH + rowH / 2.0
                    let rSlide = CGFloat((1.0 - rowU) * 18.0)
                    ctx.saveGState()
                    ctx.setAlpha(CGFloat(rowU * cardOut))
                    // Color dot indicator
                    let dotC = CGPoint(x: cardX + 38, y: cgY(ryTop - 11 + rSlide, height: 22) + 11)
                    ctx.setFillColor(it.4)
                    ctx.addEllipse(in: CGRect(x: dotC.x - 11, y: dotC.y - 11, width: 22, height: 22))
                    ctx.fillPath()
                    // Left team label
                    let leftAttr = makeAttributed(it.1, font: uiBoldFont(34), color: .white, align: .left)
                    let leftRect = CGRect(x: cardX + 68, y: cgY(ryTop - 22 + rSlide, height: 46), width: 420, height: 46)
                    let lFrame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(leftAttr), CFRange(location: 0, length: leftAttr.length), CGPath(rect: leftRect, transform: nil), nil)
                    CTFrameDraw(lFrame, ctx)
                    // Right residual value
                    let rightAttr = makeAttributed(it.2, font: boldFont(38), color: it.3, align: .right, kern: 0.5)
                    let rightRect = CGRect(x: cardX + cardW - 180, y: cgY(ryTop - 24 + rSlide, height: 48), width: 150, height: 48)
                    let rFrame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(rightAttr), CFRange(location: 0, length: rightAttr.length), CGPath(rect: rightRect, transform: nil), nil)
                    CTFrameDraw(rFrame, ctx)
                    ctx.restoreGState()
                }
                ctx.restoreGState()
            }

            // SCENE 4: "TOUGHER PASSERS" + "OUT-OF-SYSTEM PRESSURE"
            if t >= s4.scene_start + 0.55 && t < s5.scene_start {
                let aOut = 1.0 - easeInOutCubic(norm(t, s4.scene_end - 0.35, s4.scene_end))
                let t1 = s4.vo_start + (s4.vo_end - s4.vo_start) * 0.28
                let t2 = s4.vo_start + (s4.vo_end - s4.vo_start) * 0.62
                let u1 = easeOutCubic(norm(t, t1 - 0.2, t1 + 0.25))
                let u2 = easeOutCubic(norm(t, t2 - 0.2, t2 + 0.25))

                if u1 > 0.01 {
                    let slide = CGFloat((1.0 - u1) * 26.0)
                    ctx.saveGState()
                    ctx.setAlpha(CGFloat(u1 * aOut))
                    let r1 = CGRect(x: 165, y: cgY(545 + slide, height: 92), width: 750, height: 92)
                    drawRoundedRect(ctx, rect: r1, radius: 22, fill: hexColor(0x0B1222, alpha: 0.92), stroke: cSky, lineWidth: 3.5)
                    drawCenteredText(ctx, attr: makeAttributed("TOUGHER PASSERS", font: boldFont(52), color: nsHexColor(0x38BDF8), kern: 1.5), centerX: 540, centerYTop: 597 + slide, maxWidth: 720)
                    ctx.restoreGState()
                }
                if u2 > 0.01 {
                    let slide = CGFloat((1.0 - u2) * 26.0)
                    ctx.saveGState()
                    ctx.setAlpha(CGFloat(u2 * aOut))
                    let r2 = CGRect(x: 100, y: cgY(662 + slide, height: 92), width: 880, height: 92)
                    drawRoundedRect(ctx, rect: r2, radius: 22, fill: hexColor(0x0B1222, alpha: 0.92), stroke: cYellow, lineWidth: 3.5)
                    drawCenteredText(ctx, attr: makeAttributed("OUT-OF-SYSTEM PRESSURE", font: boldFont(46), color: nsHexColor(0xFACC15), kern: 1.2), centerX: 540, centerYTop: 714 + slide, maxWidth: 840)
                    ctx.restoreGState()
                }
            }

            // SCENE 5: "COMMENT YOUR TEAM" + crisp animated downward chevron arrow
            if t >= s5.scene_start + 0.15 {
                let aIn = easeOutCubic(norm(t, s5.scene_start + 0.15, s5.scene_start + 0.55))
                let slide = CGFloat((1.0 - aIn) * 26.0)
                let bounce = CGFloat(sin((t - s5.scene_start) * 6.0) * 7.0)
                ctx.saveGState()
                ctx.setAlpha(CGFloat(aIn))
                let r = CGRect(x: 165, y: cgY(548 + slide, height: 92), width: 750, height: 92)
                ctx.setShadow(offset: .zero, blur: 20, color: cYellow.copy(alpha: 0.35)!)
                drawRoundedRect(ctx, rect: r, radius: 46, fill: hexColor(0x0B1222, alpha: 0.94), stroke: cYellow, lineWidth: 4.0)
                ctx.setShadow(offset: .zero, blur: 0, color: nil)
                drawCenteredText(ctx, attr: makeAttributed("COMMENT YOUR TEAM", font: boldFont(45), color: .white, kern: 1.5), centerX: 510, centerYTop: 600 + slide, maxWidth: 610)
                // Crisp vector downward chevron
                let ax: CGFloat = 826
                let ayTop: CGFloat = 585 + slide + bounce
                let ay = cgY(ayTop, height: 18) + 9
                ctx.setStrokeColor(cYellow)
                ctx.setLineWidth(6.0)
                ctx.setLineCap(.round)
                ctx.setLineJoin(.round)
                ctx.move(to: CGPoint(x: ax - 15, y: ay + 7))
                ctx.addLine(to: CGPoint(x: ax, y: ay - 8))
                ctx.addLine(to: CGPoint(x: ax + 15, y: ay + 7))
                ctx.strokePath()
                ctx.restoreGState()
            }

            // 8. Dynamic Word/Phrase Captions (lower third above IG/TikTok safe zone)
            for scene in timeline.scenes {
                for ch in scene.captions {
                    if t >= ch.start && t < ch.end + 0.04 {
                        let cIn = easeOutCubic(norm(t, ch.start, ch.start + 0.12))
                        let cScale = CGFloat(0.92 + 0.08 * cIn)
                        let attr = buildCaptionAttributed(ch.text, fontSize: 52)
                        let fs = CTFramesetterCreateWithAttributedString(attr)
                        let sz = CTFramesetterSuggestFrameSizeWithConstraints(fs, CFRange(location: 0, length: attr.length), nil, CGSize(width: 900, height: 260), nil)
                        let pillW = min(980, max(240, ceil(sz.width) + 56))
                        let pillH = max(84, ceil(sz.height) + 34)
                        let capCenterYTop: CGFloat = 1525

                        ctx.saveGState()
                        let cgCenterY = cgY(capCenterYTop - pillH / 2.0, height: pillH) + pillH / 2.0
                        ctx.translateBy(x: 540, y: cgCenterY)
                        ctx.scaleBy(x: cScale, y: cScale)
                        ctx.translateBy(x: -540, y: -cgCenterY)
                        ctx.setAlpha(CGFloat(min(1.0, cIn * 1.4)))

                        let capRect = CGRect(x: 540 - pillW / 2.0, y: cgY(capCenterYTop - pillH / 2.0, height: pillH), width: pillW, height: pillH)
                        drawRoundedRect(ctx, rect: capRect, radius: 22, fill: hexColor(0x0B1222, alpha: 0.86), stroke: hexColor(0x334155, alpha: 0.72), lineWidth: 2.0)
                        drawCenteredText(ctx, attr: attr, centerX: 540, centerYTop: capCenterYTop, maxWidth: 900)
                        ctx.restoreGState()
                        break
                    }
                }
            }

            // 9. Thin top progress bar
            let prog = CGFloat(clamp(t / totalDur, 0.0, 1.0))
            ctx.setFillColor(hexColor(0x334155, alpha: 0.45))
            ctx.fill(CGRect(x: 0, y: 1913, width: 1080, height: 7))
            ctx.setFillColor(cYellow)
            ctx.fill(CGRect(x: 0, y: 1913, width: 1080 * prog, height: 7))
        }

        let pts = CMTime(value: Int64(frameIdx), timescale: fps)
        adaptor.append(pb, withPresentationTime: pts)
        if frameIdx % 120 == 0 {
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
    print("Silent video track complete -> \(tmpVideoPath)")

    // Mux video + audio (encode audio to AAC inside final MP4)
    let composition = AVMutableComposition()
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
    let vComp = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
    try! vComp.insertTimeRange(CMTimeRange(start: .zero, duration: finalDur), of: vTracks[0], at: .zero)

    let aComp = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
    try! aComp.insertTimeRange(CMTimeRange(start: .zero, duration: finalDur), of: aTracks[0], at: .zero)

    let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality)!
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
