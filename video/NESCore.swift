import Foundation
import AVFoundation
import CoreGraphics
import CoreVideo

// MARK: - True 4× Integer-Scaled NES Framebuffer (270 x 480 -> 1080 x 1920)
// ZERO anti-aliasing blur, ZERO smooth gradients, ZERO frosted glass, crisp #121212 pixel outlines.

public enum NES {
    public static let w: Int = 270
    public static let h: Int = 480
    public static let scale: Int = 4
    public static let outW: Int = 1080
    public static let outH: Int = 1920
    public static let fps: Int32 = 30

    // Safe zones in 270x480 logical pixels (exact 1/4 of 1080x1920 Reels/TikTok/Shorts limits):
    // - Bottom 280px = 70px -> keep interactive HUD/captions <= y=406 (bottom margin >= 74px = 296px!)
    // - Right 120px  = 30px -> keep right-edge captions/HUD <= x=238 (right margin >= 32px = 128px!)
    // - Top status bar ~100px = 25px -> keep headlines/HUD >= y=24
    public static let safeLeft: Int = 8
    public static let safeRight: Int = 238
    public static let safeTop: Int = 24
    public static let safeBottom: Int = 406
}

// MARK: - Little-Endian BGRA (byteOrder32Little | premultipliedFirst)

@inline(__always) public func packColor(_ hex: UInt32, alpha: UInt8 = 255) -> UInt32 {
    let r = (hex >> 16) & 0xFF
    let g = (hex >> 8) & 0xFF
    let b = hex & 0xFF
    if alpha == 255 {
        return (UInt32(255) << 24) | (r << 16) | (g << 8) | b
    }
    let a = UInt32(alpha)
    let pr = (r * a) / 255
    let pg = (g * a) / 255
    let pb = (b * a) / 255
    return (a << 24) | (pr << 16) | (pg << 8) | pb
}

public enum NESPal {
    public static let ink: UInt32         = packColor(0x121212) // crisp pixel outline
    public static let black: UInt32       = packColor(0x0A0C10)
    public static let white: UInt32       = packColor(0xF8F8F8) // chalk / clouds / highlights
    public static let cream: UInt32       = packColor(0xF4EAD0) // classic stadium scoreboard / dialog
    public static let creamShade: UInt32  = packColor(0xDCCBA0)
    public static let wood: UInt32        = packColor(0x9C5A28) // retro scoreboard trim
    public static let woodDark: UInt32    = packColor(0x643414)
    public static let woodLight: UInt32   = packColor(0xC88040)

    // Sunny NES Daytime Sky
    public static let skyTop: UInt32      = packColor(0x3CBCFC)
    public static let skyMid: UInt32      = packColor(0x5C94FC)
    public static let skyLow: UInt32      = packColor(0x98C8FF)
    public static let cloudShade: UInt32  = packColor(0xC8DCF8)

    // Ballpark Turf & Dirt
    public static let grassA: UInt32      = packColor(0x00A800)
    public static let grassB: UInt32      = packColor(0x28B838)
    public static let grassDark: UInt32   = packColor(0x007800)
    public static let grassBright: UInt32 = packColor(0x58D854)
    public static let dirt: UInt32        = packColor(0xD89A5B)
    public static let dirtDark: UInt32    = packColor(0xB47234)
    public static let track: UInt32       = packColor(0xC88040)

    // Classic Green-Chalk Scoreboard & Stadium Concrete
    public static let boardGreen: UInt32  = packColor(0x244630)
    public static let boardDark: UInt32   = packColor(0x183022)
    public static let slotDark: UInt32    = packColor(0x1E2620)
    public static let fenceGreen: UInt32  = packColor(0x106830)
    public static let fenceTop: UInt32    = packColor(0xF8D830) // classic yellow HR line!
    public static let brickA: UInt32      = packColor(0xA84830)
    public static let brickB: UInt32      = packColor(0x883824)
    public static let seatBlue: UInt32    = packColor(0x2858A8)
    public static let seatRed: UInt32     = packColor(0xC82828)

    // Arcade Pops & UI Accents
    public static let gold: UInt32        = packColor(0xF8C828)
    public static let yellow: UInt32      = packColor(0xF8E840)
    public static let emerald: UInt32     = packColor(0x28E070)
    public static let red: UInt32         = packColor(0xE82838)
    public static let coral: UInt32       = packColor(0xF85868)
    public static let sky: UInt32         = packColor(0x38B8F8)
    public static let purple: UInt32      = packColor(0x9858E8)
    public static let orange: UInt32      = packColor(0xFF781F)
    public static let navy: UInt32        = packColor(0x183868)
    public static let gray: UInt32        = packColor(0x7C848C)
    public static let grayLight: UInt32   = packColor(0xC4CCD4)
    public static let skinA: UInt32       = packColor(0xF4B888)
    public static let skinB: UInt32       = packColor(0xC88050)
    public static let skinC: UInt32       = packColor(0x844C2C)
    public static let batWood: UInt32     = packColor(0xE4A858)
    public static let shadow: UInt32      = packColor(0x004800, alpha: 115)
    public static let dirtShadow: UInt32  = packColor(0x6C3C14, alpha: 115)

