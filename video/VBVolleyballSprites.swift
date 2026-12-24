import Foundation

// MARK: - Authentic 8-Bit NES Volleyball Arena, Sprites & Scoreboard Charts (270 x 480)
// Matches the MLB NES Shorts brand aesthetic (4x integer-scaled, zero blur, crisp #121212 outlines,
// vibrant daytime/arcade colors, classic wood-framed green-chalk scoreboard!).

public enum VBPal {
    // Classic Bright Indoor Gym / Arena + Sunny Upper Banner
    public static let skyTop: UInt32      = packColor(0x3CBCFC)
    public static let skyMid: UInt32      = packColor(0x5C94FC)
    public static let wallTeal: UInt32    = packColor(0x1E8A8E)
    public static let wallTealLt: UInt32  = packColor(0x2AA8A8)
    public static let wallTealDk: UInt32  = packColor(0x125C62)
    public static let wallCream: UInt32   = packColor(0xF4EAD0)
    public static let bannerGold: UInt32  = packColor(0xF8C828)

    // Classic Polished Maple Hardwood Volleyball Court
    public static let woodA: UInt32       = packColor(0xE0A054)
    public static let woodB: UInt32       = packColor(0xCE8C40)
    public static let woodLit: UInt32     = packColor(0xF0BC74)
    public static let woodDark: UInt32    = packColor(0xA46828)
    public static let apronBlue: UInt32   = packColor(0x2068A8)
    public static let apronDk: UInt32     = packColor(0x144878)
    public static let courtLine: UInt32   = packColor(0xF8F8F8)
    public static let netMesh: UInt32     = packColor(0xE8EEF4)
    public static let pole: UInt32        = packColor(0x7C848C)

    // Green-Chalk Scoreboard Chart Colors (zero dark obsidian!)
    public static let boardBg: UInt32     = packColor(0x244630)
    public static let boardGrid: UInt32   = packColor(0x346244)
    public static let boardDark: UInt32   = packColor(0x183022)
    public static let dotBg: UInt32       = packColor(0x88B49A)
    public static let dotBgLit: UInt32    = packColor(0xB8DCBE)
    public static let dotBgDim: UInt32    = packColor(0x4C765C)
    public static let trendYellow: UInt32 = packColor(0xF8E840)
    public static let trendShade: UInt32  = packColor(0xA47800)

    // Team Highlight Colors (bright NES arcade pops legible on #244630 green chalk!)
    public static let nebGreen: UInt32    = packColor(0x28E070)
    public static let nebDark: UInt32     = packColor(0x0A7834)
    public static let psuSky: UInt32      = packColor(0x38B8F8)
    public static let psuDark: UInt32     = packColor(0x184888)
    public static let tamuPurple: UInt32  = packColor(0xB868FF)
    public static let tamuDark: UInt32    = packColor(0x6424A8)

    // Team Sprite Palettes
    public static let nebPal: [Character: UInt32] = [
        "K": NESPal.ink, "S": NESPal.skinA, "H": packColor(0x5C3418),
        "J": nebGreen, "D": nebDark, "W": NESPal.white, "P": NESPal.ink,
    ]
    public static let psuPal: [Character: UInt32] = [
        "K": NESPal.ink, "S": NESPal.skinA, "H": packColor(0x8C5824),
        "J": psuSky, "D": psuDark, "W": NESPal.white, "P": NESPal.navy,
    ]
    public static let tamuPal: [Character: UInt32] = [
        "K": NESPal.ink, "S": NESPal.skinB, "H": NESPal.ink,
        "J": tamuPurple, "D": tamuDark, "W": NESPal.white, "P": tamuDark,
    ]
    public static let ballPal: [Character: UInt32] = [
        "K": NESPal.ink, "W": NESPal.white, "Y": NESPal.yellow, "B": NESPal.sky,
    ]
    public static let crownPal: [Character: UInt32] = [
        "K": NESPal.ink, "G": NESPal.gold, "Y": NESPal.yellow, "R": NESPal.red,
    ]
    public static let coinPal: [Character: UInt32] = [
        "K": NESPal.ink, "G": NESPal.gold, "Y": NESPal.yellow, "W": NESPal.white,
    ]
    public static let starPal: [Character: UInt32] = [
        "K": NESPal.ink, "Y": NESPal.yellow, "G": NESPal.gold, "W": NESPal.white,
    ]
}

