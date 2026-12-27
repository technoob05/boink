import AppKit
import AVFoundation

struct Options {
    var clip = "", motion = "party", text = "", sound = "", shot = ""
    var volume: Float = 0.5, shotAt = 0.0
}

func read() -> Options {
    var o = Options(), a = Array(CommandLine.arguments.dropFirst())
    while a.count >= 2 {
        let k = a.removeFirst(), v = a.removeFirst()
        switch k {
        case "--clip": o.clip = v
        case "--motion": o.motion = v
        case "--text": o.text = v
        case "--sound": o.sound = v
        case "--volume": o.volume = Float(v) ?? 0.5
        case "--shot": o.shot = v
        case "--at": o.shotAt = Double(v) ?? 0
        default: break
        }
    }
    return o
}

let o = read()
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let mouse = NSEvent.mouseLocation
let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main!
let W = screen.frame.width, H = screen.frame.height
let files = ((try? FileManager.default.contentsOfDirectory(atPath: o.clip)) ?? []).filter { $0.hasSuffix(".webp") || $0.hasSuffix(".png") }.sorted()
let frames: [CGImage] = files.compactMap {
    guard let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: o.clip + "/" + $0) as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(s, 0, nil)
}
if frames.isEmpty {
    FileHandle.standardError.write("boink: no pictures in \(o.clip)\n".data(using: .utf8)!)
    exit(2)
}

let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
panel.isOpaque = false
panel.backgroundColor = .clear
panel.hasShadow = false
panel.ignoresMouseEvents = true
panel.level = .screenSaver
panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
let view = NSView(frame: NSRect(x: 0, y: 0, width: W, height: H))
view.wantsLayer = true
panel.contentView = view
let root = view.layer!

let lengths = ["party": 2.8, "huh": 2.2, "sad": 3.2, "nope": 2.0]
let length = lengths[o.motion] ?? 2.5
let side = H * (o.motion == "party" ? 0.62 : 0.78)
let cat = CALayer()
cat.bounds = CGRect(x: 0, y: 0, width: side, height: side)
cat.contentsGravity = .resizeAspect
let words = CALayer()

func ease(_ x: Double) -> Double { let c = min(1, max(0, x)); return 1 - pow(1 - c, 3) }
func back(_ x: Double) -> Double { let c = min(1, max(0, x)) - 1; return 1 + 2.7 * c * c * c + 1.7 * c * c }

if !o.text.isEmpty {
    let size = min(H * 0.13, W * 1.5 / CGFloat(max(6, o.text.count)))
    let font = NSFont.systemFont(ofSize: size, weight: .black)
    func line(_ extra: [NSAttributedString.Key: Any]) -> NSAttributedString {
        NSAttributedString(string: o.text, attributes: [.font: font].merging(extra) { $1 })
    }
    let fill = line([.foregroundColor: NSColor(red: 1, green: 0.85, blue: 0.24, alpha: 1)])
    let edge = line([.foregroundColor: NSColor.black, .strokeColor: NSColor.black, .strokeWidth: 22])
    let box = fill.size(), pad = size * 0.2
    let image = NSImage(size: NSSize(width: box.width + 2 * pad, height: box.height + 2 * pad), flipped: false) { _ in
        edge.draw(at: NSPoint(x: pad, y: pad))
        fill.draw(at: NSPoint(x: pad, y: pad))
        return true
    }
    words.contentsScale = screen.backingScaleFactor
    words.contents = image.layerContents(forContentsScale: screen.backingScaleFactor)
    words.bounds = CGRect(origin: .zero, size: image.size)
}

var bits: [(CALayer, Double, Double, Double, Double)] = []
if o.motion == "party" {
    let colours: [NSColor] = [.systemPink, .systemYellow, .systemTeal, .systemGreen, .systemOrange, .systemPurple]
    for i in 0..<110 {
        let b = CALayer()
        b.bounds = CGRect(x: 0, y: 0, width: 12 + Double(i % 4) * 4, height: 9 + Double(i % 3) * 3)
        b.backgroundColor = colours[i % colours.count].cgColor
        root.addSublayer(b)
        bits.append((b, Double.random(in: 0...1), Double.random(in: 0...0.9), Double.random(in: 0.7...1.3), Double.random(in: -9...9)))
    }
}
root.addSublayer(cat)
root.addSublayer(words)

func draw(_ t: Double) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    cat.contents = frames[Int(max(0, t) * 20) % frames.count]
    let out = ease((t - (length - 0.35)) / 0.35)
    var x = W / 2, y = side * 0.46, turn = 0.0, k = 1.0, wordY = H * 0.86
    switch o.motion {
    case "party":
        let p = t / length
        x = -side / 2 + (W + side) * p
        y = H * 0.40 + abs(sin(p * .pi * 4)) * H * 0.16
        turn = -p * .pi * 4
    case "huh":
        y = -side * 0.6 + side * 1.06 * back(t / 0.38) - side * 1.2 * out
    case "sad":
        y = -side * 0.6 + side * 1.06 * ease(t / 0.8) - side * 1.2 * out
    default:
        k = 1 + 2.2 * (1 - ease(t / 0.16))
        let s = max(0, 1 - (t - 0.16) / 0.4) * (t > 0.16 ? 24 : 0)
        x += sin(t * 95) * s
        y = H * 0.44 + cos(t * 83) * s - (H + side) * 0.6 * out
        wordY = H * 0.88
    }
    cat.position = CGPoint(x: x, y: y)
    cat.transform = CATransform3DScale(CATransform3DMakeRotation(turn, 0, 0, 1), k, k, 1)
    let wk = max(0.001, back((t - 0.18) / 0.25)) * (1 - out) + 0.001
    words.position = CGPoint(x: W / 2, y: wordY)
    words.transform = CATransform3DMakeScale(wk, wk, 1)
    for (b, bx, wait, speed, spin) in bits {
        let u = max(0, t - wait) * speed
        b.position = CGPoint(x: bx * W + sin(u * 4 + spin) * 40, y: H + 30 - u * H * 0.62)
        b.transform = CATransform3DMakeRotation(u * spin, 0.4, 0.3, 1)
        b.opacity = Float(1 - out)
    }
    CATransaction.commit()
}

if !o.shot.isEmpty {
    let times = o.shotAt >= 0 ? [o.shotAt] : (0..<Int(length * 30)).map { Double($0) / 30 }
    for (i, t) in times.enumerated() {
        draw(t)
        let c = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        root.render(in: c)
        let path = o.shotAt >= 0 ? o.shot : o.shot + String(format: "/%03d.png", i)
        try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
    exit(0)
}

var player: AVAudioPlayer?
if !o.sound.isEmpty, o.volume > 0 {
    player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: o.sound))
    player?.volume = o.volume
    player?.play()
}
let start = CACurrentMediaTime()
draw(0)
panel.orderFrontRegardless()
let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { _ in
    let t = CACurrentMediaTime() - start
    if t >= length { exit(0) }
    draw(t)
}
RunLoop.main.add(timer, forMode: .common)
app.run()
