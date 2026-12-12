import AppKit
// Lifts the coastline strokes off the icon's cream tile (colour-to-alpha) and splits them into two
// transparent layers the app draws in its sidebar: the green ridge and the blue waves.
//   swift scripts/make_coast_layers.swift Resources/brand/GigSur-1024.png Resources
let src = NSImage(contentsOfFile: CommandLine.arguments[1])!
let outDir = CommandLine.arguments[2]
var rect = CGRect(origin: .zero, size: src.size)
let cg = src.cgImage(forProposedRect: &rect, context: nil, hints: nil)!
let w = cg.width, h = cg.height
var px = [UInt8](repeating: 0, count: w * h * 4)
let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

// Background: the tile's cream, sampled from the middle of the top edge of the tile.
let bi = ((h / 12) * w + w / 2) * 4
let bg = [Double(px[bi]), Double(px[bi + 1]), Double(px[bi + 2])].map { $0 / 255 }

var ridge = [UInt8](repeating: 0, count: w * h * 4), waves = ridge
var minX = w, minY = h, maxX = 0, maxY = 0
for y in 0..<h { for x in 0..<w {
    let i = (y * w + x) * 4
    let c = [Double(px[i]), Double(px[i + 1]), Double(px[i + 2])].map { $0 / 255 }
    // GIMP-style colour to alpha against the cream.
    var a = 0.0
    for k in 0..<3 { a = max(a, c[k] < bg[k] ? (bg[k] - c[k]) / bg[k] : (c[k] - bg[k]) / max(1 - bg[k], 0.001)) }
    if a < 0.06 { continue }                      // paper texture and the tile edge stay transparent
    a = min(1, a)
    let f = (0..<3).map { min(1, max(0, (c[$0] - (1 - a) * bg[$0]) / a)) }
    // The strokes are strongly coloured; the tile's edge shadow and paper grain are grey. Skip those.
    if (f.max()! - f.min()!) < 0.35 { continue }
    let isRidge = f[1] > f[2]                     // green wins over blue → the hill
    let o = Double(255)
    // store premultiplied
    let out: [UInt8] = [UInt8(f[0] * a * o), UInt8(f[1] * a * o), UInt8(f[2] * a * o), UInt8(a * o)]
    for k in 0..<4 { if isRidge { ridge[i + k] = out[k] } else { waves[i + k] = out[k] } }
    if a > 0.3 { minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y) }
}}
// Crop both layers to the strokes' shared bounding box (plus a little room for the wave motion).
let pad = 24
let crop = CGRect(x: max(0, minX - pad), y: max(0, minY - pad),
                  width: min(w, maxX + pad) - max(0, minX - pad), height: min(h, maxY + pad) - max(0, minY - pad))
func save(_ buf: inout [UInt8], _ name: String) {
    let c = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let full = c.makeImage()!
    // CGContext rows start at the top here (we filled the buffer from a draw), so crop in the same space.
    let part = full.cropping(to: crop)!
    let rep = NSBitmapImageRep(cgImage: part)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(outDir)/\(name)"))
}
save(&ridge, "coast-ridge.png")
save(&waves, "coast-waves.png")
print("layers \(Int(crop.width))×\(Int(crop.height)) from \(w)×\(h)")
