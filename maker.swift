import AppKit
import CoreImage
import ImageIO
import Vision

var opts: [String: String] = [:]
var argv = Array(CommandLine.arguments.dropFirst())
while argv.count > 1 { opts[argv[0]] = argv[1]; argv.removeFirst(2) }
func fail(_ s: String) -> Never { FileHandle.standardError.write((s + "\n").data(using: .utf8)!); exit(2) }
guard let input = opts["--in"], let out = opts["--out"] else { fail("usage: maker --in PICTURE --out FOLDER [--eyes auto|none|x,y,x,y] [--mouth yes|no] [--grid pet]") }
let side = 480, S = CGFloat(side), rgb = CGColorSpace(name: CGColorSpace.sRGB)!

func canvas(_ w: Int, _ h: Int) -> CGContext {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}
func write(_ image: CGImage, _ path: String) {
    let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(d, image, nil)
    if !CGImageDestinationFinalize(d) { fail("cannot write \(path)") }
}
func folder(_ name: String) -> String {
    let p = out + "/" + name
    try? FileManager.default.removeItem(atPath: p)
    try! FileManager.default.createDirectory(atPath: p, withIntermediateDirectories: true)
    return p
}
guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: input) as CFURL, nil),
      let photo = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: opts["--grid"] == nil ? 1400 : 4000] as CFDictionary)
else { fail("cannot read \(input) as a picture") }

struct Mask {
    let w: Int, h: Int, a: [UInt8]
    init(_ image: CGImage) {
        w = image.width; h = image.height
        let c = canvas(w, h)
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let p = c.data!.assumingMemoryBound(to: UInt8.self)
        a = (0..<(w * h)).map { p[$0 * 4 + 3] }
    }
    var box: CGRect? {
        var x0 = w, x1 = -1, y0 = h, y1 = -1
        for y in 0..<h { for x in 0..<w where a[y * w + x] > 40 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }
        return x1 < 0 ? nil : CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)
    }
    func span(_ y: Int) -> (CGFloat, CGFloat)? {
        var best = (0, -1), start = -1
        for x in 0...w {
            let on = x < w && a[y * w + x] > 40
            if on && start < 0 { start = x }
            if !on && start >= 0 { if x - start > best.1 - best.0 { best = (start, x) }; start = -1 }
        }
        return best.1 < 0 ? nil : (CGFloat(best.0), CGFloat(best.1))
    }
}

if opts["--grid"] != nil {
    let g = [8, Int((Double(photo.height) / Double(photo.width) * 8 * 192 / 208).rounded())]
    guard g[1] > 8 else { fail("this is not a sheet of 192 x 208 pictures, 8 in a row") }
    let cw = photo.width / g[0], ch = photo.height / g[1]
    for (name, row) in [("party", 4), ("sad", 5), ("huh", 8), ("nope", 3)] {
        var cells: [CGImage] = [], area = CGRect.null
        for col in 0..<g[0] {
            guard let cell = photo.cropping(to: CGRect(x: col * cw, y: row * ch, width: cw, height: ch)), let b = Mask(cell).box, b.width > 6 else { continue }
            cells.append(cell); area = area.union(b)
        }
        if cells.isEmpty { fail("row \(row) of the sheet is empty") }
        let p = folder(name), k = min((S - 40) / area.width, (S - 40) / area.height)
        for i in 0..<40 {
            let c = canvas(side, side)
            c.interpolationQuality = k > 3 ? .none : .high
            let cell = cells[i / 3 % cells.count]
            c.draw(cell, in: CGRect(x: S / 2 - area.midX * k, y: 14 - (CGFloat(ch) - area.maxY) * k, width: CGFloat(cw) * k, height: CGFloat(ch) * k))
            write(c.makeImage()!, p + String(format: "/%03d.png", i))
        }
    }
    print("{\"eyes\": \"its own\"}")
    exit(0)
}

let raw = Mask(photo)
let clear = Double(raw.a.filter { $0 < 20 }.count) / Double(raw.a.count) > 0.05
var cut = photo
if !clear {
    let handler = VNImageRequestHandler(cgImage: photo), ask = VNGenerateForegroundInstanceMaskRequest()
    try? handler.perform([ask])
    guard let seen = ask.results?.first, let buffer = try? seen.generateMaskedImage(ofInstances: seen.allInstances, from: handler, croppedToInstancesExtent: false),
          let made = CIContext().createCGImage(CIImage(cvPixelBuffer: buffer), from: CGRect(x: 0, y: 0, width: photo.width, height: photo.height))
    else { fail("nothing stands out from the background in this picture: try one with a single thing in it") }
    cut = made
}
guard let box = Mask(cut).box, box.width > 20, box.height > 20 else { fail("the picture is empty") }

