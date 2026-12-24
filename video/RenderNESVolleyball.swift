import Foundation
import AVFoundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// MARK: - Chart Data Model (from video/chart_data.json)

public struct VBTeamPoint: Decodable {
    public struct FeaturedMeta: Decodable {
        public let subtitle: String
        public let color: String
        public let order: Int
    }
    public let team: String
    public let conf: String
    public let sets: Int
    public let aces: Int
    public let errors: Int
    public let aces_per_set: Double
    public let errors_per_set: Double
    public let expected_aces: Double
    public let residual: Double
    public let featured: FeaturedMeta?
}

public struct VBChartData: Decodable {
    public let n: Int
    public let avg_errors: Double
    public let avg_aces: Double
    public let slope: Double
    public let intercept: Double
    public let r_squared: Double
    public let errors_per_extra_ace: Double
    public let x_min: Double
    public let x_max: Double
    public let y_min: Double
    public let y_max: Double
    public let teams: [VBTeamPoint]
}

// MARK: - Export 4x Integer-Scaled Still PNG Helper

func saveCanvasPNG(_ cv: PixelCanvas, path: String) throws {
    let bytesPerRow = NES.outW * 4
    var buf = [UInt8](repeating: 0, count: bytesPerRow * NES.outH)
    buf.withUnsafeMutableBytes { raw in
        cv.blit4x(to: raw.baseAddress!, bytesPerRow: bytesPerRow, subtleScanline: false)
    }
    let cs = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    guard let ctx = CGContext(data: &buf, width: NES.outW, height: NES.outH, bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: cs, bitmapInfo: info),
          let cg = ctx.makeImage() else {
        throw NSError(domain: "VBExport", code: 1)
    }
    let url = URL(fileURLWithPath: path)
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "VBExport", code: 2)
    }
    CGImageDestinationAddImage(dest, cg, nil)
    CGImageDestinationFinalize(dest)
}