public enum VBSprites {
    // 10x10 classic spinning pixel volleyball
    public static let volleyball: [String] = [
        "...KKKK...",
        "..KWWWWK..",
        ".KWBBBBWK.",
        "KWWBYYBWWK",
        "KYWBYYBWYK",
        "KYYWWWWYYK",
        "KWWYBBYWWK",
        ".KWBBBBWK.",
        "..KWWWWK..",
        "...KKKK...",
    ]

    // 14x16 standing / ready volleyball player (jersey J, trim D, skin S, hair H)
    public static let playerReady: [String] = [
        "....KKKKKK....",
        "...KHHHHHHK...",
        "...KHSSSSHK...",
        "...KSSKSSSK...",
        "...KSSSSSSK...",
        "....KKKKKK....",
        "..KKJJWWJJKK..",
        ".KSKJJJJJJKSK.",
        ".K.KJJDDJJK.K.",
        "...KJJJJJJK...",
        "...KKKKKKKK...",
        "...KPPKKPPK...",
        "...KSS..SSK...",
        "...KSS..SSK...",
        "...KWW..WWK...",
        "...KKK..KKK...",
    ]

    // 14x16 jumping / serving / blocking arms-up player!
    public static let playerJump: [String] = [
        ".KS........SK.",
        ".KS.KKKKKK.SK.",
        ".KSKHHHHHHKSK.",
        "..KKHSSSSHK...",
        "...KSSKSSSK...",
        "...KSSSSSSK...",
        "...KKKKKKKK...",
        "...KJJWWJJK...",
        "...KJJJJJJK...",
        "...KJJDDJJK...",
        "...KKKKKKKK...",
        "...KPPKKPPK...",
        "..KSSK..KSSK..",
        "..KWWK..KWWK..",
        "..KKKK..KKKK..",
        "..............",
    ]

    // 14x14 diving serve-receive passer!
    public static let playerDig: [String] = [
        "..............",
        "....KKKKKK....",
        "...KHHHHHHK...",
        "...KHSSSSHK...",
        "...KSSKSSSK...",
        "..KKSSSSSSK...",
        ".KSKJJWWJJKK..",
        "KSSKJJJJJJJKK.",
        ".KKKJJDDJJKPPK",
        "...KKKKKKKKSSK",
        "..........KWWK",
        "..........KKKK",
        "..............",
        "..............",
    ]

    // 11x7 tiny pixel crown for 2025 Champion Texas A&M
    public static let crown: [String] = [
        "K...KKK...K",
        "KG.KGKGK.GK",
        "KGGKGYGKGGK",
        "KGYGRYRGYYK",
        "KGGGGGGGGGK",
        "KYYYYYYYYYK",
        "KKKKKKKKKKK",
    ]

    // 8x10 arcade coin
    public static let coin: [String] = [
        "..KKKK..",
        ".KGGGGK.",
        "KGYWWYGK",
        "KGYGGYGK",
        "KGYGGYGK",
        "KGYGGYGK",
        "KGYGGYGK",
        "KGYGGYGK",
        ".KGGGGK.",
        "..KKKK..",
    ]

    // 9x9 arcade gold star (aces!)
    public static let star: [String] = [
        "....K....",
        "...KYK...",
        "KKKKYKKKK",
        ".KYYYYYK.",
        "..KGYGK..",
        ".KGGYGGK.",
        ".KGK.KGK.",
        "KKK...KKK",
        ".........",
    ]