    // Team Colors
    public static let detOrange: UInt32   = packColor(0xFF781F)
    public static let detNavy: UInt32     = packColor(0x183868)
    public static let cinRed: UInt32      = packColor(0xE82838)
    public static let colPurple: UInt32   = packColor(0x7838C8)
    public static let tbSky: UInt32       = packColor(0x38B8F8)
    public static let milGold: UInt32     = packColor(0xF8C828)
    public static let laaRed: UInt32      = packColor(0xD82828)
    public static let cleRed: UInt32      = packColor(0xD82848)
    public static let houOrange: UInt32   = packColor(0xF86818)
    public static let azTeal: UInt32      = packColor(0x28B8A8)

    public static func token(_ name: String) -> UInt32 {
        switch name.lowercased() {
        case "gold", "yellow", "amber": return gold
        case "emerald", "green", "mint", "positive": return emerald
        case "rose", "coral", "red", "negative": return red
        case "sapphire", "blue", "sky", "cyan": return sky
        case "amethyst", "purple", "violet": return purple
        case "orange": return orange
        case "white", "ivory": return white
        default: return ink
        }
    }
}

// MARK: - Software Pixel Buffer (270x480)

public final class PixelCanvas {
    public let w: Int = NES.w
    public let h: Int = NES.h
    public var px: [UInt32]
    public var shakeX: Int = 0
    public var shakeY: Int = 0

    public init() {
        self.px = [UInt32](repeating: NESPal.skyMid, count: NES.w * NES.h)
    }

    public func clear(_ color: UInt32) {
        for i in 0..<px.count { px[i] = color }
    }

    @inline(__always) public func put(_ x: Int, _ y: Int, _ color: UInt32) {
        let sx = x + shakeX
        let sy = y + shakeY
        if sx < 0 || sx >= w || sy < 0 || sy >= h { return }
        let a = (color >> 24) & 0xFF
        if a == 0 { return }
        if a == 255 {
            px[sy * w + sx] = color
        } else {
            // Simple crisp integer alpha blend (for sprite shadows only)
            let dst = px[sy * w + sx]
            let inv = 255 - a
            let r = ((color >> 16) & 0xFF) + (((dst >> 16) & 0xFF) * inv) / 255
            let g = ((color >> 8) & 0xFF) + (((dst >> 8) & 0xFF) * inv) / 255
            let b = (color & 0xFF) + ((dst & 0xFF) * inv) / 255
            px[sy * w + sx] = (0xFF000000) | (min(255, r) << 16) | (min(255, g) << 8) | min(255, b)
        }
    }

    public func fillRect(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ color: UInt32) {
        if rw <= 0 || rh <= 0 { return }
        let x0 = max(0, x + shakeX), x1 = min(w, x + rw + shakeX)
        let y0 = max(0, y + shakeY), y1 = min(h, y + rh + shakeY)
        if x0 >= x1 || y0 >= y1 { return }
        let a = (color >> 24) & 0xFF
        if a == 255 {
            for yy in y0..<y1 {
                let row = yy * w
                for xx in x0..<x1 { px[row + xx] = color }
            }
        } else {
            for yy in y0..<y1 {
                for xx in x0..<x1 { put(xx - shakeX, yy - shakeY, color) }
            }
        }
    }

    public func strokeRect(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ color: UInt32, thickness: Int = 1) {
        fillRect(x, y, rw, thickness, color)
        fillRect(x, y + rh - thickness, rw, thickness, color)
        fillRect(x, y, thickness, rh, color)
        fillRect(x + rw - thickness, y, thickness, rh, color)
    }

    public func drawLine(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ color: UInt32, thick: Int = 1) {
        var cx = x0, cy = y0
        let dx = abs(x1 - x0), sx = x0 < x1 ? 1 : -1
        let dy = -abs(y1 - y0), sy = y0 < y1 ? 1 : -1
        var err = dx + dy
        while true {
            if thick <= 1 {
                put(cx, cy, color)
            } else {
                fillRect(cx - thick / 2, cy - thick / 2, thick, thick, color)
            }
            if cx == x1 && cy == y1 { break }
            let e2 = 2 * err
            if e2 >= dy { err += dy; cx += sx }
            if e2 <= dx { err += dx; cy += sy }
        }
    }

