import AppKit

/// The drawings, as SVG on a 220 × 176 canvas shown smaller. AppKit renders SVG itself.
@MainActor
enum Art {
    static let canvas = CGSize(width: 220, height: 176)
    static let scale = 0.82
    static let iconScale = 0.25
    static let size = CGSize(width: canvas.width * scale, height: canvas.height * scale)

    static let pan = image("""
        <path d="M172 96L212 84Q219 83 219 89Q219 94 213 96L176 110Z" fill="#4a4a54"/>
        <path d="M18 104C22 132 48 146 100 146C152 146 178 132 182 104Z" fill="#303037"/>
        <ellipse cx="100" cy="104" rx="83" ry="33" fill="#53535d"/>
        <ellipse cx="100" cy="106" rx="75" ry="27" fill="#1c1c20"/>
        <path d="M34 98C46 84 78 78 104 79" stroke="#77777f" stroke-width="2" stroke-linecap="round" fill="none"/>
        """)

    static func white(_ t: Double) -> NSImage { image(whitePart(t)) }

    static func yolk(_ t: Double, _ stage: Pan.Stage) -> NSImage { image(yolkPart(t, stage, line: 2.6)) }

    /// Just the egg, for the menu bar. The face is drawn bigger so it still reads, and
    /// the outline keeps it clear of both light and dark bars.
    /// The dot means it needs something.
    static func icon(_ t: Double, _ stage: Pan.Stage, lean: Int, dot: Bool = false) -> NSImage {
        image("""
            <g transform="rotate(\(lean * 7) 101 112)">
            <path d="\(whiteShape)" fill="none" stroke="\(t > 0.7 ? "#fff" : "#000")" stroke-opacity=".35" stroke-width="\(8 + t * 4)"/>
            \(whitePart(t))
            <g transform="translate(-28 -28) scale(1.27)">\(yolkPart(t, stage, line: 3.4))</g></g>
            \(dot ? "<circle cx='151' cy='71' r='15' fill='#ff3b30' stroke='#fff' stroke-width='4'/>" : "")
            """, canvas: CGRect(x: 36, y: 54, width: 132, height: 80), scale: iconScale)
    }

    private static let whiteShape = "M44 106C38 94 52 86 66 88C76 78 98 80 108 84C124 78 146 84 150 94C166 98 162 112 148 114C142 124 120 122 110 125C92 131 78 124 70 121C54 124 44 116 44 106Z"

    private static func whitePart(_ t: Double) -> String {
        """
        <path d="\(whiteShape)" fill="\(blend([0xfffdf6, 0xfff9e8, 0xfae8c4, 0xba8a54, 0x2c201a], t))"
          stroke="\(blend([0xf0eadc, 0xecd6aa, 0xc48a46, 0x6e4222, 0x16100e], t))" stroke-width="\(2 + t * 5)" stroke-linejoin="round"/>
        """
    }

    private static func yolkPart(_ t: Double, _ stage: Pan.Stage, line: Double) -> String {
        """
        <path d="M70 100C70 78 82 68 99 68C116 68 128 78 128 100C128 109 114 113 99 113C84 113 70 109 70 100Z"
          fill="\(blend([0xffc41c, 0xffb40a, 0xf8960a, 0xce6210, 0x34241c], t))"/>
        <path d="M79 85C82 78 87 75 93 74" stroke="#fff" stroke-opacity="\(0.75 * (1 - t))" stroke-width="4" stroke-linecap="round" fill="none"/>
        <g stroke="\(stage == .fried ? "#e9ddd0" : "#43260a")" stroke-width="\(line)" stroke-linecap="round" stroke-linejoin="round" fill="none">\(face(stage))</g>
        """
    }