var eyes: [CGPoint] = [], found = "guessed"
let choice = opts["--eyes"] ?? "auto"
if choice == "auto" {
    let handler = VNImageRequestHandler(cgImage: photo), animal = VNDetectAnimalBodyPoseRequest(), face = VNDetectFaceLandmarksRequest()
    try? handler.perform([animal, face])
    let W = CGFloat(photo.width), H = CGFloat(photo.height)
    if let a = animal.results?.first, let l = try? a.recognizedPoint(.leftEye), let r = try? a.recognizedPoint(.rightEye), l.confidence > 0.3, r.confidence > 0.3 {
        eyes = [l, r].map { CGPoint(x: $0.location.x * W, y: (1 - $0.location.y) * H) }; found = "an animal's eyes"
    } else if let f = face.results?.first, let l = f.landmarks?.leftEye, let r = f.landmarks?.rightEye {
        eyes = [l, r].map { let p = $0.pointsInImage(imageSize: CGSize(width: W, height: H)); return CGPoint(x: p.map(\.x).reduce(0, +) / CGFloat(p.count), y: H - p.map(\.y).reduce(0, +) / CGFloat(p.count)) }; found = "a face"
    }
    eyes.sort { $0.x < $1.x }
    if eyes.count == 2, hypot(eyes[1].x - eyes[0].x, eyes[1].y - eyes[0].y) < box.width * 0.04 { eyes = [] }
} else if choice != "none" {
    let n = choice.split(separator: ",").compactMap { Double($0) }
    guard n.count == 4 else { fail("--eyes is auto, none or four numbers from 0 to 1: x,y,x,y") }
    eyes = [CGPoint(x: box.minX + n[0] * box.width, y: box.minY + n[1] * box.height), CGPoint(x: box.minX + n[2] * box.width, y: box.minY + n[3] * box.height)]; found = "yours"
}
if eyes.isEmpty && choice != "none" {
    found = "guessed"
    let m = Mask(cut), y = box.minY + box.height * 0.36
    let (a, b) = m.span(Int(y)) ?? (box.minX, box.maxX)
    let gap = min((b - a) * 0.21, box.height * 0.2)
    eyes = [CGPoint(x: (a + b) / 2 - gap, y: y), CGPoint(x: (a + b) / 2 + gap, y: y)]
}
let wantsMouth = (opts["--mouth"] ?? (found == "guessed" || found == "yours" ? "yes" : "no")) == "yes" && eyes.count == 2

let k = min(330 / box.width, 340 / box.height)
func place(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - box.midX) * k, y: (box.maxY - p.y) * k) }
let bodyRect = CGRect(x: (0 - box.midX) * k, y: (box.maxY - CGFloat(cut.height)) * k, width: CGFloat(cut.width) * k, height: CGFloat(cut.height) * k)
let small: CGImage = {
    let c = canvas(side, side)
    c.interpolationQuality = .high
    c.translateBy(x: S / 2, y: 20)
    c.draw(cut, in: bodyRect)
    return c.makeImage()!
}()
let sticker: CGImage = {
    let white = canvas(side, side), all = CGRect(x: 0, y: 0, width: S, height: S)
    white.draw(small, in: all)
    white.setBlendMode(.sourceIn)
    white.setFillColor(.white)
    white.fill(all)
    let w = white.makeImage()!, c = canvas(side, side)
    for i in 0..<24 { let a = CGFloat(i) * .pi / 12; c.draw(w, in: all.offsetBy(dx: 7 * cos(a), dy: 7 * sin(a))) }
    c.draw(small, in: all)
    return c.makeImage()!
}()
let L = eyes.map(place)
let R: CGFloat = L.count == 2 ? min(60, max(15, hypot(L[1].x - L[0].x, L[1].y - L[0].y) * 0.43)) : 0