    public func fillCircle(_ cx: Int, _ cy: Int, _ r: Int, _ color: UInt32) {
        if r <= 0 { put(cx, cy, color); return }
        let r2 = r * r
        for dy in -r...r {
            for dx in -r...r {
                if dx * dx + dy * dy <= r2 {
                    put(cx + dx, cy + dy, color)
                }
            }
        }
    }

    public func fillEllipse(_ cx: Int, _ cy: Int, _ rx: Int, _ ry: Int, _ color: UInt32) {
        guard rx > 0, ry > 0 else { return }
        let rx2 = Double(rx * rx), ry2 = Double(ry * ry)
        for dy in -ry...ry {
            for dx in -rx...rx {
                if Double(dx * dx) / rx2 + Double(dy * dy) / ry2 <= 1.0 {
                    put(cx + dx, cy + dy, color)
                }
            }
        }
    }

    public func fillDiamond(_ cx: Int, _ cy: Int, _ rx: Int, _ ry: Int, _ color: UInt32) {
        guard rx > 0, ry > 0 else { return }
        for dy in -ry...ry {
            let frac = 1.0 - Double(abs(dy)) / Double(ry)
            let hw = Int((Double(rx) * frac).rounded())
            fillRect(cx - hw, cy + dy, hw * 2 + 1, 1, color)
        }
    }

    public func fillTriangle(_ p1: (Int, Int), _ p2: (Int, Int), _ p3: (Int, Int), _ color: UInt32) {
        let minX = min(p1.0, min(p2.0, p3.0)), maxX = max(p1.0, max(p2.0, p3.0))
        let minY = min(p1.1, min(p2.1, p3.1)), maxY = max(p1.1, max(p2.1, p3.1))
        func edge(_ a: (Int, Int), _ b: (Int, Int), _ c: (Int, Int)) -> Int {
            (c.0 - a.0) * (b.1 - a.1) - (c.1 - a.1) * (b.0 - a.0)
        }
        let area = edge(p1, p2, p3)
        if area == 0 { return }
        let neg = area < 0
        for y in minY...maxY {
            for x in minX...maxX {
                let w1 = edge(p1, p2, (x, y))
                let w2 = edge(p2, p3, (x, y))
                let w3 = edge(p3, p1, (x, y))
                if (!neg && w1 >= 0 && w2 >= 0 && w3 >= 0) || (neg && w1 <= 0 && w2 <= 0 && w3 <= 0) {
                    put(x, y, color)
                }
            }
        }
    }

    /// Retro NES chamfered dialog / panel box with crisp #121212 outline + inner highlight bezel
    public func drawPanel(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int,
                          fill: UInt32 = NESPal.cream,
                          border: UInt32 = NESPal.ink,
                          innerTrim: UInt32 = NESPal.white,
                          shadowOffset: Int = 2) {
        if shadowOffset > 0 {
            fillRect(x + shadowOffset, y + shadowOffset + 1, rw - 2, rh - 1, NESPal.ink)
            fillRect(x + shadowOffset + 1, y + shadowOffset, rw - 1, rh - 2, NESPal.ink)
        }
        // Rounded 1px corners
        fillRect(x + 1, y, rw - 2, rh, border)
        fillRect(x, y + 1, rw, rh - 2, border)
        fillRect(x + 2, y + 2, rw - 4, rh - 4, fill)
        // Crisp 1px top/left highlight trim & bottom/right shade
        fillRect(x + 2, y + 2, rw - 4, 1, innerTrim)
        fillRect(x + 2, y + 2, 1, rh - 4, innerTrim)
        fillRect(x + 2, y + rh - 3, rw - 4, 1, border)
    }

    /// Classic wood-framed stadium scoreboard panel
    public func drawScoreboardBox(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, inner: UInt32 = NESPal.boardGreen) {
        fillRect(x + 2, y + 3, rw, rh, NESPal.ink)
        fillRect(x, y, rw, rh, NESPal.ink)
        fillRect(x + 1, y + 1, rw - 2, rh - 2, NESPal.wood)
        fillRect(x + 1, y + 1, rw - 2, 1, NESPal.woodLight)
        fillRect(x + 1, y + rh - 2, rw - 2, 1, NESPal.woodDark)
        fillRect(x + 4, y + 4, rw - 8, rh - 8, NESPal.ink)
        fillRect(x + 5, y + 5, rw - 10, rh - 10, inner)
        // Brass corner rivets
        put(x + 2, y + 2, NESPal.gold); put(x + rw - 3, y + 2, NESPal.gold)
        put(x + 2, y + rh - 3, NESPal.gold); put(x + rw - 3, y + rh - 3, NESPal.gold)
    }

