// Готовит фото упражнений из карточек-слайдов (1200×1050): вырезает кадры «Исходное положение / Движение»,
// приводит их к 4:3 и кладёт в iOS/Assets.xcassets/Exercises. Текст карточек распознаётся (Vision) и
// печатается — его сверяют глазами и переносят в iOS/ExerciseMedia.swift.
//
//   swift scripts/make-exercise-images.swift <папка с карточками> [--ocr]
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

let args = CommandLine.arguments
guard args.count > 1 else { print("usage: make-exercise-images.swift <dir> [--ocr]"); exit(1) }
let src = URL(fileURLWithPath: args[1])
let ocr = args.contains("--ocr")
let out = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("iOS/Assets.xcassets/Exercises")

/// Номер карточки → имя ассета.
let slugs: [Int: String] = [
    1: "bench", 2: "goblet-squat", 3: "lat-pulldown", 4: "db-shoulder-press", 5: "ez-curl", 6: "barbell-curl",
    7: "triceps-pushdown", 8: "lateral-raise", 9: "knee-raise",
    10: "rdl", 11: "barbell-row", 12: "chest-supported-row", 13: "incline-db-press", 14: "leg-curl",
    15: "hammer-curl", 16: "overhead-triceps", 17: "cable-lateral", 19: "cable-crunch",  // 18 и 30 — те же кадры, что 8
    20: "leg-press", 21: "pull-up", 22: "assisted-pull-up", 23: "reverse-pulldown", 24: "machine-chest-press",
    25: "db-bench", 26: "cable-row", 27: "incline-curl", 28: "dips", 29: "skull-crusher",
    31: "side-plank", 32: "wrist-curl", 33: "reverse-wrist-curl",
    34: "back-squat", 35: "smith-squat", 36: "hack-squat", 37: "overhead-press", 38: "smith-incline-press",
    39: "bike", 40: "treadmill",
]

let W = 720, H = 540
let space = CGColorSpace(name: CGColorSpace.sRGB)!

struct Bitmap {
    let w: Int, h: Int
    let ctx: CGContext
    let p: UnsafeMutablePointer<UInt8>
    init(_ img: CGImage) {
        w = img.width; h = img.height
        ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        p = ctx.data!.bindMemory(to: UInt8.self, capacity: w * h * 4)
    }
    /// y сверху вниз
    func rgb(_ x: Int, _ y: Int) -> (Int, Int, Int) {
        let i = (y * w + x) * 4   // первая строка буфера — верх картинки
        return (Int(p[i]), Int(p[i + 1]), Int(p[i + 2]))
    }
    /// Серый фон рамки (#F2F3F2) и белый фон слайда.
    func isFrameBg(_ x: Int, _ y: Int) -> Bool {
        let (r, g, b) = rgb(x, y)
        return abs(r - 242) <= 8 && abs(g - 243) <= 8 && abs(b - 242) <= 8
    }
}

/// Содержимое рамки без серых полей.
func trim(_ bm: Bitmap, _ box: (x0: Int, x1: Int, y0: Int, y1: Int)) -> CGRect {
    func colHasContent(_ x: Int) -> Bool {
        var n = 0
        for y in stride(from: box.y0 + 12, to: box.y1 - 12, by: 3) where !bm.isFrameBg(x, y) { n += 1 }
        return n > 8
    }
    func rowHasContent(_ y: Int, _ x0: Int, _ x1: Int) -> Bool {
        var n = 0
        for x in stride(from: x0, to: x1, by: 3) where !bm.isFrameBg(x, y) { n += 1 }
        return n > 8
    }
    var x0 = box.x0 + 1, x1 = box.x1 - 1
    while x0 < x1, !colHasContent(x0) { x0 += 1 }
    while x1 > x0, !colHasContent(x1) { x1 -= 1 }
    var y0 = box.y0 + 2, y1 = box.y1 - 2
    while y0 < y1, !rowHasContent(y0, x0, x1) { y0 += 1 }
    while y1 > y0, !rowHasContent(y1, x0, x1) { y1 -= 1 }
    // край рамки со скруглением и тенью — срезаем ещё по 3 px
    return CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1).insetBy(dx: 3, dy: 3)
}