func disc(_ c: CGContext, _ p: CGPoint, _ rx: CGFloat, _ ry: CGFloat, _ color: CGColor) {
    c.setFillColor(color)
    c.fillEllipse(in: CGRect(x: p.x - rx, y: p.y - ry, width: 2 * rx, height: 2 * ry))
}
func gray(_ v: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: v, green: v, blue: v, alpha: a) }
func words(_ c: CGContext, _ s: String, _ size: CGFloat, _ p: CGPoint, _ color: NSColor, _ edge: CGFloat) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    let font = NSFont.systemFont(ofSize: size, weight: .black)
    for (stroke, ink) in [(edge, NSColor.white), (0, color)] {
        let t = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: ink, .strokeColor: ink, .strokeWidth: -stroke])
        let b = t.size()
        t.draw(at: NSPoint(x: p.x - b.width / 2, y: p.y - b.height / 2))
    }
    NSGraphicsContext.restoreGraphicsState()
}
let lid: CGColor = {
    let c = canvas(side, side)
    c.draw(small, in: CGRect(x: 0, y: 0, width: S, height: S))
    let p = c.data!.assumingMemoryBound(to: UInt8.self)
    var sum = [0.0, 0.0, 0.0], n = 0.0
    for e in L {
        for a in 0..<48 {
            let q = CGPoint(x: S / 2 + e.x + R * 1.3 * cos(CGFloat(a) * .pi / 24), y: 20 + e.y + R * 1.3 * sin(CGFloat(a) * .pi / 24))
            let x = Int(q.x), y = side - 1 - Int(q.y)
            guard x >= 0, y >= 0, x < side, y < side, p[(y * side + x) * 4 + 3] > 200 else { continue }
            for j in 0..<3 { sum[j] += Double(p[(y * side + x) * 4 + j]) / 255 }
            n += 1
        }
    }
    return n == 0 ? gray(0.4) : CGColor(srgbRed: sum[0] / n * 0.8, green: sum[1] / n * 0.8, blue: sum[2] / n * 0.8, alpha: 1)
}()
func glance(_ t: Double, _ every: Double, _ seed: Double) -> CGPoint {
    let n = floor(t / every), f = min(1, (t / every - n) * every / 0.09)
    func at(_ i: Double) -> CGPoint { let a = sin(i * 12.9 + seed) * 43758.5; let q = (a - floor(a)) * 2 * .pi; return CGPoint(x: cos(q), y: sin(q)) }
    let a = at(n - 1), b = at(n)
    return CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
}