func exportStatic8BitCharts(chart: VBChartData, outDir: String) throws {
    // 1) Regression 8-Bit Reel Chart (1080x1920)
    let reg = PixelCanvas()
    VBSprites.drawArenaBackdrop(reg, wallBottomY: 162, t: 0.4, cheerEnergy: 0.5, drawNet: false)
    reg.drawScoreboardBox(10, 24, 250, 56, inner: VBPal.boardBg)
    PixelFont.draw(reg, "WHO BEATS THE", x: 135, y: 34, color: NESPal.white, scale: 2, outline: NESPal.ink, align: 1)
    PixelFont.draw(reg, "SERVING CURVE?", x: 135, y: 54, color: VBPal.trendYellow, scale: 2, outline: NESPal.ink, align: 1)

    // Legend bar
    reg.drawPanel(14, 88, 242, 22, fill: NESPal.cream, border: NESPal.ink, innerTrim: NESPal.white, shadowOffset: 1)
    reg.fillRect(22, 97, 16, 4, NESPal.ink)
    reg.fillRect(22, 98, 16, 2, VBPal.trendYellow)
    PixelFont.draw(reg, "D1 TREND: y=0.25x+0.95  R2=0.20", x: 44, y: 96, color: NESPal.ink, scale: 1, outline: nil)

    VBSprites.drawNESChart(
        reg, boxX: 10, boxY: 118, boxW: 250, boxH: 274, chart: chart,
        xMin: 0.78, xMax: 4.30, yMin: 0.78, yMax: 2.40,
        trendProgress: 1.0, showResidualsFor: ["Nebraska", "Penn St.", "Texas A&M"],
        showQuadrants: false, dimBg: false, blinkTeam: nil, t: 0, dotScale: 2,
        showStaircase: true, showTags: true
    )

    // Bottom legend cards
    reg.drawPanel(10, 400, 78, 36, fill: VBPal.nebDark, border: NESPal.ink, innerTrim: VBPal.nebGreen, shadowOffset: 1)
    PixelFont.draw(reg, "NEBRASKA", x: 49, y: 407, color: VBPal.nebGreen, scale: 1, outline: nil, align: 1)
    PixelFont.draw(reg, "-0.12", x: 49, y: 419, color: NESPal.white, scale: 1, outline: NESPal.ink, align: 1)

    reg.drawPanel(96, 400, 78, 36, fill: VBPal.psuDark, border: NESPal.ink, innerTrim: VBPal.psuSky, shadowOffset: 1)
    PixelFont.draw(reg, "PENN ST.", x: 135, y: 407, color: VBPal.psuSky, scale: 1, outline: nil, align: 1)
    PixelFont.draw(reg, "-0.26", x: 135, y: 419, color: NESPal.white, scale: 1, outline: NESPal.ink, align: 1)

    reg.drawPanel(182, 400, 78, 36, fill: VBPal.tamuDark, border: NESPal.ink, innerTrim: VBPal.tamuPurple, shadowOffset: 1)
    PixelFont.draw(reg, "TEXAS A&M", x: 221, y: 407, color: NESPal.yellow, scale: 1, outline: nil, align: 1)
    PixelFont.draw(reg, "-0.31", x: 221, y: 419, color: NESPal.white, scale: 1, outline: NESPal.ink, align: 1)

    reg.drawPanel(20, 444, 230, 18, fill: VBPal.boardDark, border: NESPal.ink, innerTrim: NESPal.gold, shadowOffset: 1)
    PixelFont.draw(reg, "DATA: 2025 NCAA D1 WVB (N=348)", x: 135, y: 450, color: NESPal.cream, scale: 1, outline: nil, align: 1)

    let regPath = "\(outDir)/volleyball_regression_8bit_2025.png"
    try saveCanvasPNG(reg, path: regPath)
    print("[vb-nes-export] wrote \(regPath)")

    // 2) Quadrant 8-Bit Reel Chart (1080x1920)
    let quad = PixelCanvas()
    VBSprites.drawArenaBackdrop(quad, wallBottomY: 162, t: 0.4, cheerEnergy: 0.5, drawNet: false)
    quad.drawScoreboardBox(10, 24, 250, 56, inner: VBPal.boardBg)
    PixelFont.draw(quad, "ARE ERRORS", x: 135, y: 34, color: NESPal.white, scale: 2, outline: NESPal.ink, align: 1)
    PixelFont.draw(quad, "WORTH IT?", x: 135, y: 54, color: VBPal.trendYellow, scale: 2, outline: NESPal.ink, align: 1)

    quad.drawPanel(14, 88, 242, 22, fill: NESPal.cream, border: NESPal.ink, innerTrim: NESPal.white, shadowOffset: 1)
    PixelFont.draw(quad, "D1 AVG: 2.14 ERR/S  |  1.48 ACE/S", x: 135, y: 96, color: NESPal.ink, scale: 1, outline: nil, align: 1)

    VBSprites.drawNESChart(
        quad, boxX: 10, boxY: 118, boxW: 250, boxH: 274, chart: chart,
        xMin: 0.78, xMax: 4.30, yMin: 0.78, yMax: 2.40,
        trendProgress: 0.0, showResidualsFor: [],
        showQuadrants: true, dimBg: false, blinkTeam: nil, t: 0, dotScale: 2,
        showStaircase: false, showTags: false
    )
    // Crisp NES quadrant corner labels!
    PixelFont.draw(quad, "SNIPERS", x: 42, y: 138, color: NESPal.white, scale: 1, outline: NESPal.ink, align: 0)
    PixelFont.draw(quad, "HIGH RISK/", x: 244, y: 138, color: VBPal.nebGreen, scale: 1, outline: NESPal.ink, align: 2)
    PixelFont.draw(quad, "HIGH REWARD", x: 244, y: 147, color: VBPal.nebGreen, scale: 1, outline: NESPal.ink, align: 2)
    PixelFont.draw(quad, "PLAYING SAFE", x: 42, y: 344, color: VBPal.psuSky, scale: 1, outline: NESPal.ink, align: 0)
    PixelFont.draw(quad, "GIVING PTS", x: 244, y: 344, color: NESPal.coral, scale: 1, outline: NESPal.ink, align: 2)

    // Bottom team stat pills (exact aces & errors!)
    quad.drawPanel(10, 400, 78, 36, fill: VBPal.nebDark, border: NESPal.ink, innerTrim: VBPal.nebGreen, shadowOffset: 1)
    PixelFont.draw(quad, "NEB #1", x: 49, y: 407, color: VBPal.nebGreen, scale: 1, outline: nil, align: 1)
    PixelFont.draw(quad, "1.97E 1.32A", x: 49, y: 419, color: NESPal.white, scale: 1, outline: nil, align: 1)

    quad.drawPanel(96, 400, 78, 36, fill: VBPal.psuDark, border: NESPal.ink, innerTrim: VBPal.psuSky, shadowOffset: 1)
    PixelFont.draw(quad, "PSU #25", x: 135, y: 407, color: VBPal.psuSky, scale: 1, outline: nil, align: 1)
    PixelFont.draw(quad, "2.85E 1.40A", x: 135, y: 419, color: NESPal.white, scale: 1, outline: nil, align: 1)

    quad.drawPanel(182, 400, 78, 36, fill: VBPal.tamuDark, border: NESPal.ink, innerTrim: VBPal.tamuPurple, shadowOffset: 1)
    PixelFont.draw(quad, "TAMU ★", x: 221, y: 407, color: NESPal.yellow, scale: 1, outline: nil, align: 1)
    PixelFont.draw(quad, "2.79E 1.33A", x: 221, y: 419, color: NESPal.white, scale: 1, outline: nil, align: 1)

    quad.drawPanel(20, 444, 230, 18, fill: VBPal.boardDark, border: NESPal.ink, innerTrim: NESPal.gold, shadowOffset: 1)
    PixelFont.draw(quad, "DATA: 2025 NCAA D1 WVB (N=348)", x: 135, y: 450, color: NESPal.cream, scale: 1, outline: nil, align: 1)

    let quadPath = "\(outDir)/volleyball_serving_8bit_2025.png"
    try saveCanvasPNG(quad, path: quadPath)
    print("[vb-nes-export] wrote \(quadPath)")
}