    private static func face(_ stage: Pan.Stage) -> String {
        func eyes(_ r: Double, _ pupil: Double) -> String {
            [86, 112].map {
                "<circle cx='\($0)' cy='90' r='\(r)' fill='#fff' stroke-width='1.6'/><circle cx='\($0)' cy='90' r='\(pupil)' fill='#43260a' stroke='none'/>"
            }.joined() + "<path d='M123 76q5 7 0 9q-5-2 0-9Z' fill='#8fd3ff' stroke='none'/>"
        }
        switch stage {
        case .fresh: return "<path d='M83 92q4-4 8 0M107 92q4-4 8 0M94 98q5 5 10 0'/>"
        case .warm: return "<path d='M87 91h.01M111 91h.01' stroke-width='5.6'/><path d='M94 100h10'/>"
        case .sizzling: return eyes(5.6, 2.5) + "<ellipse cx='99' cy='102' rx='2.4' ry='2' fill='#43260a'/>"
        case .crispy: return eyes(7.5, 1.9) + "<path d='M92 101q7-5 14 0q1 8-7 8t-7-8Z' fill='#43260a'/>"
        case .fried: return "<path d='M82 86l9 9m0-9l-9 9M107 86l9 9m0-9l-9 9M91 104q4-4 8 0t8 0'/>"
        }
    }

    private static func image(_ body: String, canvas: CGRect = CGRect(origin: .zero, size: canvas), scale: Double = scale) -> NSImage {
        let box = "\(canvas.minX) \(canvas.minY) \(canvas.width) \(canvas.height)"
        let svg = "<svg xmlns='http://www.w3.org/2000/svg' width='\(canvas.width * scale)' height='\(canvas.height * scale)' viewBox='\(box)'>\(body)</svg>"
        return NSImage(data: Data(svg.utf8)) ?? NSImage(size: size)
    }

    /// The colour an app icon reads as, bright enough for a dark card.
    static func tint(_ icon: NSImage) -> NSColor {
        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let image = icon.cgImage(forProposedRect: nil, context: nil, hints: nil),
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return .white }
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        var (red, green, blue, total) = (0.0, 0.0, 0.0, 0.0)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let (r, g, b) = (Double(pixels[i]) / 255, Double(pixels[i + 1]) / 255, Double(pixels[i + 2]) / 255)
            // Vivid pixels decide, so a logo beats its background.
            let weight = pow(max(r, g, b) - min(r, g, b), 2) + 0.001
            (red, green, blue, total) = (red + r * weight, green + g * weight, blue + b * weight, total + weight)
        }
        let mean = NSColor(srgbRed: red / total, green: green / total, blue: blue / total, alpha: 1)
        // Black and white icons have no colour to find.
        if mean.saturationComponent < 0.12 { return NSColor(white: 0.78, alpha: 1) }
        return NSColor(hue: mean.hueComponent, saturation: min(0.75, mean.saturationComponent), brightness: 0.95, alpha: 1)
    }

    /// Blends evenly spaced colours; `t` runs from 0 to 1.
    private static func blend(_ colors: [Int], _ t: Double) -> String {
        let at = min(0.9999, max(0, t)) * Double(colors.count - 1)
        let (from, to, part) = (colors[Int(at)], colors[Int(at) + 1], at.truncatingRemainder(dividingBy: 1))
        return "#" + [16, 8, 0].map { shift in
            let (a, b) = (Double(from >> shift & 255), Double(to >> shift & 255))
            return String(format: "%02x", Int(a + (b - a) * part))
        }.joined()
    }

    /// One lumpy puff of smoke, built from overlapping soft blobs.
    static let puff: CGImage? = {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let draw = CGContext(data: nil, width: 192, height: 192, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        for _ in 0..<16 {
            let (angle, away, r) = (Double.random(in: 0...6.3), Double.random(in: 0...42), Double.random(in: 22...50))
            let at = CGPoint(x: 96 + cos(angle) * away, y: 96 + sin(angle) * away)
            let shade = Double.random(in: 0.4...0.62)
            let ends = [0.3, 0].map { CGColor(red: shade, green: shade * 0.985, blue: shade * 0.97, alpha: $0) }
            guard let fade = CGGradient(colorsSpace: space, colors: ends as CFArray, locations: nil) else { continue }
            draw.drawRadialGradient(fade, startCenter: at, startRadius: 0, endCenter: at, endRadius: r, options: [])
        }
        return draw.makeImage()
    }()
}