for (name, count) in [("party", 32), ("huh", 40), ("sad", 40), ("nope", 40)] {
    let p = folder(name)
    for i in 0..<count {
        let t = Double(i) / 20, c = canvas(side, side)
        let hop = name == "party" ? abs(sin(t * 7)) : name == "nope" ? exp(-3 * t) * abs(sin(t * 12)) : 0
        let squash = name == "party" ? 0.07 * (1 - 2 * hop) : name == "sad" ? 0.03 + 0.02 * sin(t * 3) : 0.025 * sin(t * 6)
        let tilt = name == "huh" ? 0.13 * sin(t * 2.4) + 0.06 : name == "party" ? 0.12 * sin(t * 7) : name == "nope" ? 0.05 * sin(t * 30) * exp(-2 * t) : 0.015 * sin(t * 25)
        c.saveGState()
        c.translateBy(x: S / 2 - (name == "nope" ? 36 : 0), y: 20 + CGFloat(hop) * 34)
        c.rotate(by: CGFloat(-tilt))
        let size: CGFloat = name == "sad" ? 0.8 : name == "nope" ? 0.9 : 1
        c.scaleBy(x: size * CGFloat(1 + squash), y: size * CGFloat(1 - squash))
        c.draw(sticker, in: CGRect(x: -S / 2, y: -20, width: S, height: S))
        if L.count == 2 {
            let blink = name != "nope" && (i + 7) % 26 < 3
            let shake = glance(t, name == "nope" ? 0.1 : name == "party" ? 0.16 : 0.45, 3)
            for (n, e) in L.enumerated() {
                let r = R * (name == "huh" ? (n == 0 ? 0.78 : 1.18) : name == "nope" ? 1.15 : 1)
                disc(c, CGPoint(x: e.x, y: e.y - 3), r + 3, r + 3, gray(0, 0.35))
                disc(c, e, r + 2.5, r + 2.5, gray(0.08))
                disc(c, e, r, r, gray(1))
                let look = name == "sad" ? CGPoint(x: shake.x * 0.2, y: -0.75) : shake, pupil = r * (name == "nope" ? 0.3 : 0.52), room = r - pupil - 2
                let q = CGPoint(x: e.x + look.x * room, y: e.y + look.y * room)
                disc(c, q, pupil, pupil, gray(0.05))
                disc(c, CGPoint(x: q.x - pupil * 0.35, y: q.y + pupil * 0.4), pupil * 0.26, pupil * 0.26, gray(1))
                if blink || name == "sad" {
                    c.saveGState()
                    c.addEllipse(in: CGRect(x: e.x - r, y: e.y - r, width: 2 * r, height: 2 * r)); c.clip()
                    c.translateBy(x: e.x, y: e.y + (blink ? 0 : r * 0.35))
                    c.rotate(by: blink ? 0 : (n == 0 ? 0.35 : -0.35))
                    c.setFillColor(lid)
                    c.fill(CGRect(x: -2 * r, y: blink ? -r * 0.9 : 0, width: 4 * r, height: 3 * r))
                    c.restoreGState()
                }
                if name == "sad" {
                    let f = CGFloat((t * 1.4 + Double(n) * 0.5).truncatingRemainder(dividingBy: 1))
                    disc(c, CGPoint(x: e.x, y: e.y - r - f * 90), 7, 10, CGColor(srgbRed: 0.35, green: 0.7, blue: 1, alpha: 1 - f))
                }
            }
            if wantsMouth {
                let m = CGPoint(x: (L[0].x + L[1].x) / 2, y: (L[0].y + L[1].y) / 2 - R * 1.95), w = R * 0.95
                c.setLineCap(.round); c.setLineWidth(max(4, R * 0.16)); c.setStrokeColor(gray(0.08))
                switch name {
                case "party":
                    let open = w * CGFloat(0.75 + 0.25 * sin(t * 19))
                    c.move(to: CGPoint(x: m.x - w, y: m.y + 6)); c.addLine(to: CGPoint(x: m.x + w, y: m.y + 6))
                    c.addCurve(to: CGPoint(x: m.x - w, y: m.y + 6), control1: CGPoint(x: m.x + w * 0.8, y: m.y - open * 1.3), control2: CGPoint(x: m.x - w * 0.8, y: m.y - open * 1.3))
                    c.setFillColor(CGColor(srgbRed: 0.55, green: 0.08, blue: 0.12, alpha: 1)); c.drawPath(using: .fillStroke)
                case "nope": disc(c, m, w * 0.45, w * CGFloat(0.6 + 0.08 * sin(t * 24)), gray(0.08))
                case "sad": c.move(to: CGPoint(x: m.x - w * 0.7, y: m.y - 8)); c.addQuadCurve(to: CGPoint(x: m.x + w * 0.7, y: m.y - 8), control: CGPoint(x: m.x, y: m.y + w * 0.7)); c.strokePath()
                default: c.move(to: CGPoint(x: m.x - w * 0.6, y: m.y - 4)); c.addLine(to: CGPoint(x: m.x + w * 0.6, y: m.y + 7)); c.strokePath()
                }
            }
        }
        c.restoreGState()
        if name == "huh" {
            for (n, q) in [(70.0, 400.0), (415.0, 420.0), (430.0, 270.0)].enumerated() where t > Double(n) * 0.35 {
                words(c, "?", 86, CGPoint(x: q.0, y: q.1 + 8 * sin(t * 5 + Double(n))), [NSColor.systemYellow, .systemTeal, .systemPink][n], 9)
            }
        }
        if name == "nope" {
            let grow = CGFloat(min(1, t * 7))
            c.saveGState()
            c.translateBy(x: 392, y: 330); c.rotate(by: 0.12 + CGFloat(0.12 * sin(t * 18) * exp(-3 * t))); c.scaleBy(x: grow, y: grow)
            c.setFillColor(gray(0.8)); c.setStrokeColor(.white); c.setLineWidth(8)
            c.addRect(CGRect(x: -6, y: -300, width: 12, height: 240)); c.drawPath(using: .fillStroke)
            let corner = (0..<8).map { n -> CGPoint in let a = (Double(n) + 0.5) * .pi / 4; return CGPoint(x: 72 * cos(a), y: 72 * sin(a)) }
            c.addLines(between: corner); c.closePath()
            c.setFillColor(CGColor(srgbRed: 0.88, green: 0.18, blue: 0.18, alpha: 1)); c.setLineWidth(12); c.drawPath(using: .stroke)
            c.addLines(between: corner); c.closePath(); c.fillPath()
            words(c, "STOP", 44, .zero, .white, 0)
            c.restoreGState()
        }
        write(c.makeImage()!, p + String(format: "/%03d.png", i))
    }
}
print("{\"eyes\": \"\(choice == "none" ? "none" : found)\"}")