    /// Integer 4x nearest-neighbor blit into a 1080x1920 32BGRA CVPixelBuffer base pointer
    public func blit4x(to dstPtr: UnsafeMutableRawPointer, bytesPerRow: Int, subtleScanline: Bool = false) {
        let outStride = bytesPerRow / 4
        let out = dstPtr.assumingMemoryBound(to: UInt32.self)
        for sy in 0..<h {
            let srcRow = sy * w
            let dy0 = sy * 4
            for r in 0..<4 {
                let dstRow = (dy0 + r) * outStride
                let dim = subtleScanline && r == 3
                for sx in 0..<w {
                    var c = px[srcRow + sx]
                    if dim {
                        // Ultra-light ~4% crisp CRT scanline dim (stays bright & sunny!)
                        let cr = (((c >> 16) & 0xFF) * 244) >> 8
                        let cg = (((c >> 8) & 0xFF) * 244) >> 8
                        let cb = ((c & 0xFF) * 244) >> 8
                        c = 0xFF000000 | (cr << 16) | (cg << 8) | cb
                    }
                    let dx = sx * 4
                    out[dstRow + dx]     = c
                    out[dstRow + dx + 1] = c
                    out[dstRow + dx + 2] = c
                    out[dstRow + dx + 3] = c
                }
            }
        }
    }

    /// Draw an ASCII pixel-art sprite with optional horizontal flip and integer scale
    public func drawSprite(_ rows: [String], x: Int, y: Int, palette: [Character: UInt32], scale: Int = 1, flipX: Bool = false) {
        for (ry, line) in rows.enumerated() {
            let chars = Array(line)
            let n = chars.count
            for rx in 0..<n {
                let ch = flipX ? chars[n - 1 - rx] : chars[rx]
                guard let col = palette[ch] else { continue }
                if scale == 1 {
                    put(x + rx, y + ry, col)
                } else {
                    fillRect(x + rx * scale, y + ry * scale, scale, scale, col)
                }
            }
        }
    }

    // Arcade HP / Power / Stat bar (chunky segmented pixels!)
    public func drawArcadeBar(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, fraction: Double, fill: UInt32, back: UInt32 = NESPal.slotDark, segments: Int = 10) {
        fillRect(x, y, rw, rh, NESPal.ink)
        fillRect(x + 1, y + 1, rw - 2, rh - 2, back)
        let innerW = rw - 2
        let clamped = max(0.0, min(1.0, fraction))
        let fillW = Int((Double(innerW) * clamped).rounded())
        if fillW > 0 {
            fillRect(x + 1, y + 1, fillW, rh - 2, fill)
            // Crisp top specular stripe
            if rh >= 5 { fillRect(x + 1, y + 1, fillW, 1, NESPal.white) }
        }
        if segments > 1 {
            for i in 1..<segments {
                let sx = x + 1 + (innerW * i) / segments
                fillRect(sx, y + 1, 1, rh - 2, NESPal.ink)
            }
        }
    }
}

// MARK: - Crisp Built-In 5x7 Pixel Bitmap Font (Zero CoreText blur or clipping!)

