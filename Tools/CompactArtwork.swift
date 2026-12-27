// Build-time only. iconutil re-encodes PNGs, so compress them after packing.
// Keep all ten icon resolutions and verify decoded sRGB pixels byte for byte.
import CoreGraphics
import Foundation
import ImageIO

func pixels(_ png: Data) -> Data {
    let source = CGImageSourceCreateWithData(png as CFData, nil)!
    let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    let context = CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return Data(bytes: context.data!, count: context.bytesPerRow * context.height)
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let scratch = root.appendingPathComponent(".build")
var cache: [Data: Data] = [:]
@MainActor func compress(_ image: Data) throws -> Data {
    if let previous = cache[image] { return previous }
    let input = scratch.appendingPathComponent("raw.png")
    let output = scratch.appendingPathComponent("compact.png")
    try image.write(to: input, options: .atomic)
    let command = Process()
    command.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
    command.arguments = ["pngcrush", "-q", "-m", "0", input.path, output.path]
    try command.run()
    command.waitUntilExit()
    precondition(command.terminationStatus == 0)
    let result = try Data(contentsOf: output)
    precondition(pixels(result) == pixels(image), "Compression changed the decoded image")
    cache[image] = result.count < image.count ? result : image
    return cache[image]!
}

func bytes(_ count: Int) -> Data {
    withUnsafeBytes(of: UInt32(count).bigEndian) { Data($0) }
}

let png: [UInt8] = [137, 80, 78, 71, 13, 10, 26, 10]
let icon = try Data(contentsOf: scratch.appendingPathComponent("Inkbar.icns"))
precondition(icon.starts(with: "icns".utf8))
var offset = 8
var packed = Data(icon.prefix(8))
while offset < icon.count {
    let type = icon[offset..<offset + 4]
    let length = icon[offset + 4..<offset + 8].reduce(0) { ($0 << 8) | Int($1) }
    precondition(length >= 8 && offset + length <= icon.count)
    // Only process iconutil's flat chunk layout. A table of contents would also need new lengths.
    precondition(!type.elementsEqual("TOC ".utf8))
    let original = icon.subdata(in: offset + 8..<offset + length)
    let data = original.starts(with: png) ? try compress(original) : original
    packed.append(type)
    packed.append(bytes(data.count + 8))
    packed.append(data)
    offset += length
}
packed.replaceSubrange(4..<8, with: bytes(packed.count))
let scene = try compress(Data(contentsOf: scratch.appendingPathComponent("Dusk@2x.png")))
try scene.write(to: root.appendingPathComponent("Resources/Dusk@2x.png"), options: .atomic)
try packed.write(to: root.appendingPathComponent("Resources/Inkbar.icns"), options: .atomic)
print("All PNG checks passed. Icon \(packed.count) bytes, scene \(scene.count) bytes.")