/// Кадр 4:3: широкий — обрезка по центру, узкий — целиком на поле цвета его края.
func render(_ img: CGImage, _ bm: Bitmap, _ r: CGRect) -> CGImage {
    let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    let aspect = r.width / r.height
    let crop = img.cropping(to: r)!
    if aspect >= 4.0 / 3 - 0.02 {
        // заполнить по высоте, лишнее по бокам обрезать
        let dw = CGFloat(H) * aspect
        ctx.draw(crop, in: CGRect(x: (CGFloat(W) - dw) / 2, y: 0, width: dw, height: CGFloat(H)))
    } else {
        // цвет края — средний по левому и правому столбцам кадра
        var sr = 0, sg = 0, sb = 0, n = 0
        for y in stride(from: Int(r.minY), to: Int(r.maxY), by: 4) {
            for x in [Int(r.minX) + 2, Int(r.maxX) - 3] { let c = bm.rgb(x, y); sr += c.0; sg += c.1; sb += c.2; n += 1 }
        }
        ctx.setFillColor(CGColor(srgbRed: CGFloat(sr) / CGFloat(n) / 255, green: CGFloat(sg) / CGFloat(n) / 255,
                                 blue: CGFloat(sb) / CGFloat(n) / 255, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
        let dw = CGFloat(H) * aspect
        ctx.draw(crop, in: CGRect(x: (CGFloat(W) - dw) / 2, y: 0, width: dw, height: CGFloat(H)))
    }
    return ctx.makeImage()!
}

func writeImageset(_ name: String, _ img: CGImage) {
    let dir = out.appendingPathComponent("\(name).imageset")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let file = dir.appendingPathComponent("\(name).jpg")
    let dest = CGImageDestinationCreateWithURL(file as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, [kCGImageDestinationLossyCompressionQuality: 0.78] as CFDictionary)
    CGImageDestinationFinalize(dest)
    let json = """
    {
      "images" : [ { "filename" : "\(name).jpg", "idiom" : "universal" } ],
      "info" : { "author" : "xcode", "version" : 1 }
    }
    """
    try? json.write(to: dir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
}

func recognize(_ img: CGImage, _ rect: CGRect, _ bm: Bitmap) -> String {
    guard let crop = img.cropping(to: rect) else { return "" }
    let req = VNRecognizeTextRequest()
    req.recognitionLanguages = ["ru-RU"]
    req.recognitionLevel = .accurate
    try? VNImageRequestHandler(cgImage: crop).perform([req])
    let lines = (req.results ?? []).sorted { $0.boundingBox.minY > $1.boundingBox.minY }
    return lines.compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
}

try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
try? """
{ "info" : { "author" : "xcode", "version" : 1 }, "properties" : { "provides-namespace" : false } }
""".write(to: out.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

let files = FileManager.default.enumerator(atPath: src.path)!.compactMap { $0 as? String }
    .filter { $0.hasSuffix(".jpg") }.sorted()
for f in files {
    let base = (f as NSString).lastPathComponent
    guard let num = Int(base.prefix(2)), let slug = slugs[num] else { continue }
    let url = src.appendingPathComponent(f)
    guard let s = CGImageSourceCreateWithURL(url as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(s, 0, nil) else { continue }
    let bm = Bitmap(img)
    // две рамки, если в промежутке между ними (x 593…607) фон слайда
    let gapIsWhite = (300..<600).allSatisfy { y in let c = bm.rgb(600, y); return c.0 > 250 && c.1 > 250 && c.2 > 250 }
    let boxes = gapIsWhite ? [(42, 592, 232, 669), (608, 1158, 232, 669)] : [(42, 1158, 232, 669)]
    var sizes: [String] = []
    for (i, b) in boxes.enumerated() {
        let r = trim(bm, (b.0, b.1, b.2, b.3))
        sizes.append("\(Int(r.width))×\(Int(r.height))")
        writeImageset("ex-\(slug)-\(i + 1)", render(img, bm, r))
    }
    print("\(num) \(slug): \(boxes.count) кадр(а) \(sizes.joined(separator: ", "))")
    if ocr {
        let gear = recognize(img, CGRect(x: 40, y: 150, width: 1120, height: 45), bm)
        print("  gear: \(gear)")
        for (i, b) in boxes.enumerated() {
            let title = recognize(img, CGRect(x: b.0, y: 690, width: b.1 - b.0, height: 40), bm)
            let text = recognize(img, CGRect(x: b.0, y: 735, width: b.1 - b.0, height: 160), bm)
            print("  step\(i + 1): \(title) | \(text)")
        }
    }
}