// MARK: - Main Video Renderer

@main
struct RenderNESVolleyball {
    static func main() throws {
        let args = CommandLine.arguments
        if args.count >= 4 && args[1] == "--export-charts" {
            let chart = try loadNESJSON(args[2], as: VBChartData.self)
            try exportStatic8BitCharts(chart: chart, outDir: args[3])
            return
        }
        guard args.count >= 5 else {
            fputs("Usage: RenderNESVolleyball <chart_data.json> <timeline.json> <master_mix.wav> <output.mp4>\n", stderr)
            fputs("   or: RenderNESVolleyball --export-charts <chart_data.json> <out_dir>\n", stderr)
            exit(1)
        }
        let chart = try loadNESJSON(args[1], as: VBChartData.self)
        let tl = try loadNESJSON(args[2], as: NESTimeline.self)
        let audioPath = args[3]
        let outPath = args[4]

        let b1b = tl.beat("s1_b")?.vo_start ?? 4.0
        let b2a = tl.beat("s2_a")?.start ?? 8.0
        let b2b = tl.beat("s2_b")?.vo_start ?? 13.0
        let b2c = tl.beat("s2_c")?.vo_start ?? 16.0
        let b3i = tl.beat("s3_intro")?.start ?? 20.0
        let b3n = tl.beat("s3_neb")?.vo_start ?? 23.0
        let b3p = tl.beat("s3_psu")?.vo_start ?? 27.0
        let b3tA = tl.beat("s3_tamu_a")?.vo_start ?? 30.0
        let b3tB = tl.beat("s3_tamu_b")?.vo_start ?? 32.5
        let b4a = tl.beat("s4_a")?.start ?? 36.0
        let b4b = tl.beat("s4_b")?.vo_start ?? 38.0
        let b4c = tl.beat("s4_c")?.vo_start ?? 39.5
        let b4d = tl.beat("s4_d")?.vo_start ?? 44.0
        let b5a = tl.beat("s5_a")?.start ?? 48.0
        let b5b = tl.beat("s5_b")?.vo_start ?? 52.0

        print("[vb-nes] rendering \(tl.total_frames) frames (\(String(format: "%.2f", tl.duration))s @ 30fps, 270x480 -> 1080x1920)")

        try NESVideoEncoder.render(
            outputPath: outPath, audioWavPath: audioPath, duration: tl.duration,
            videoBitrate: 4_000_000, audioBitrate: 256_000, subtleScanline: false
        ) { cv, t, _ in

            // -----------------------------------------------------------------
            // SCENE 1: VS MODE HOOK (Sunny NES Volleyball Arena!)
            // -----------------------------------------------------------------
            if t < b2a {
                VBSprites.drawArenaBackdrop(cv, wallBottomY: 162, t: t, cheerEnergy: t >= b1b ? 0.85 : 0.45, drawNet: true)

                // Top wood title scoreboard
                cv.drawScoreboardBox(8, 22, 228, 44, inner: VBPal.boardBg)
                PixelFont.draw(cv, "2025 NCAA VB", x: 122, y: 31, color: VBPal.trendYellow, scale: 2, outline: NESPal.ink, align: 1)
                PixelFont.draw(cv, t < b1b ? "WORST SERVING RATIO?" : "A GIANT VOLLEYBALL CLUE!", x: 122, y: 51, color: t < b1b ? NESPal.coral : VBPal.nebGreen, scale: 1, outline: nil, align: 1)

                // Three bouncing pixel volleyball players (NEB / PSU / TAMU)!
                let bobN = Int(abs(sin(t * 7.2)) * 4.0)
                let bobP = Int(abs(sin(t * 7.2 + 1.1)) * 4.0)
                let bobT = Int(abs(sin(t * 7.2 + 2.2)) * 5.0)
                let tamuSprite = (t >= b1b - 0.1) ? VBSprites.playerJump : VBSprites.playerReady

                cv.drawSprite(VBSprites.playerReady, x: 24, y: 196 - bobN, palette: VBPal.nebPal, scale: 3)
                cv.drawSprite(VBSprites.playerReady, x: 101, y: 196 - bobP, palette: VBPal.psuPal, scale: 3)
                cv.drawSprite(tamuSprite, x: 178, y: 196 - bobT, palette: VBPal.tamuPal, scale: 3)
                // Bouncing golden crown over 2025 Champion Texas A&M!
                cv.drawSprite(VBSprites.crown, x: 188, y: 174 - bobT, palette: VBPal.crownPal, scale: 2)

                // Crisp team cards underneath
                cv.drawPanel(12, 252, 68, 44, fill: VBPal.nebDark, border: NESPal.ink, innerTrim: VBPal.nebGreen)
                PixelFont.draw(cv, "NEB", x: 46, y: 260, color: VBPal.nebGreen, scale: 2, outline: NESPal.ink, align: 1)
                PixelFont.draw(cv, "#1 SEED", x: 46, y: 280, color: NESPal.cream, scale: 1, outline: nil, align: 1)

                cv.drawPanel(88, 252, 68, 44, fill: VBPal.psuDark, border: NESPal.ink, innerTrim: VBPal.psuSky)
                PixelFont.draw(cv, "PSU", x: 122, y: 260, color: VBPal.psuSky, scale: 2, outline: NESPal.ink, align: 1)
                PixelFont.draw(cv, "#25 RANK", x: 122, y: 280, color: NESPal.cream, scale: 1, outline: nil, align: 1)

                cv.drawPanel(164, 252, 68, 44, fill: VBPal.tamuDark, border: NESPal.ink, innerTrim: VBPal.tamuPurple)
                PixelFont.draw(cv, "TAMU", x: 198, y: 260, color: VBPal.tamuPurple, scale: 2, outline: NESPal.ink, align: 1)
                PixelFont.draw(cv, "CHAMPS!", x: 198, y: 280, color: VBPal.trendYellow, scale: 1, outline: nil, align: 1)

                // s1_b: Flashy arcade question banner!
                if t >= b1b - 0.1 {
                    let flash = Int(t * 6) % 2 == 0 ? VBPal.trendYellow : NESPal.white
                    cv.drawPanel(18, 308, 208, 26, fill: NESPal.ink, border: VBPal.trendYellow, innerTrim: flash, shadowOffset: 1)
                    PixelFont.draw(cv, "WHY ARE CHAMPS BELOW?", x: 122, y: 317, color: flash, scale: 1, outline: nil, align: 1)
                }
            }

            // -----------------------------------------------------------------
            // SCENE 2: D1 GREEN-CHALK SCOREBOARD CHART + SLOPE STAIRCASE
            // -----------------------------------------------------------------
            else if t < b3i {
                VBSprites.drawArenaBackdrop(cv, wallBottomY: 132, t: t, cheerEnergy: 0.45, drawNet: false)

                cv.drawScoreboardBox(8, 22, 228, 38, inner: VBPal.boardBg)
                PixelFont.draw(cv, "348 D1 TEAMS", x: 122, y: 29, color: VBPal.trendYellow, scale: 2, outline: NESPal.ink, align: 1)
                PixelFont.draw(cv, t < b2b ? "ERRORS vs ACES PER SET" : "y = 0.25x + 0.95  R2 = 0.20", x: 122, y: 47, color: NESPal.white, scale: 1, outline: nil, align: 1)

                let lineU = t < b2b ? 0.0 : nEaseInOut(nProg(t, b2b, b2b + 1.35))
                VBSprites.drawNESChart(
                    cv, boxX: 8, boxY: 66, boxW: 228, boxH: 214, chart: chart,
                    xMin: 0.78, xMax: 4.30, yMin: 0.78, yMax: 2.40,
                    trendProgress: lineU,
                    showResidualsFor: [],
                    showQuadrants: false, dimBg: false, blinkTeam: nil, t: t, dotScale: 2,
                    showStaircase: t >= b2b + 1.15,
                    showTags: false
                )

                // s2_c: Arcade 4-misses vs 1-ace visual equation panel!
                if t >= b2c - 0.1 {
                    cv.drawPanel(12, 288, 220, 44, fill: NESPal.cream, border: NESPal.ink, innerTrim: NESPal.white)
                    PixelFont.draw(cv, "SLOPE 0.25 TRADE-OFF", x: 122, y: 295, color: NESPal.ink, scale: 1, outline: nil, align: 1)
                    // 4 chunky red X error pips = 1 glowing gold star ace!
                    let shown = min(4, Int(nProg(t, b2c, b2c + 0.9) * 4.5))
                    for k in 0..<4 {
                        let kx = 34 + k * 22
                        cv.fillRect(kx, 308, 16, 16, k < shown ? NESPal.red : NESPal.creamShade)
                        cv.strokeRect(kx, 308, 16, 16, NESPal.ink)
                        PixelFont.draw(cv, "X", x: kx + 8, y: 312, color: NESPal.white, scale: 1, outline: nil, align: 1)
                    }
                    PixelFont.draw(cv, "ERR =", x: 141, y: 312, color: NESPal.ink, scale: 1, outline: nil, align: 1)
                    cv.drawSprite(VBSprites.star, x: 170, y: 311, palette: VBPal.starPal, scale: 1)
                    PixelFont.draw(cv, "1 ACE!", x: 204, y: 312, color: packColor(0x006E2E), scale: 1, outline: nil, align: 1)
                } else {
                    cv.drawPanel(20, 294, 204, 28, fill: VBPal.boardDark, border: NESPal.ink, innerTrim: VBPal.bannerGold, shadowOffset: 1)
                    PixelFont.draw(cv, t < b2b ? "PLOTTING ALL 348 TEAMS..." : "DRAWING D1 AVERAGE CURVE!", x: 122, y: 304, color: VBPal.trendYellow, scale: 1, outline: nil, align: 1)
                }
            }

            // -----------------------------------------------------------------
            // SCENE 3: ZOOMED SCOREBOARD PLOT TWIST + ARCADE LEADERBOARD
            // -----------------------------------------------------------------
            else if t < b4a {
                VBSprites.drawArenaBackdrop(cv, wallBottomY: 120, t: t, cheerEnergy: t >= b3tB ? 0.95 : 0.55, drawNet: false)

                if t >= b3tB && t < b3tB + 0.25 {
                    cv.shakeX = (Int(t * 50) % 2 == 0) ? 2 : -2
                    cv.shakeY = (Int(t * 43) % 2 == 0) ? -1 : 1
                }

                // Fireworks burst on Texas A&M champ reveal!
                if t >= b3tB - 0.05 {
                    VBSprites.drawFirework(cv, cx: 40, cy: 62, progress: (t * 1.1).truncatingRemainder(dividingBy: 1.0), colorA: VBPal.tamuPurple, colorB: VBPal.trendYellow)
                    VBSprites.drawFirework(cv, cx: 206, cy: 70, progress: (t * 1.1 + 0.45).truncatingRemainder(dividingBy: 1.0), colorA: VBPal.trendYellow, colorB: NESPal.white)
                }

                // Top Arcade VS Leaderboard Card with chunky segmented HP-style residual bars!
                cv.drawScoreboardBox(8, 22, 228, 66, inner: VBPal.boardDark)
                PixelFont.draw(cv, "ACES VS. D1 CURVE", x: 122, y: 30, color: VBPal.trendYellow, scale: 1, outline: nil, align: 1)

                let boardRows: [(Double, String, Double, UInt32)] = [
                    (b3n, "NEB #1", 0.12, VBPal.nebGreen),
                    (b3p, "PSU #25", 0.26, VBPal.psuSky),
                    (b3tA, "TAMU ★", 0.31, VBPal.tamuPurple),
                ]
                for (idx, r) in boardRows.enumerated() {
                    let ry = 43 + idx * 14
                    let shown = t >= r.0 - 0.08
                    let barU = shown ? nEaseOut(nProg(t, r.0, r.0 + 0.55)) : 0.0
                    PixelFont.draw(cv, r.1, x: 18, y: ry + 2, color: shown ? r.3 : NESPal.gray, scale: 1, outline: nil)
                    cv.drawArcadeBar(72, ry + 1, 108, 9, fraction: barU * (r.2 / 0.36), fill: r.3, segments: 8)
                    let valStr = shown ? String(format: "-%.2f", r.2) : "---"
                    PixelFont.draw(cv, valStr, x: 222, y: ry + 2, color: shown ? NESPal.white : NESPal.gray, scale: 1, outline: nil, align: 2)
                }

                // Smooth true-pixel zoom from full D1 view to featured 3-team cluster!
                let zoomU = nEaseInOut(nProg(t, b3i + 0.15, b3n - 0.15))
                let xMin = nLerp(0.78, 1.38, zoomU)
                let xMax = nLerp(4.30, 3.36, zoomU)
                let yMin = nLerp(0.78, 1.12, zoomU)
                let yMax = nLerp(2.40, 1.84, zoomU)

                var activeRes = Set<String>()
                var blink: String? = nil
                if t >= b3n - 0.05 { activeRes.insert("Nebraska"); blink = "Nebraska" }
                if t >= b3p - 0.05 { activeRes.insert("Penn St."); blink = "Penn St." }
                if t >= b3tA - 0.05 { activeRes.insert("Texas A&M"); blink = "Texas A&M" }

                VBSprites.drawNESChart(
                    cv, boxX: 8, boxY: 94, boxW: 228, boxH: 226, chart: chart,
                    xMin: xMin, xMax: xMax, yMin: yMin, yMax: yMax,
                    trendProgress: 1.0, showResidualsFor: activeRes,
                    showQuadrants: false, dimBg: zoomU > 0.4, blinkTeam: blink, t: t,
                    dotScale: zoomU > 0.5 ? 3 : 2,
                    showStaircase: false, showTags: zoomU > 0.55
                )

                // s3_tamu_b giant badge strip!
                if t >= b3tB - 0.1 {
                    let flash = Int(t * 7) % 2 == 0 ? VBPal.tamuPurple : VBPal.trendYellow
                    cv.drawPanel(16, 326, 212, 22, fill: VBPal.tamuDark, border: NESPal.ink, innerTrim: flash, shadowOffset: 1)
                    PixelFont.draw(cv, "FARTHEST BELOW CURVE!", x: 122, y: 334, color: NESPal.white, scale: 1, outline: nil, align: 1)
                }
            }

            // -----------------------------------------------------------------
            // SCENE 4: THE REAL WHY (Hardwood Court Action Sprites!)
            // -----------------------------------------------------------------
            else if t < b5a {
                VBSprites.drawArenaBackdrop(cv, wallBottomY: 168, t: t, cheerEnergy: 0.72, drawNet: true)

                cv.drawScoreboardBox(8, 22, 228, 40, inner: VBPal.boardBg)
                if t < b4b {
                    PixelFont.draw(cv, "BAD AT SERVING?", x: 122, y: 34, color: NESPal.coral, scale: 2, outline: NESPal.ink, align: 1)
                } else if t < b4c {
                    PixelFont.draw(cv, "USUALLY, NO!", x: 122, y: 34, color: VBPal.nebGreen, scale: 2, outline: NESPal.ink, align: 1)
                } else if t < b4d {
                    PixelFont.draw(cv, "TOUGHER PASSERS", x: 122, y: 34, color: VBPal.psuSky, scale: 2, outline: NESPal.ink, align: 1)
                } else {
                    PixelFont.draw(cv, "OUT OF SYSTEM!", x: 122, y: 34, color: VBPal.trendYellow, scale: 2, outline: NESPal.ink, align: 1)
                }

                if t < b4c {
                    // Big arcade stamp card over the court
                    let hop = Int(abs(sin(t * 7.5)) * 4.0)
                    cv.drawSprite(VBSprites.playerJump, x: 22, y: 196 - hop, palette: VBPal.tamuPal, scale: 3)
                    cv.drawSprite(VBSprites.playerReady, x: 168, y: 202, palette: VBPal.nebPal, scale: 3, flipX: true)

                    cv.drawPanel(70, 210, 102, 54, fill: t < b4b ? NESPal.coral : VBPal.nebGreen, border: NESPal.ink, innerTrim: NESPal.white)
                    PixelFont.draw(cv, t < b4b ? "BAD?" : "NO!", x: 121, y: 224, color: t < b4b ? NESPal.white : NESPal.ink, scale: 3, outline: nil, align: 1)
                    if t >= b4b {
                        cv.drawSprite(VBSprites.star, x: 108, y: 196, palette: VBPal.starPal, scale: 2)
                    }
                } else if t < b4d {
                    // One-shot choreographed serve -> receive -> high pass sequence (NO teleport loop!)
                    let u = nClamp((t - b4c) / max(1.0, b4d - b4c))
                    let serveEnd = 0.16
                    let flightEnd = 0.48
                    let passEnd = 0.80

                    // Server jumps to strike the serve, then lands cleanly
                    let srvJump = u < 0.28 ? Int(sin((u / 0.28) * .pi) * 10.0) : 0
                    cv.drawSprite(u < 0.28 ? VBSprites.playerJump : VBSprites.playerReady, x: 16, y: 196 - srvJump, palette: VBPal.tamuPal, scale: 3)

                    // Receiver faces LEFT toward the serve (no flipX!) and lunges into contact at u=0.48
                    let digBump = (u >= 0.42 && u <= 0.60) ? sin(((u - 0.42) / 0.18) * .pi) : 0.0
                    let rx = 152 - Int(digBump * 8.0)
                    let ry = 212 + Int(digBump * 3.0)
                    cv.drawSprite(VBSprites.playerDig, x: rx, y: ry, palette: VBPal.psuPal, scale: 3)

                    // Ball path: toss -> serve arc over net -> forearm receive -> clean pass to target!
                    let bx: Double
                    let by: Double
                    if u < serveEnd {
                        let p = u / serveEnd
                        bx = nLerp(50, 50, p)
                        by = nLerp(192, 168, nEaseOut(p))
                    } else if u < flightEnd {
                        let p = (u - serveEnd) / (flightEnd - serveEnd)
                        bx = nLerp(50, 158, p)
                        by = nLerp(168, 224, p) - sin(p * .pi) * 68.0
                        // Subtle pixel motion trail behind incoming serve
                        for k in 1...3 {
                            let tp = max(0.0, p - Double(k) * 0.06)
                            let tx = Int(nLerp(50, 158, tp))
                            let ty = Int(nLerp(168, 224, tp) - sin(tp * .pi) * 68.0)
                            cv.fillRect(tx - 1, ty - 1, 3, 3, k == 1 ? NESPal.white : VBPal.psuSky)
                        }
                    } else if u < passEnd {
                        let p = (u - flightEnd) / (passEnd - flightEnd)
                        bx = nLerp(158, 122, p)
                        by = nLerp(224, 142, p) - sin(p * .pi) * 44.0
                        // Subtle emerald trail showing clean pass up to target!
                        for k in 1...2 {
                            let tp = max(0.0, p - Double(k) * 0.08)
                            let tx = Int(nLerp(158, 122, tp))
                            let ty = Int(nLerp(224, 142, tp) - sin(tp * .pi) * 44.0)
                            cv.fillRect(tx - 1, ty - 1, 3, 3, VBPal.nebGreen)
                        }
                    } else {
                        bx = 122
                        by = 142
                    }
                    cv.drawSprite(VBSprites.volleyball, x: Int(bx) - 10, y: Int(by) - 10, palette: VBPal.ballPal, scale: 2)

                    // Crisp receive burst right on forearm contact!
                    if u >= 0.45 && u <= 0.62 {
                        let rp = (u - 0.45) / 0.17
                        VBSprites.drawFirework(cv, cx: 158, cy: 224, progress: rp, colorA: NESPal.white, colorB: VBPal.psuSky)
                        cv.drawPanel(134, 192, 48, 16, fill: VBPal.nebGreen, border: NESPal.ink, innerTrim: NESPal.white, shadowOffset: 1)
                        PixelFont.draw(cv, "DIG!", x: 158, y: 197, color: NESPal.ink, scale: 1, outline: nil, align: 1)
                    } else if u >= 0.78 {
                        cv.drawPanel(78, 114, 88, 16, fill: VBPal.nebGreen, border: NESPal.ink, innerTrim: NESPal.white, shadowOffset: 1)
                        PixelFont.draw(cv, "PASS! NO ACE", x: 122, y: 119, color: NESPal.ink, scale: 1, outline: nil, align: 1)
                    }

                    cv.drawPanel(14, 274, 216, 52, fill: NESPal.cream, border: NESPal.ink, innerTrim: VBPal.psuSky)
                    PixelFont.draw(cv, "ELITE SERVE-RECEIVE", x: 122, y: 283, color: packColor(0x0A4A9C), scale: 1, outline: nil, align: 1)
                    cv.drawArcadeBar(28, 296, 188, 12, fraction: u < 0.48 ? 0.55 : 0.90, fill: VBPal.psuSky, segments: 10)
                    PixelFont.draw(cv, "TOUGHER PASSERS = FEWER ACES", x: 122, y: 312, color: NESPal.ink, scale: 1, outline: nil, align: 1)
                } else {
                    // One-shot out-of-system hit -> double block -> deflection (NO endless bobbing!)
                    let u = nClamp((t - b4d) / max(1.0, b5a - b4d))
                    let blkPhase = (u >= 0.16 && u <= 0.56) ? sin(((u - 0.16) / 0.40) * .pi) : 0.0
                    let jump = Int(blkPhase * 16.0)
                    cv.drawSprite(VBSprites.playerJump, x: 64, y: 186 - jump, palette: VBPal.tamuPal, scale: 3)
                    cv.drawSprite(VBSprites.playerJump, x: 114, y: 186 - jump, palette: VBPal.nebPal, scale: 3, flipX: true)
                    cv.drawSprite(VBSprites.playerDig, x: 184, y: 218, palette: VBPal.psuPal, scale: 2)

                    let bx: Double
                    let by: Double
                    if u < 0.34 {
                        let p = u / 0.34
                        bx = nLerp(190, 108, p)
                        by = nLerp(120, 162, p) - sin(p * .pi) * 18.0
                    } else if u < 0.68 {
                        let p = (u - 0.34) / 0.34
                        bx = nLerp(108, 184, p)
                        by = nLerp(162, 224, p) - sin(p * .pi) * 28.0
                    } else {
                        bx = 184
                        by = 224
                    }
                    cv.drawSprite(VBSprites.volleyball, x: Int(bx) - 10, y: Int(by) - 10, palette: VBPal.ballPal, scale: 2)

                    if u >= 0.32 && u <= 0.52 {
                        VBSprites.drawFirework(cv, cx: 108, cy: 162, progress: (u - 0.32) / 0.20, colorA: VBPal.trendYellow, colorB: NESPal.white)
                        cv.drawPanel(78, 118, 60, 16, fill: VBPal.trendYellow, border: NESPal.ink, innerTrim: NESPal.white, shadowOffset: 1)
                        PixelFont.draw(cv, "BLOCK!", x: 108, y: 123, color: NESPal.ink, scale: 1, outline: nil, align: 1)
                    }

                    cv.drawPanel(14, 270, 216, 54, fill: VBPal.boardDark, border: NESPal.ink, innerTrim: VBPal.trendYellow)
                    PixelFont.draw(cv, "GOAL: OUT OF SYSTEM!", x: 122, y: 280, color: VBPal.trendYellow, scale: 1, outline: nil, align: 1)
                    PixelFont.draw(cv, "1. SCRAMBLE THEIR PASS", x: 122, y: 296, color: NESPal.white, scale: 1, outline: nil, align: 1)
                    PixelFont.draw(cv, "2. BLOCK & DEFENSE WIN!", x: 122, y: 310, color: VBPal.nebGreen, scale: 1, outline: nil, align: 1)
                }
            }

            // -----------------------------------------------------------------
            // SCENE 5: INSERT COIN / COMMENT YOUR TEAM! (Matches MLB Video 1!)
            // -----------------------------------------------------------------
            else {
                VBSprites.drawArenaBackdrop(cv, wallBottomY: 162, t: t, cheerEnergy: 1.0, drawNet: true)

                VBSprites.drawFirework(cv, cx: 42, cy: 56, progress: (t * 1.1).truncatingRemainder(dividingBy: 1.0), colorA: VBPal.trendYellow, colorB: VBPal.tamuPurple)
                VBSprites.drawFirework(cv, cx: 204, cy: 62, progress: (t * 1.1 + 0.35).truncatingRemainder(dividingBy: 1.0), colorA: VBPal.nebGreen, colorB: NESPal.white)
                VBSprites.drawFirework(cv, cx: 122, cy: 48, progress: (t * 1.1 + 0.70).truncatingRemainder(dividingBy: 1.0), colorA: VBPal.psuSky, colorB: VBPal.trendYellow)

                cv.drawScoreboardBox(14, 70, 218, 102, inner: VBPal.boardBg)
                PixelFont.draw(cv, Int(t * 4.5) % 2 == 0 ? "★ INSERT COIN! ★" : "INSERT COIN!", x: 123, y: 81, color: VBPal.trendYellow, scale: 1, outline: nil, align: 1)
                PixelFont.draw(cv, "COMMENT", x: 123, y: 98, color: VBPal.nebGreen, scale: 2, outline: NESPal.ink, align: 1)
                PixelFont.draw(cv, "YOUR TEAM!", x: 123, y: 118, color: VBPal.nebGreen, scale: 2, outline: NESPal.ink, align: 1)
                PixelFont.draw(cv, t < b5b ? "NEXT: SERVING VS HIT %!" : "WHO SHOULD I PLOT NEXT?", x: 123, y: 146, color: NESPal.cream, scale: 1, outline: nil, align: 1)

                // Celebrating jumping players + trophy crown + bouncing volleyball!
                let jA = Int(abs(sin(t * 8.5)) * 10.0)
                let jB = Int(abs(sin(t * 8.5 + 1.5)) * 10.0)
                let jC = Int(abs(sin(t * 8.5 + 3.0)) * 10.0)
                cv.drawSprite(VBSprites.playerJump, x: 24, y: 212 - jA, palette: VBPal.nebPal, scale: 3)
                cv.drawSprite(VBSprites.playerJump, x: 101, y: 212 - jB, palette: VBPal.psuPal, scale: 3)
                cv.drawSprite(VBSprites.playerJump, x: 176, y: 212 - jC, palette: VBPal.tamuPal, scale: 3, flipX: true)
                cv.drawSprite(VBSprites.crown, x: 186, y: 189 - jC, palette: VBPal.crownPal, scale: 2)
                cv.drawSprite(VBSprites.volleyball, x: 112, y: 182 - jB, palette: VBPal.ballPal, scale: 2)
            }

            // Crisp top arcade progress bar (exact MLB style!)
            let progW = Int(Double(220) * nClamp(t / max(0.01, tl.duration)))
            cv.fillRect(14, 14, 220, 4, NESPal.ink)
            cv.fillRect(15, 15, max(2, progW - 2), 2, VBPal.trendYellow)

            // Persistent NES RPG Caption Box safely inside Instagram Reels safe zone!
            drawNESCaptionBox(cv, timeline: tl, t: t)
        }
    }
}