public enum PixelFont {
    // Each character is 7 rows of 5 bits (e.g. "01110")
    static let glyphs: [Character: [String]] = [
        "A": ["01110","10001","10001","11111","10001","10001","10001"],
        "B": ["11110","10001","10001","11110","10001","10001","11110"],
        "C": ["01111","10000","10000","10000","10000","10000","01111"],
        "D": ["11110","10001","10001","10001","10001","10001","11110"],
        "E": ["11111","10000","10000","11110","10000","10000","11111"],
        "F": ["11111","10000","10000","11110","10000","10000","10000"],
        "G": ["01111","10000","10000","10111","10001","10001","01110"],
        "H": ["10001","10001","10001","11111","10001","10001","10001"],
        "I": ["11111","00100","00100","00100","00100","00100","11111"],
        "J": ["00111","00010","00010","00010","10010","10010","01100"],
        "K": ["10001","10010","10100","11000","10100","10010","10001"],
        "L": ["10000","10000","10000","10000","10000","10000","11111"],
        "M": ["10001","11011","10101","10101","10001","10001","10001"],
        "N": ["10001","11001","10101","10011","10001","10001","10001"],
        "O": ["01110","10001","10001","10001","10001","10001","01110"],
        "P": ["11110","10001","10001","11110","10000","10000","10000"],
        "Q": ["01110","10001","10001","10001","10101","10010","01101"],
        "R": ["11110","10001","10001","11110","10100","10010","10001"],
        "S": ["01111","10000","10000","01110","00001","00001","11110"],
        "T": ["11111","00100","00100","00100","00100","00100","00100"],
        "U": ["10001","10001","10001","10001","10001","10001","01110"],
        "V": ["10001","10001","10001","10001","10001","01010","00100"],
        "W": ["10001","10001","10001","10101","10101","11011","10001"],
        "X": ["10001","10001","01010","00100","01010","10001","10001"],
        "Y": ["10001","10001","01010","00100","00100","00100","00100"],
        "Z": ["11111","00001","00010","00100","01000","10000","11111"],
        "0": ["01110","10011","10101","10101","11001","10001","01110"],
        "1": ["00100","01100","00100","00100","00100","00100","01110"],
        "2": ["01110","10001","00001","00110","01000","10000","11111"],
        "3": ["11110","00001","00001","01110","00001","00001","11110"],
        "4": ["00010","00110","01010","10010","11111","00010","00010"],
        "5": ["11111","10000","11110","00001","00001","10001","01110"],
        "6": ["01110","10000","11110","10001","10001","10001","01110"],
        "7": ["11111","00001","00010","00100","01000","01000","01000"],
        "8": ["01110","10001","10001","01110","10001","10001","01110"],
        "9": ["01110","10001","10001","01111","00001","00001","01110"],
        ".": ["00000","00000","00000","00000","00000","01100","01100"],
        ",": ["00000","00000","00000","00000","00110","00100","01000"],
        ":": ["00000","01100","01100","00000","01100","01100","00000"],
        ";": ["00000","01100","01100","00000","01100","00100","01000"],
        "!": ["00100","00100","00100","00100","00100","00000","00100"],
        "?": ["01110","10001","00010","00100","00100","00000","00100"],
        "+": ["00000","00100","00100","11111","00100","00100","00000"],
        "-": ["00000","00000","00000","11111","00000","00000","00000"],
        "−": ["00000","00000","00000","11111","00000","00000","00000"],
        "–": ["00000","00000","00000","11111","00000","00000","00000"],
        "—": ["00000","00000","00000","11111","00000","00000","00000"],
        "=": ["00000","00000","11111","00000","11111","00000","00000"],
        "×": ["00000","10001","01010","00100","01010","10001","00000"],
        "/": ["00001","00010","00010","00100","01000","01000","10000"],
        "%": ["11001","11010","00010","00100","01000","01011","10011"],
        "(": ["00010","00100","01000","01000","01000","00100","00010"],
        ")": ["01000","00100","00010","00010","00010","00100","01000"],
        "'": ["00100","00100","01000","00000","00000","00000","00000"],
        "\"":["01010","01010","00000","00000","00000","00000","00000"],
        "·": ["00000","00000","00000","01100","01100","00000","00000"],
        "•": ["00000","00000","01110","01110","01110","00000","00000"],
        "Δ": ["00100","00100","01010","01010","10001","10001","11111"],
        "ρ": ["00000","01110","10001","10001","11110","10000","10000"],
        "²": ["01100","10010","00100","01000","11110","00000","00000"],
        "°": ["01100","10010","01100","00000","00000","00000","00000"],
        "→": ["00000","00100","00010","11111","00010","00100","00000"],
        "↓": ["00100","00100","00100","10101","01110","00100","00000"],
        "←": ["00000","00100","01000","11111","01000","00100","00000"],
        "↑": ["00100","01110","10101","00100","00100","00100","00100"],
        "#": ["01010","11111","01010","01010","11111","01010","00000"],
        "&": ["01100","10010","10100","01000","10101","10010","01101"],
        "|": ["00100","00100","00100","00100","00100","00100","00100"],
        "≈": ["00000","01001","10110","00000","01001","10110","00000"],
        "~": ["00000","00000","01001","10110","00000","00000","00000"],
        "≠": ["00010","00100","11111","00100","11111","01000","10000"],
        "χ": ["00000","10001","01010","00100","01010","10001","10000"],
        "≥": ["01000","00100","00010","00100","01000","00000","11110"],
        "≤": ["00010","00100","01000","00100","00010","00000","11110"],
        ">": ["10000","01000","00100","00010","00100","01000","10000"],
        "<": ["00001","00010","00100","01000","00100","00010","00001"],
        "★": ["00100","00100","11111","01110","01110","10001","00000"],
        " ": ["00000","00000","00000","00000","00000","00000","00000"],
        // Keep clean lowercase support mapped to crisp small-caps/uppercase or distinct readable glyphs
        "_": ["00000","00000","00000","00000","00000","00000","11111"],
        "$": ["00100","01111","10100","01110","00101","11110","00100"],
    ]

    public static func glyph(_ ch: Character) -> [String] {
        if let g = glyphs[ch] { return g }
        let up = Character(String(ch).uppercased())
        if let g = glyphs[up] { return g }
        return glyphs[" "]!
    }

    public static func textWidth(_ text: String, scale: Int = 1, spacing: Int = 1) -> Int {
        if text.isEmpty { return 0 }
        let n = text.count
        return n * (5 * scale) + max(0, n - 1) * spacing * scale
    }

