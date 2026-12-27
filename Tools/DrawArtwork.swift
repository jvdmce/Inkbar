// Build-time artwork. Only the two finished resources go into the application bundle.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

private let space = CGColorSpace(name: CGColorSpace.sRGB)!

private func color(_ rgb: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        colorSpace: space,
        components: [
            CGFloat(rgb >> 16 & 255) / 255, CGFloat(rgb >> 8 & 255) / 255,
            CGFloat(rgb & 255) / 255, alpha,
        ])!
}

typealias Point = (CGFloat, CGFloat)
private func p(_ point: Point) -> CGPoint { CGPoint(x: point.0, y: point.1) }

private struct Canvas {
    let c: CGContext

    func gradient(_ stops: [(CGFloat, CGColor)], _ from: Point, _ to: Point, radius: CGFloat? = nil) {
        let gradient = CGGradient(
            colorsSpace: space, colors: stops.map { $0.1 } as CFArray,
            locations: stops.map { $0.0 })!
        if let radius {
            c.drawRadialGradient(
                gradient, startCenter: p(from), startRadius: 0,
                endCenter: p(to), endRadius: radius, options: [])
        } else {
            c.drawLinearGradient(
                gradient, start: p(from), end: p(to),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }

    func disk(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ fill: CGColor) {
        c.setFillColor(fill)
        c.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    func path(_ points: [Point], _ fill: CGColor) {
        c.beginPath()
        c.addLines(between: points.map(p))
        c.closePath()
        c.setFillColor(fill)
        c.fillPath()
    }

    func ridge(_ peaks: [Point], _ bottom: CGFloat, _ value: Int, _ jitter: CGFloat = 0.6) {
        var outline = [Point]()
        var rng = RandomStream(seed: UInt32(value))
        for (a, b) in zip(peaks, peaks.dropFirst()) {
            let count = max(1, Int((b.0 - a.0) * 2))
            for i in 0..<count {
                let t = CGFloat(i) / CGFloat(count)
                let x = a.0 + (b.0 - a.0) * t
                let y = a.1 + (b.1 - a.1) * t + (rng.unit() - 0.5) * jitter
                outline.append((x, y))
            }
        }
        let last = peaks.last!
        path(outline + [last, (last.0, bottom), (peaks[0].0, bottom)], color(value))
    }
}

private struct RandomStream {
    var seed: UInt32
    mutating func unit() -> CGFloat {
        seed = 1664525 &* seed &+ 1013904223
        return CGFloat(seed) / CGFloat(UInt32.max)
    }
}

private func landscape(_ a: Canvas) {
    var rng = RandomStream(seed: 77)
    a.gradient(
        [
            (0, color(0x102461)), (0.32, color(0x414fc0)), (0.58, color(0x9284ef)),
            (0.76, color(0xf49fc2)), (0.93, color(0xffcf9a)), (1, color(0xffe6b6)),
        ],
        (108, 0), (103, 78))
    a.gradient(
        [
            (0, color(0xffda9f, 0.94)), (0.22, color(0xffad83, 0.66)),
            (0.5, color(0xff879c, 0.26)), (1, color(0x9a65e7, 0)),
        ],
        (191, 72), (191, 72), radius: 90)
    for _ in 0..<125 {
        let x = rng.unit() * 300, y = rng.unit() * 48, r = rng.unit() * 0.43 + 0.16
        a.disk(x, y, r, color(0xfafcff, (1 - y / 55) * rng.unit() * 0.95))
    }
    for (x, y) in [(45.0, 31.0), (126, 38), (265, 30), (164, 23)] {
        a.path(
            [
                (x - 1.6, y), (x - 0.32, y - 0.26), (x, y - 1.9), (x + 0.32, y - 0.26),
                (x + 1.6, y), (x + 0.32, y + 0.26), (x, y + 1.9), (x - 0.32, y + 0.26),
            ], color(0xfffbff, 0.84))
    }
    a.gradient(
        [(0, color(0xfff6b8, 0.84)), (0.33, color(0xffdd9d, 0.33)), (1, color(0xffc19b, 0))],
        (196, 60), (196, 60), radius: 27)
    a.disk(196, 60, 8.3, color(0xfff8d7))
    // Thin cloud banks catch light on their lower edges.
    a.path([(89, 49), (110, 47.8), (117, 48.4), (138, 49.2), (112, 49.5)], color(0xffdfd2, 0.32))
    a.path([(212, 51), (235, 49.3), (248, 50.4), (261, 51)], color(0xffd5cd, 0.49))
    a.path([(145, 54), (163, 53.4), (180, 54.2)], color(0xffcfbd, 0.37))
    a.ridge(
        [
            (0, 63), (118, 62), (135, 66), (141, 63), (146, 64), (154, 60), (157, 62), (161, 61),
            (167, 65), (175, 68), (183, 66), (190, 70), (207, 68), (217, 61), (225, 63), (237, 57),
            (245, 63), (270, 59), (300, 66),
        ], 80, 0xb47eba, 0.85)
    a.ridge(
        [
            (0, 61), (50, 56), (81, 62), (97, 53), (104, 56), (107, 54), (114, 60), (118, 57), (124, 58),
            (135, 66), (149, 68), (159, 65), (169, 71), (179, 70), (193, 74), (204, 70), (212, 69),
            (218, 65), (221, 66), (232, 58), (239, 61), (244, 55), (255, 60), (280, 50), (300, 55),
        ],
        81, 0x7461bb, 0.92)
    a.path([(97, 53), (104, 56), (107, 54), (114, 60), (107, 57.5), (104, 61), (104, 58)], color(0xf4a4b9, 0.75))
    a.ridge(
        [
            (0, 45), (8, 46), (15, 51), (24, 49), (38, 54), (49, 47), (52, 48), (61, 40), (68, 36), (74, 41),
            (78, 42), (83, 49), (89, 47), (101, 58), (105, 58), (115, 64), (130, 65), (138, 70), (153, 72),
            (157, 71), (168, 74), (178, 75), (188, 78),
        ], 81, 0x423e9c, 1)
    a.path(
        [
            (45, 50), (61, 40), (68, 35.9), (74, 41), (78, 42), (83, 49), (78, 46), (76, 47), (73, 43),
            (68.5, 41), (66, 44), (66.5, 40.5), (63, 43), (60, 42.4), (55, 47), (53, 47.5),
        ], color(0xc8bcff, 0.87))
    a.path([(68, 36), (74.2, 41), (78, 42), (83, 49), (78, 46), (75, 45), (72, 42)], color(0xffcbcf, 0.95))
    a.path([(69, 42), (75, 46), (79, 49), (84, 55), (79, 53), (75, 49)], color(0x8271cd))
    a.path([(89, 47), (101, 58), (96, 55), (93, 55), (87, 49)], color(0xd097cf, 0.8))
    a.ridge(
        [
            (179, 78), (197, 76), (208, 73), (215, 73), (228, 68), (235, 68), (245, 62), (251, 60), (258, 53),
            (262, 53), (268, 49), (271, 51), (280, 42), (284, 45), (288, 44), (293, 50), (300, 48),
        ],
        82, 0x48429c, 0.92)
    a.path([(268, 55), (280, 42), (284, 45), (288, 44), (285, 48), (280, 46), (276, 51)], color(0xd59cd1))
    a.ridge(
        [
            (0, 52), (8, 53), (19, 58), (26, 60), (32, 58), (41, 60), (53, 65), (58, 64), (67, 59),
            (75, 57), (86, 64), (97, 66), (116, 72), (123, 71), (133, 74), (145, 76), (162, 78),
        ], 81, 0x2a2a76)
    a.ridge([(202, 78), (226, 76), (243, 70), (254, 71), (269, 61), (276, 59), (289, 54), (300, 56)], 81, 0x27296e)
    a.c.saveGState()
    a.c.clip(to: CGRect(x: 0, y: 78, width: 300, height: 26))
    a.gradient([(0, color(0xc8afe7)), (0.26, color(0x9186e6)), (1, color(0x494bb4))], (160, 78), (160, 105))
    a.gradient(
        [(0, color(0xffca9f)), (0.38, color(0xfd9eb6, 0.8)), (1, color(0xf596d2, 0))],
        (196, 75), (196, 75), radius: 45)
    for _ in 0..<230 {
        let x = rng.unit() * 300, y = 78 + rng.unit() * 26, length = 1 + 16 * rng.unit()
        a.path([(x - length, y), (x, y - 0.25), (x + length, y), (x, y + 0.25)], color(0x302073, rng.unit() * 0.28))
    }
    for _ in 0..<65 {
        let y = rng.unit() * 26, x = 196 + (rng.unit() - 0.5) * (y + 8), length = 0.4 + rng.unit() * 6
        a.path(
            [(x - length, 78 + y), (x, 77.7 + y), (x + length, 78 + y), (x, 78.34 + y)], color(0xfff4bf, 0.86 - y / 38))
    }
    a.c.restoreGState()
    a.ridge(
        [(0, 50), (18, 58), (29, 65), (44, 67), (59, 73), (80, 76), (96, 79), (119, 81), (132, 83)],
        84, 0x161b55, 1.3)
    a.path([(0, 82), (132, 84), (87, 85), (58, 90), (0, 92)], color(0x252975, 0.76))
    a.ridge([(219, 87), (235, 84), (256, 78), (268, 74), (288, 66), (300, 65)], 89, 0x131b4d, 1.4)
    a.path([(218, 88), (300, 86), (300, 100), (252, 92)], color(0x192258, 0.9))
    // Near banks, with individual spruce silhouettes.
    a.path([(0, 72), (26, 78), (64, 93), (94, 97), (111, 104), (0, 104)], color(0x090f34))
    a.path([(252, 104), (275, 96), (300, 83), (300, 104)], color(0x080e33))
    for bank in 0...1 {
        for _ in 0..<124 {
            let d = rng.unit() * (bank == 0 ? 93 : 52)
            let x = bank == 0 ? d : 300 - d
            let y = bank == 0 ? 73 + d * 0.29 : 86 + d * 0.41
            let h = 2 + rng.unit() * rng.unit() * (bank == 0 ? 24 : 20) * (1 - d / 106)
            for i in 0..<4 {
                let k = CGFloat(i), width = h * (0.058 + k * 0.024)
                a.path(
                    [
                        (x - width, y - h * (0.64 - 0.22 * k)), (x, y - h * (1 - 0.19 * k)),
                        (x + width, y - h * (0.64 - 0.22 * k)),
                    ], color(0x090f34))
            }
        }
    }
}

private func icon(_ a: Canvas) {
    let c = a.c
    let box = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: box, cornerWidth: 188, cornerHeight: 188, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -19), blur: 32, color: color(0x080f34, 0.30))
    c.addPath(shape)
    c.setFillColor(color(0x171632))
    c.fillPath()
    c.restoreGState()
    c.addPath(shape)
    c.clip()
    a.gradient(
        [
            (0, color(0x15248b)), (0.36, color(0x3c4cd6)), (0.74, color(0x9775ff)),
            (1, color(0xffadba)),
        ], (270, 280), (762, 880))
    a.gradient(
        [(0, color(0xffd0a2)), (0.38, color(0xfe95a4, 0.73)), (1, color(0xb048b7, 0))],
        (815, 811), (815, 811), radius: 542)
    a.path(
        [(99, 521), (199, 556), (312, 647), (395, 663), (680, 819), (925, 735), (925, 930), (99, 930)],
        color(0x202679, 0.48))
    a.path(
        [
            (99, 742), (202, 752), (345, 715), (485, 740), (614, 764), (781, 690), (851, 700), (925, 655),
            (925, 930), (99, 930),
        ], color(0x2c258a, 0.57))
    a.path(
        [(99, 654), (228, 715), (347, 783), (538, 822), (725, 837), (925, 771), (925, 930), (99, 930)],
        color(0x141757, 0.86))
    a.path(
        [
            (99, 828), (204, 815), (292, 823), (524, 832), (712, 797), (841, 743), (925, 719), (925, 930),
            (99, 930),
        ], color(0x0b123a))
    let drop = CGMutablePath()
    drop.move(to: CGPoint(x: 527, y: 326))
    drop.addCurve(to: CGPoint(x: 707, y: 605), control1: CGPoint(x: 566, y: 389), control2: CGPoint(x: 707, y: 505))
    drop.addCurve(to: CGPoint(x: 512, y: 794), control1: CGPoint(x: 707, y: 719), control2: CGPoint(x: 626, y: 794))
    drop.addCurve(to: CGPoint(x: 317, y: 605), control1: CGPoint(x: 398, y: 794), control2: CGPoint(x: 317, y: 719))
    drop.addCurve(to: CGPoint(x: 497, y: 326), control1: CGPoint(x: 317, y: 505), control2: CGPoint(x: 458, y: 389))
    drop.addQuadCurve(to: CGPoint(x: 527, y: 326), control: CGPoint(x: 512, y: 302))
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -15), blur: 33, color: color(0x111154, 0.49))
    c.addPath(drop)
    c.setFillColor(color(0xdddfff))
    c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(drop)
    c.clip()
    a.gradient([(0, color(0xffffff)), (0.6, color(0xf6faff)), (1, color(0xc9d2ff))], (412, 412), (600, 770))
    a.gradient([(0, color(0xffe1e4, 0.93)), (1, color(0xffe4e6, 0))], (700, 675), (700, 675), radius: 244)
    c.restoreGState()
    c.addPath(drop)
    c.setStrokeColor(color(0xffffff, 0.87))
    c.setLineWidth(4)
    c.strokePath()
    c.saveGState()
    c.clip(to: CGRect(x: 100, y: 100, width: 824, height: 158))
    a.gradient([(0, color(0x282837)), (1, color(0x05050d))], (350, 92), (350, 258))
    for x in [CGFloat(237), 300, 363] { a.disk(x, 185, 18, color(0xffffff, 0.96)) }
    c.restoreGState()
    c.addPath(shape)
    c.setLineWidth(10)
    c.setStrokeColor(color(0xffffff, 0.18))
    c.strokePath()
}