    /// Bright NES Championship Gymnasium Backdrop:
    /// Sunny sky clerestory windows -> teal/cream banner wall -> cheering bleachers -> hardwood court + net!
    public static func drawArenaBackdrop(_ cv: PixelCanvas, wallBottomY: Int, t: Double, cheerEnergy: Double = 0.45, drawNet: Bool = true) {
        // Upper sky band (bright arcade daylight peeking through arena clerestory!)
        let skyH = max(44, wallBottomY - 82)
        cv.fillRect(0, 0, NES.w, skyH, VBPal.skyMid)
        cv.fillRect(0, 0, NES.w, skyH / 2, VBPal.skyTop)
        // Pixel clouds gliding gently
        let cx1 = Int((t * 8.0).truncatingRemainder(dividingBy: Double(NES.w + 40))) - 20
        let cx2 = Int((t * 5.0 + 130).truncatingRemainder(dividingBy: Double(NES.w + 40))) - 20
        drawCloud(cv, x: cx1, y: 26, w: 32)
        drawCloud(cv, x: cx2, y: 42, w: 24)

        // Teal arcade gym roof beam + warm cream pennant wall
        let beamY = skyH
        cv.fillRect(0, beamY, NES.w, 6, NESPal.ink)
        cv.fillRect(0, beamY + 1, NES.w, 4, VBPal.wallTealDk)
        cv.fillRect(0, beamY + 6, NES.w, 26, VBPal.wallTeal)
        // Checkered gold/white arcade pennants along upper beam
        for px in stride(from: 6, to: NES.w, by: 16) {
            let col = ((px / 16) % 2 == 0) ? VBPal.bannerGold : NESPal.cream
            cv.fillTriangle((px, beamY + 6), (px + 12, beamY + 6), (px + 6, beamY + 15), NESPal.ink)
            cv.fillTriangle((px + 2, beamY + 6), (px + 10, beamY + 6), (px + 6, beamY + 13), col)
        }
        // Subtle vertical gym wall stripes
        for px in stride(from: 0, to: NES.w, by: 24) {
            cv.fillRect(px, beamY + 6, 1, 26, VBPal.wallTealLt)
        }

        // Cheering pixel crowd bleachers
        let crowdTop = beamY + 32
        let crowdH = max(24, wallBottomY - crowdTop)
        cv.fillRect(0, crowdTop, NES.w, crowdH, NESPal.ink)
        let rowColors: [UInt32] = [NESPal.seatBlue, NESPal.seatRed, NESPal.woodDark]
        let fanShirts: [UInt32] = [NESPal.yellow, NESPal.white, VBPal.nebGreen, VBPal.psuSky, VBPal.tamuPurple, NESPal.coral, NESPal.gold]
        for r in 0..<3 {
            let ry = crowdTop + r * (crowdH / 3)
            let rh = max(8, crowdH / 3)
            cv.fillRect(0, ry + 1, NES.w, rh - 1, rowColors[r % 3])
            for fx in stride(from: 4 + (r % 2) * 5, to: NES.w - 4, by: 10) {
                let seed = (fx * 37 + r * 91) & 0xFF
                let hop = (Double((seed % 7)) < cheerEnergy * 7.0) ? ((Int(t * 7.0 + Double(seed)) % 2 == 0) ? 2 : 0) : 0
                let shirt = fanShirts[seed % fanShirts.count]
                // Tiny pixel spectator head + shirt
                cv.fillRect(fx, ry + 2 - hop, 5, 4, (seed % 3 == 0) ? NESPal.skinB : NESPal.skinA)
                cv.fillRect(fx - 1, ry + 6 - hop, 7, 4, shirt)
            }
        }
        // Crisp court apron wall divider
        cv.fillRect(0, wallBottomY, NES.w, 6, NESPal.ink)
        cv.fillRect(0, wallBottomY + 1, NES.w, 4, VBPal.apronBlue)

        // Bright Maple Hardwood Volleyball Court (bottom half!)
        let courtY = wallBottomY + 6
        cv.fillRect(0, courtY, NES.w, NES.h - courtY, VBPal.apronBlue)
        // Perspective wooden floor boards (alternating bright honey maple stripes)
        let floorLeft = 8, floorRight = NES.w - 8, floorBot = NES.h
        let stripeH = 8
        for sy in stride(from: courtY + 10, to: floorBot, by: stripeH) {
            let band = ((sy - courtY) / stripeH) % 2 == 0 ? VBPal.woodA : VBPal.woodB
            cv.fillRect(floorLeft, sy, floorRight - floorLeft, stripeH, band)
            // Subtle sunlit plank seam
            cv.fillRect(floorLeft, sy, floorRight - floorLeft, 1, VBPal.woodDark)
            let off = ((sy / stripeH) * 19) % 28
            for sx in stride(from: floorLeft + off, to: floorRight, by: 28) {
                cv.fillRect(sx, sy, 1, stripeH, VBPal.woodDark)
            }
        }
        // Crisp white court boundary + 3-meter attack line + center line
        let topPad = courtY + 10
        cv.fillRect(floorLeft, topPad, floorRight - floorLeft, 3, VBPal.courtLine)
        cv.fillRect(floorLeft, topPad, 3, floorBot - topPad, VBPal.courtLine)
        cv.fillRect(floorRight - 3, topPad, 3, floorBot - topPad, VBPal.courtLine)
        // 3m attack lines (left & right perspective feel)
        cv.fillRect(floorLeft + 44, topPad, 2, floorBot - topPad, VBPal.courtLine)
        cv.fillRect(floorRight - 46, topPad, 2, floorBot - topPad, VBPal.courtLine)

        // Optional crisp pixel volleyball net stretching across court!
        if drawNet {
            let netTop = wallBottomY - 12
            let netBot = wallBottomY + 26
            // Left & right steel poles
            cv.fillRect(10, netTop - 6, 6, netBot - netTop + 44, NESPal.ink)
            cv.fillRect(11, netTop - 5, 4, netBot - netTop + 42, VBPal.pole)
            cv.fillRect(NES.w - 16, netTop - 6, 6, netBot - netTop + 44, NESPal.ink)
            cv.fillRect(NES.w - 15, netTop - 5, 4, netBot - netTop + 42, VBPal.pole)
            // Top white tape + checkered mesh
            cv.fillRect(16, netTop, NES.w - 32, 4, NESPal.ink)
            cv.fillRect(16, netTop + 1, NES.w - 32, 2, NESPal.white)
            cv.fillRect(16, netBot - 2, NES.w - 32, 2, NESPal.white)
            for nx in stride(from: 18, to: NES.w - 18, by: 6) {
                cv.fillRect(nx, netTop + 3, 1, netBot - netTop - 5, VBPal.netMesh)
            }
            for ny in stride(from: netTop + 7, to: netBot - 2, by: 5) {
                cv.fillRect(16, ny, NES.w - 32, 1, VBPal.netMesh)
            }
            // Orange/red antennas!
            cv.fillRect(28, netTop - 10, 2, 14, NESPal.red)
            cv.fillRect(NES.w - 30, netTop - 10, 2, 14, NESPal.red)
        }
    }