    public static func draw(
        _ cv: PixelCanvas,
        _ text: String,
        x: Int,
        y: Int,
        color: UInt32,
        scale: Int = 1,
        spacing: Int = 1,
        outline: UInt32? = NESPal.ink,
        shadow: UInt32? = nil,
        align: Int = 0 // 0=left, 1=center, 2=right
    ) {
        let tw = textWidth(text, scale: scale, spacing: spacing)
        var cx = x
        if align == 1 { cx = x - tw / 2 }
        else if align == 2 { cx = x - tw }

        // Pass 1: optional crisp drop shadow or 8-neighbor outline
        if let outC = outline {
            for ch in text {
                let g = glyph(ch)
                for (ry, row) in g.enumerated() {
                    for (rx, bit) in row.enumerated() where bit == "1" {
                        let px0 = cx + rx * scale
                        let py0 = y + ry * scale
                        cv.fillRect(px0 - 1, py0, scale + 2, scale, outC)
                        cv.fillRect(px0, py0 - 1, scale, scale + 2, outC)
                        if scale >= 2 {
                            cv.fillRect(px0 + scale - 1, py0 + scale, scale - 1, 1, outC)
                        }
                    }
                }
                cx += (5 + spacing) * scale
            }
            cx = align == 1 ? x - tw / 2 : (align == 2 ? x - tw : x)
        } else if let shC = shadow {
            for ch in text {
                let g = glyph(ch)
                for (ry, row) in g.enumerated() {
                    for (rx, bit) in row.enumerated() where bit == "1" {
                        cv.fillRect(cx + rx * scale + 1, y + ry * scale + 1, scale, scale, shC)
                    }
                }
                cx += (5 + spacing) * scale
            }
            cx = align == 1 ? x - tw / 2 : (align == 2 ? x - tw : x)
        }

        // Pass 2: crisp foreground glyph bits
        for ch in text {
            let g = glyph(ch)
            for (ry, row) in g.enumerated() {
                for (rx, bit) in row.enumerated() where bit == "1" {
                    cv.fillRect(cx + rx * scale, y + ry * scale, scale, scale, color)
                }
            }
            cx += (5 + spacing) * scale
        }
    }

    public static func drawWrapped(
        _ cv: PixelCanvas,
        _ text: String,
        centerX: Int,
        startY: Int,
        maxWidth: Int,
        color: UInt32,
        scale: Int = 1,
        lineHeight: Int = 10,
        outline: UInt32? = nil,
        shadow: UInt32? = nil
    ) -> Int {
        let words = text.split(separator: " ").map(String.init)
        var lines: [String] = []
        var cur = ""
        for w in words {
            let cand = cur.isEmpty ? w : "\(cur) \(w)"
            if textWidth(cand, scale: scale) <= maxWidth {
                cur = cand
            } else {
                if !cur.isEmpty { lines.append(cur) }
                cur = w
            }
        }
        if !cur.isEmpty { lines.append(cur) }
        for (i, line) in lines.enumerated() {
            draw(cv, line, x: centerX, y: startY + i * lineHeight, color: color, scale: scale, outline: outline, shadow: shadow, align: 1)
        }
        return lines.count
    }
}

// MARK: - Timeline Data Model (from build_audio_nes.py)

public struct NESAccentWord: Decodable {
    public let word: String
    public let color: String
}

public struct NESCaptionChunk: Decodable {
    public let text: String
    public let start: Double
    public let end: Double
}

public struct NESBeat: Decodable {
    public let id: String
    public let index: Int
    public let scene: String
    public let scene_index: Int
    public let scene_title: String
    public let start: Double
    public let vo_start: Double
    public let vo_end: Double
    public let end: Double
    public let vo_duration: Double
    public let pause_after: Double
    public let display_text: String
    public let accent_words: [NESAccentWord]
    public let caption_chunks: [NESCaptionChunk]
    public let sfx: String
}

public struct NESScene: Decodable {
    public let scene_index: Int
    public let scene: String
    public let title: String
    public let start: Double
    public let end: Double
    public let beat_ids: [String]
}

public struct NESTimeline: Decodable {
    public let title: String
    public let vo_mode: String
    public let fps: Int
    public let duration: Double
    public let total_frames: Int
    public let scenes: [NESScene]
    public let beats: [NESBeat]

    public func beat(_ id: String) -> NESBeat? { beats.first(where: { $0.id == id }) }
    public func sceneRange(_ si: Int) -> (Double, Double) {
        if let s = scenes.first(where: { $0.scene_index == si }) { return (s.start, s.end) }
        return (0, duration)
    }
    public func activeCaption(at t: Double) -> (text: String, accents: [NESAccentWord])? {
        for b in beats {
            for c in b.caption_chunks {
                if t >= c.start - 0.03 && t <= c.end + 0.08 {
                    return (c.text, b.accent_words)
                }
            }
        }
        return nil
    }
}