private func render(_ url: URL, width: Int, height: Int, scale: CGFloat, draw: (Canvas) -> Void) {
    let w = Int(CGFloat(width) * scale), h = Int(CGFloat(height) * scale)
    // Drawing these smooth gradients at higher precision avoids storing dithering noise.
    // Quantize once and keep alpha premultiplied for the AppKit bitmap.
    let format = CGImageAlphaInfo.premultipliedLast.rawValue
    let high = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 16, bytesPerRow: w * 8, space: space,
        bitmapInfo: format | CGBitmapInfo.byteOrder16Little.rawValue)!
    high.translateBy(x: 0, y: CGFloat(h))
    high.scaleBy(x: scale, y: -scale)
    draw(Canvas(c: high))
    let c = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
        bitmapInfo: format)!
    let from = high.data!.assumingMemoryBound(to: UInt16.self)
    let to = c.data!.assumingMemoryBound(to: UInt8.self)
    for i in 0..<(w * h * 4) { to[i] = UInt8((Int(from[i]) + 128) / 257) }
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, c.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(dest))
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let folder = root.appendingPathComponent(".build/Inkbar.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for multiplier in [1, 2] {
        let name = "icon_\(size)x\(size)\(multiplier == 1 ? "" : "@2x").png"
        render(
            folder.appendingPathComponent(name), width: 1024, height: 1024,
            scale: CGFloat(size * multiplier) / 1024, draw: icon)
    }
}
render(root.appendingPathComponent(".build/Dusk@2x.png"), width: 300, height: 104, scale: 2, draw: landscape)