    public static func drawCloud(_ cv: PixelCanvas, x: Int, y: Int, w: Int) {
        cv.fillRect(x, y + 4, w, 6, NESPal.white)
        cv.fillRect(x + 4, y, w - 8, 6, NESPal.white)
        cv.fillRect(x + 2, y + 9, w - 4, 2, NESPal.cloudShade)
    }

    public static func drawFirework(_ cv: PixelCanvas, cx: Int, cy: Int, progress: Double, colorA: UInt32, colorB: UInt32) {
        let p = nClamp(progress)
        if p < 0.05 || p > 0.96 { return }
        let r = Int(4.0 + p * 22.0)
        for i in 0..<8 {
            let ang = Double(i) * .pi / 4.0
            let px = cx + Int(cos(ang) * Double(r))
            let py = cy + Int(sin(ang) * Double(r))
            let col = i % 2 == 0 ? colorA : colorB
            cv.fillRect(px - 1, py - 1, 2, 2, col)
            if p < 0.65 {
                let px2 = cx + Int(cos(ang) * Double(r - 4))
                let py2 = cy + Int(sin(ang) * Double(r - 4))
                cv.put(px2, py2, NESPal.white)
            }
        }
    }

    /// Crisp 8-bit wood-framed Green-Chalk Scoreboard Scatter / Regression Chart!
    public static func drawNESChart(
        _ cv: PixelCanvas,
        boxX: Int, boxY: Int, boxW: Int, boxH: Int,
        chart: VBChartData,
        xMin: Double, xMax: Double, yMin: Double, yMax: Double,
        trendProgress: Double = 1.0,
        showResidualsFor: Set<String> = ["Nebraska", "Penn St.", "Texas A&M"],
        showQuadrants: Bool = false,
        dimBg: Bool = false,
        blinkTeam: String? = nil,
        t: Double = 0.0,
        dotScale: Int = 2,
        showStaircase: Bool = false,
        showTags: Bool = true
    ) {
        cv.drawScoreboardBox(boxX, boxY, boxW, boxH, inner: VBPal.boardBg)

        // Inner plot rectangle inside wooden scoreboard (generous clearance for ACES & ERRORS / SET!)
        let pX = boxX + 26
        let pY = boxY + 20
        let pW = boxW - 38
        let pH = boxH - 48

        func mapX(_ x: Double) -> Int {
            let u = (x - xMin) / (xMax - xMin)
            return pX + Int((u * Double(pW)).rounded())
        }
        func mapY(_ y: Double) -> Int {
            let v = (y - yMin) / (yMax - yMin)
            return pY + pH - Int((v * Double(pH)).rounded())
        }

        // Crisp subtle gridlines in chalk green
        let yStep = (yMax - yMin) < 1.0 ? 0.2 : 0.2
        var yTick = ceil(yMin / yStep) * yStep
        while yTick <= yMax + 0.001 {
            let gy = mapY(yTick)
            if gy >= pY && gy <= pY + pH {
                for gx in stride(from: pX, to: pX + pW, by: 4) {
                    cv.fillRect(gx, gy, 2, 1, VBPal.boardGrid)
                }
                PixelFont.draw(cv, String(format: "%.1f", yTick), x: pX - 4, y: gy - 3, color: NESPal.cream, scale: 1, outline: nil, align: 2)
            }
            yTick += yStep
        }

        let xStep = 0.5
        var xTick = ceil(xMin / xStep) * xStep
        while xTick <= xMax + 0.001 {
            let gx = mapX(xTick)
            if gx >= pX && gx <= pX + pW {
                cv.fillRect(gx, pY + pH, 1, 3, NESPal.white)
                PixelFont.draw(cv, String(format: "%.1f", xTick), x: gx, y: pY + pH + 5, color: NESPal.cream, scale: 1, outline: nil, align: 1)
            }
            xTick += xStep
        }

        // Solid crisp white chalk axes
        cv.fillRect(pX, pY, 2, pH, NESPal.white)
        cv.fillRect(pX, pY + pH - 1, pW, 2, NESPal.white)

        // Optional D1 average quadrant crosshairs
        if showQuadrants {
            let qx = mapX(chart.avg_errors)
            let qy = mapY(chart.avg_aces)
            for yy in stride(from: pY, to: pY + pH, by: 4) { cv.fillRect(qx, yy, 1, 2, NESPal.cream) }
            for xx in stride(from: pX, to: pX + pW, by: 4) { cv.fillRect(xx, qy, 2, 1, NESPal.cream) }
        }

        // 345 background D1 teams as crisp pixel squares!
        let bgCol = dimBg ? VBPal.dotBgDim : VBPal.dotBg
        for team in chart.teams where team.featured == nil {
            let tx = mapX(team.errors_per_set)
            let ty = mapY(team.aces_per_set)
            if tx > pX + 2 && tx < pX + pW - 2 && ty > pY + 2 && ty < pY + pH - 2 {
                if dotScale >= 3 {
                    cv.fillRect(tx - 1, ty - 1, 3, 3, bgCol)
                    cv.put(tx - 1, ty - 1, dimBg ? bgCol : VBPal.dotBgLit)
                } else {
                    cv.fillRect(tx, ty, 2, 2, bgCol)
                }
            }
        }

        // Bright NES yellow trendline (animated left-to-right draw!)
        if trendProgress > 0.01 {
            let lx0 = max(xMin, chart.x_min - 0.04)
            let lxEnd = min(xMax, chart.x_max + 0.04)
            let lx1 = nLerp(lx0, lxEnd, nClamp(trendProgress))
            let px0 = mapX(lx0), py0 = mapY(chart.slope * lx0 + chart.intercept)
            let px1 = mapX(lx1), py1 = mapY(chart.slope * lx1 + chart.intercept)
            // Pixel ink shadow beneath yellow line for pop
            cv.drawLine(px0, py0 + 2, px1, py1 + 2, NESPal.ink, thick: 2)
            cv.drawLine(px0, py0, px1, py1, VBPal.trendYellow, thick: 2)
            // Sparkle coin head while animating!
            if trendProgress < 0.99 {
                cv.fillCircle(px1, py1, 3, NESPal.white)
                cv.put(px1, py1, VBPal.trendYellow)
            }
        }

        // Chunky pixel rise/run staircase (+1.0E -> +0.25A) in upper-right clear zone!
        if showStaircase {
            let rx0 = 2.68, rx1 = 3.68
            let ry0 = chart.slope * rx0 + chart.intercept
            let ry1 = chart.slope * rx1 + chart.intercept
            let sx0 = mapX(rx0), sy0 = mapY(ry0)
            let sx1 = mapX(rx1), sy1 = mapY(ry1)
            for xx in stride(from: sx0, to: sx1, by: 4) { cv.fillRect(xx, sy0, 2, 2, NESPal.white) }
            for yy in stride(from: sy1, to: sy0, by: 4) { cv.fillRect(sx1, yy, 2, 2, NESPal.white) }
            PixelFont.draw(cv, "+1.0E", x: (sx0 + sx1) / 2, y: sy0 + 4, color: VBPal.trendYellow, scale: 1, outline: NESPal.ink, align: 1)
            PixelFont.draw(cv, "+.25A", x: sx1 + 3, y: (sy0 + sy1) / 2 - 3, color: VBPal.trendYellow, scale: 1, outline: NESPal.ink, align: 0)
        }

        // Highlighted benchmark teams (crisp pixel diamond/circle markers + dashed residual drops!)
        let order: [(String, UInt32, String, Int, Int, Int)] = [
            // name, color, tag, tagOffX, tagOffY, align (0=left, 1=center, 2=right)
            ("Nebraska", VBPal.nebGreen, "NEB -0.12", 0, 12, 1),
            ("Penn St.", VBPal.psuSky, "PSU -0.26", 8, -5, 0),
            ("Texas A&M", VBPal.tamuPurple, "TAMU -0.31", -6, 14, 0),
        ]

        for (name, col, tag, ox, oy, al) in order {
            guard let team = chart.teams.first(where: { $0.team == name }) else { continue }
            let tx = mapX(team.errors_per_set)
            let ty = mapY(team.aces_per_set)
            let ey = mapY(team.expected_aces)

            if showResidualsFor.contains(name) {
                let top = min(ty, ey), bot = max(ty, ey)
                for yy in stride(from: top, to: bot, by: 4) {
                    cv.fillRect(tx - 1, yy, 2, 2, col)
                }
                // Gold dot anchoring curve
                cv.fillRect(tx - 2, ey - 2, 4, 4, NESPal.ink)
                cv.fillRect(tx - 1, ey - 1, 2, 2, VBPal.trendYellow)
            }

            let isBlink = (blinkTeam == name)
            let rad = isBlink ? ((Int(t * 8.0) % 2 == 0) ? dotScale + 3 : dotScale + 2) : (dotScale + 1)
            cv.fillRect(tx - rad - 1, ty - rad - 1, (rad + 1) * 2, (rad + 1) * 2, NESPal.ink)
            cv.fillRect(tx - rad, ty - rad, rad * 2, rad * 2, NESPal.white)
            cv.fillRect(tx - rad + 1, ty - rad + 1, max(2, (rad - 1) * 2), max(2, (rad - 1) * 2), col)

            if isBlink && name == "Texas A&M" {
                cv.drawSprite(crown, x: tx - 5, y: ty - rad - 10, palette: VBPal.crownPal, scale: 1)
            }

            if showTags && showResidualsFor.contains(name) {
                let tw = PixelFont.textWidth(tag, scale: 1) + 6
                let bx: Int
                if al == 0 { bx = min(boxX + boxW - tw - 6, tx + ox) }
                else if al == 2 { bx = max(boxX + 6, tx + ox - tw) }
                else { bx = max(boxX + 8, min(boxX + boxW - tw - 6, tx + ox - tw / 2)) }
                let by = min(pY + pH - 13, max(pY + 2, ty + oy))
                cv.fillRect(bx, by, tw, 11, NESPal.ink)
                cv.fillRect(bx + 1, by + 1, tw - 2, 9, col)
                PixelFont.draw(cv, tag, x: bx + 3, y: by + 2, color: (name == "Texas A&M" ? NESPal.white : NESPal.ink), scale: 1, outline: nil)
            }
        }

        // Crisp axis titles along bottom and left edges (zero overlap with ticks!)
        PixelFont.draw(cv, "ERRORS / SET ->", x: pX + pW / 2, y: boxY + boxH - 13, color: VBPal.trendYellow, scale: 1, outline: nil, align: 1)
        PixelFont.draw(cv, "ACES / SET", x: boxX + 8, y: boxY + 7, color: VBPal.trendYellow, scale: 1, outline: nil, align: 0)
    }
}