public func loadNESJSON<T: Decodable>(_ path: String, as type: T.Type) throws -> T {
    let data = try Data(contentsOf: URL(fileURLWithPath: path))
    return try JSONDecoder().decode(T.self, from: data)
}

// MARK: - Classic NES RPG Caption Box (Safe Zone: maxY <= 406, maxX <= 238!)

public func drawNESCaptionBox(_ cv: PixelCanvas, timeline: NESTimeline, t: Double) {
    guard let cap = timeline.activeCaption(at: t) else { return }
    let text = cap.text
    // Pick highlight color if any accent word matches chunk
    var txtColor: UInt32 = NESPal.ink
    let low = text.lowercased()
    for a in cap.accents {
        let needle = a.word.lowercased()
        if !needle.isEmpty && low.contains(needle) {
            let tc = NESPal.token(a.color)
            // Keep strong legibility on cream box (dark gold/emerald/blue/red variants!)
            switch a.color.lowercased() {
            case "gold", "yellow": txtColor = packColor(0x9C5A00)
            case "emerald", "green": txtColor = packColor(0x006E2E)
            case "rose", "coral", "red": txtColor = packColor(0xB81828)
            case "sapphire", "blue", "sky": txtColor = packColor(0x0A4A9C)
            case "amethyst", "purple": txtColor = packColor(0x5C22A4)
            default: txtColor = tc
            }
            break
        }
    }

    let boxX = 10
    let boxW = 226 // ends at 236 <= safeRight 238 (clears right 128px TikTok/Reels icons!)
    let scale = 2
    let maxTextW = boxW - 16
    let words = text.split(separator: " ").map(String.init)
    var lines: [String] = []
    var cur = ""
    let useScale = PixelFont.textWidth(text, scale: 2) <= maxTextW ? 2 : (words.count <= 2 && PixelFont.textWidth(text, scale: 1) <= maxTextW ? 1 : 2)
    if useScale == 2 {
        for w in words {
            let cand = cur.isEmpty ? w : "\(cur) \(w)"
            if PixelFont.textWidth(cand, scale: 2) <= maxTextW {
                cur = cand
            } else {
                if !cur.isEmpty { lines.append(cur) }
                cur = w
            }
        }
        if !cur.isEmpty { lines.append(cur) }
    }
    let finalScale = lines.count <= 2 ? 2 : 1
    if finalScale == 1 {
        lines = []
        cur = ""
        for w in words {
            let cand = cur.isEmpty ? w : "\(cur) \(w)"
            if PixelFont.textWidth(cand, scale: 1) <= maxTextW {
                cur = cand
            } else {
                if !cur.isEmpty { lines.append(cur) }
                cur = w
            }
        }
        if !cur.isEmpty { lines.append(cur) }
    }

    let lineH = finalScale == 2 ? 17 : 10
    let textH = lines.count * lineH - (finalScale == 2 ? 3 : 3)
    let boxH = max(30, textH + 14)
    let boxY = 404 - boxH // bottom edge 404 <= 406 (clears bottom 304px of 1920!)

    cv.drawPanel(boxX, boxY, boxW, boxH, fill: NESPal.cream, border: NESPal.ink, innerTrim: NESPal.white, shadowOffset: 2)
    // Little blinking NES advance cursor arrow on bottom-right corner
    if Int(t * 5) % 2 == 0 {
        PixelFont.draw(cv, "↓", x: boxX + boxW - 10, y: boxY + boxH - 10, color: NESPal.red, scale: 1, outline: nil)
    }
    let startY = boxY + (boxH - textH) / 2
    for (i, ln) in lines.enumerated() {
        PixelFont.draw(cv, ln, x: boxX + boxW / 2 - 2, y: startY + i * lineH, color: txtColor, scale: finalScale, outline: nil, align: 1)
    }
    _ = scale
}

// MARK: - Math / Easing Helpers

@inline(__always) public func nClamp(_ x: Double) -> Double { x < 0 ? 0 : (x > 1 ? 1 : x) }
@inline(__always) public func nProg(_ t: Double, _ a: Double, _ b: Double) -> Double {
    guard b > a else { return t >= b ? 1 : 0 }
    return nClamp((t - a) / (b - a))
}
@inline(__always) public func nEaseOut(_ x: Double) -> Double { let c = nClamp(x); return 1 - pow(1 - c, 3) }
@inline(__always) public func nEaseInOut(_ x: Double) -> Double {
    let c = nClamp(x); return c < 0.5 ? 4*c*c*c : 1 - pow(-2*c + 2, 3) / 2
}
@inline(__always) public func nLerp(_ a: Double, _ b: Double, _ u: Double) -> Double { a + (b - a) * u }

// MARK: - Single-Pass AVAssetWriter (4x Integer-Scaled 1080x1920 H.264 + AAC MP4)

public enum NESVideoEncoder {
    public static func render(
        outputPath: String,
        audioWavPath: String,
        duration: Double,
        fps: Int32 = NES.fps,
        videoBitrate: Int = 4_200_000, // crisp sharp pixel edges!
        audioBitrate: Int = 256_000,
        subtleScanline: Bool = false,
        drawFrame: @escaping (_ cv: PixelCanvas, _ t: Double, _ frameIndex: Int) -> Void
    ) throws {
        let outURL = URL(fileURLWithPath: outputPath)
        let fm = FileManager.default
        try fm.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: outputPath) { try fm.removeItem(atPath: outputPath) }

        let writer = try AVAssetWriter(outputURL: outURL, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true

        let vSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: NES.outW,
            AVVideoHeightKey: NES.outH,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: videoBitrate,
                AVVideoMaxKeyFrameIntervalKey: fps,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoAllowFrameReorderingKey: true,
            ],
        ]
        let vInput = AVAssetWriterInput(mediaType: .video, outputSettings: vSettings)
        vInput.expectsMediaDataInRealTime = false
        let pbAttrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferWidthKey as String: NES.outW,
            kCVPixelBufferHeightKey as String: NES.outH,
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vInput, sourcePixelBufferAttributes: pbAttrs)
        writer.add(vInput)

        let audioAsset = AVURLAsset(url: URL(fileURLWithPath: audioWavPath))
        let aTracks = audioAsset.tracks(withMediaType: .audio)
        guard let aTrack = aTracks.first else {
            throw NSError(domain: "NESVideoEncoder", code: 2, userInfo: [NSLocalizedDescriptionKey: "No audio track in \(audioWavPath)"])
        }
        let aReader = try AVAssetReader(asset: audioAsset)
        let aReaderOut = AVAssetReaderTrackOutput(track: aTrack, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: 2,
        ])
        aReader.add(aReaderOut)

        let aSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: audioBitrate,
        ]
        let aInput = AVAssetWriterInput(mediaType: .audio, outputSettings: aSettings)
        aInput.expectsMediaDataInRealTime = false
        writer.add(aInput)

        guard writer.startWriting() else {
            throw writer.error ?? NSError(domain: "NESVideoEncoder", code: 3)
        }
        writer.startSession(atSourceTime: .zero)
        guard aReader.startReading() else {
            throw aReader.error ?? NSError(domain: "NESVideoEncoder", code: 4)
        }

        let totalFrames = Int(ceil(duration * Double(fps)))
        let vQueue = DispatchQueue(label: "nes.video.encode")
        let aQueue = DispatchQueue(label: "nes.audio.encode")
        let group = DispatchGroup()
        let canvas = PixelCanvas()

        group.enter()
        var frameIdx = 0
        vInput.requestMediaDataWhenReady(on: vQueue) {
            while vInput.isReadyForMoreMediaData && frameIdx < totalFrames {
                autoreleasepool {
                    var pbOpt: CVPixelBuffer?
                    CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pbOpt)
                    if let pb = pbOpt {
                        let t = Double(frameIdx) / Double(fps)
                        canvas.shakeX = 0; canvas.shakeY = 0
                        drawFrame(canvas, t, frameIdx)
                        CVPixelBufferLockBaseAddress(pb, [])
                        if let base = CVPixelBufferGetBaseAddress(pb) {
                            canvas.blit4x(to: base, bytesPerRow: CVPixelBufferGetBytesPerRow(pb), subtleScanline: subtleScanline)
                        }
                        CVPixelBufferUnlockBaseAddress(pb, [])
                        adaptor.append(pb, withPresentationTime: CMTime(value: Int64(frameIdx), timescale: fps))
                    }
                    if frameIdx % 150 == 0 || frameIdx == totalFrames - 1 {
                        print(String(format: "[nes-render] frame %d/%d (%.0f%%)", frameIdx + 1, totalFrames,
                                     Double(frameIdx + 1) / Double(totalFrames) * 100.0))
                        fflush(stdout)
                    }
                    frameIdx += 1
                }
            }
            if frameIdx >= totalFrames {
                vInput.markAsFinished()
                group.leave()
            }
        }

        group.enter()
        aInput.requestMediaDataWhenReady(on: aQueue) {
            while aInput.isReadyForMoreMediaData {
                if let sample = aReaderOut.copyNextSampleBuffer() {
                    aInput.append(sample)
                } else {
                    aInput.markAsFinished()
                    group.leave()
                    break
                }
            }
        }

        group.wait()
        let sem = DispatchSemaphore(value: 0)
        writer.finishWriting { sem.signal() }
        sem.wait()
        if writer.status != .completed {
            throw writer.error ?? NSError(domain: "NESVideoEncoder", code: 5)
        }
        print("[nes-render] completed \(outputPath)")
    }
}
