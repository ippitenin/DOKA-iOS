#!/usr/bin/env swift
// Картинки для README из снимков симулятора: большая сверху, экраны в рамке
// телефона, полоса с Dynamic Island, анимация и карточка для ссылок.
//
//   swift scripts/make-showcase.swift <папка со снимками> <куда складывать PNG>
//
// Зовёт его scripts/screenshots.sh, он же переводит PNG в WebP. Рамка телефона
// нарисована своя: рисунки настоящего iPhone у Apple со своими правилами.
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 3 else { fail("нужны две папки: снимки и куда складывать") }
let raw = URL(fileURLWithPath: CommandLine.arguments[1])
let out = URL(fileURLWithPath: CommandLine.arguments[2])
let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let files = FileManager.default

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func load(_ url: URL) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fail("Нет снимка \(url.path)") }
    return image
}

/// Холст с началом координат вверху слева, как у экрана.
func draw(_ width: Int, _ height: Int, to path: String, _ body: (CGContext) -> Void) {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    context.interpolationQuality = .high
    body(context)
    let url = out.appendingPathComponent(path)
    try? files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let image = context.makeImage(),
          let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fail("Не открыть \(url.path)")
    }
    CGImageDestinationAddImage(file, image, nil)
    guard CGImageDestinationFinalize(file) else { fail("Не записать \(url.path)") }
}

extension CGContext {
    /// Картинка не вверх ногами: холст перевёрнут, а `draw` об этом не знает.
    func place(_ image: CGImage, in rect: CGRect) {
        saveGState()
        translateBy(x: rect.minX, y: rect.maxY)
        scaleBy(x: 1, y: -1)
        draw(image, in: CGRect(origin: .zero, size: rect.size))
        restoreGState()
    }

    func fill(_ rect: CGRect, radius: CGFloat, _ color: CGColor) {
        addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        setFillColor(color)
        fillPath()
    }

    func glow(_ color: RGB, _ alpha: CGFloat, at center: CGPoint, radius: CGFloat) {
        let gradient = CGGradient(colorsSpace: space, colors: [color.cg(alpha), color.cg(0)] as CFArray, locations: [0, 1])!
        drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    func write(_ text: String, size: CGFloat, weight: NSFont.Weight, color: CGColor, in rect: CGRect) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: self, flipped: true)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = 1.05
        NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: NSColor(cgColor: color)!, .paragraphStyle: paragraph
        ]).draw(with: rect, options: [.usesLineFragmentOrigin])
        NSGraphicsContext.restoreGraphicsState()
    }
}

struct RGB {
    let r, g, b: CGFloat
    init(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) { (self.r, self.g, self.b) = (r, g, b) }
    func cg(_ alpha: CGFloat = 1) -> CGColor { CGColor(colorSpace: space, components: [r, g, b, alpha])! }
}

/// Цвета из `Shared/Design/DesignTokens.swift`.
enum Theme: String, CaseIterable {
    case light, dark
    var backdrop: RGB { self == .dark ? RGB(0.115, 0.115, 0.185) : RGB(0.90, 0.92, 0.99) }
    var text: RGB { self == .dark ? RGB(1, 1, 1) : RGB(0.09, 0.09, 0.14) }
    static let peach = RGB(1.00, 0.58, 0.38), coral = RGB(1.00, 0.42, 0.34), indigo = RGB(0.55, 0.56, 0.99)
}

// MARK: - Части

/// Фон приложения: холодный верх, тёплый низ.
func background(_ context: CGContext, _ size: CGSize, _ theme: Theme, radius: CGFloat) {
    let rect = CGRect(origin: .zero, size: size)
    context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    context.clip()
    context.setFillColor(theme.backdrop.cg())
    context.fill(rect)
    let dark = theme == .dark
    let side = max(size.width, size.height)
    context.glow(Theme.indigo, dark ? 0.42 : 0.40, at: CGPoint(x: size.width * 0.16, y: size.height * 0.05), radius: side * 0.55)
    context.glow(dark ? Theme.indigo : RGB(1, 1, 1), dark ? 0.16 : 0.9, at: CGPoint(x: size.width * 0.62, y: 0), radius: side * 0.45)
    context.glow(Theme.peach, dark ? 0.50 : 0.62, at: CGPoint(x: size.width * 0.92, y: size.height * 1.02), radius: side * 0.52)
    context.glow(Theme.coral, dark ? 0.24 : 0.22, at: CGPoint(x: size.width * 0.45, y: size.height * 1.15), radius: side * 0.42)
}

/// Телефон: тень, корпус, экран и чёрный остров. На снимках симулятора его нет,
/// а там, где DOKA пишет, стоит настоящий.
/// `rect` это корпус, тень выходит за него.
func phone(_ context: CGContext, _ screen: CGImage, in rect: CGRect, drawsIsland: Bool = true, shadow: CGFloat = 1) {
    let unit = rect.width / 420
    let radius = 67 * unit
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -18 * unit), blur: 44 * unit, color: RGB(0.05, 0.04, 0.15).cg(0.34 * shadow))
    context.fill(rect, radius: radius, RGB(0.05, 0.05, 0.07).cg())
    context.restoreGState()
    // Тонкая светлая кромка: без неё на тёмном фоне телефон сливается с ним.
    let edge = rect.insetBy(dx: 1.2 * unit, dy: 1.2 * unit)
    context.addPath(CGPath(roundedRect: edge, cornerWidth: radius, cornerHeight: radius, transform: nil))
    context.setStrokeColor(RGB(0.62, 0.62, 0.70).cg(0.75))
    context.setLineWidth(1.6 * unit)
    context.strokePath()

    let glass = rect.insetBy(dx: 9 * unit, dy: 9 * unit)
    context.saveGState()
    context.addPath(CGPath(roundedRect: glass, cornerWidth: 58 * unit, cornerHeight: 58 * unit, transform: nil))
    context.clip()
    context.place(screen, in: glass)
    if drawsIsland {
        let point = glass.width / 402
        context.fill(CGRect(x: glass.midX - 62.5 * point, y: glass.minY + 14 * point, width: 125 * point, height: 37 * point),
                     radius: 18.5 * point, RGB(0, 0, 0).cg())
    }
    context.restoreGState()
}

/// Высота корпуса по ширине: экран и по 9 точек рамки с каждой стороны.
func phoneHeight(_ width: CGFloat, _ screen: CGImage) -> CGFloat {
    let frame = 18 * width / 420
    return (width - frame) * CGFloat(screen.height) / CGFloat(screen.width) + frame
}

/// Вырезает остров со снимка главного экрана: чёрная плашка вверху посередине.
func island(_ shot: CGImage) -> CGImage {
    let width = shot.width, height = shot.height / 3
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(shot, in: CGRect(x: 0, y: height - shot.height, width: width, height: shot.height))
    func isBlack(_ x: Int, _ y: Int) -> Bool {
        let at = (y * width + x) * 4
        return pixels[at] < 10 && pixels[at + 1] < 10 && pixels[at + 2] < 10
    }
    let middle = width / 2
    guard let top = (0..<height).first(where: { isBlack(middle, $0) }) else { fail("острова на снимке нет") }
    // Внутри есть надписи и кнопки, поэтому нижний край ищем снизу.
    guard let bottom = (top..<height).last(where: { y in (0..<9).allSatisfy { isBlack(middle, max(top, y - $0)) } }) else { fail("остров не измерен") }
    let row = top + min(60, (bottom - top) / 2)
    var left = 0, right = 0
    if bottom - top < 60 * 3 {
        // Свёрнутый шире справа или слева, смотря что на нём. Идём от середины,
        // пока за надписью или знаком снова начинается чёрное.
        func edge(_ step: Int) -> Int {
            var last = middle, x = middle
            while abs(x - last) < 70, x > 0, x < width - 1 {
                if isBlack(x, row) { last = x }
                x += step
            }
            return last
        }
        (left, right) = (edge(-1), edge(1))
    } else {
        guard let start = (0..<middle).first(where: { x in (0..<9).allSatisfy { isBlack(x + $0, row) } }) else { fail("остров не измерен") }
        (left, right) = (start, width - start)
    }
    let box = CGRect(x: left, y: top, width: right - left, height: bottom - top + 1).insetBy(dx: 1, dy: 1)
    guard let cut = shot.cropping(to: box) else { fail("остров не вырезан") }
    let size = CGSize(width: cut.width, height: cut.height)
    // Свёрнутый остров это капсула, у раскрытого скругление 44 точки.
    let radius = min(size.height / 2, 44 * 3)
    let result = CGContext(data: nil, width: cut.width, height: cut.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    result.addPath(CGPath(roundedRect: CGRect(origin: .zero, size: size), cornerWidth: radius, cornerHeight: radius, transform: nil))
    result.clip()
    result.draw(cut, in: CGRect(origin: .zero, size: size))
    return result.makeImage()!
}

// MARK: - Картинки

let taglines = ["ru": "Диктовка на iPhone\nв любое приложение", "en": "Dictation on iPhone\nin any app"]
let screens = ["history", "files", "transcript", "dictionary", "dashboard", "settings"]

for language in ["ru", "en"] {
    let islands = raw.appendingPathComponent("\(language)-island")
    let phases = ["standby", "recording", "done"].map { phase in
        (compact: island(load(islands.appendingPathComponent("\(phase)-1-свёрнут.png"))),
         expanded: island(load(islands.appendingPathComponent("\(phase)-2-раскрыт.png"))))
    }

    for theme in Theme.allCases {
        let folder = raw.appendingPathComponent("\(language)-\(theme.rawValue)")
        let suffix = "\(language)-\(theme.rawValue).png"
        func shot(_ name: String) -> CGImage { load(folder.appendingPathComponent("\(name).png")) }

        // Большая картинка: главная, запись, клавиатура в «Напоминаниях».
        draw(1800, 1200, to: "hero-\(suffix)") { context in
            background(context, CGSize(width: 1800, height: 1200), theme, radius: 52)
            let trio = [shot("home"), shot("dictation"), shot("keyboard")]
            for (index, x) in [(0, 392.0), (2, 1408.0), (1, 900.0)] {
                let width: CGFloat = index == 1 ? 510 : 458
                let height = phoneHeight(width, trio[index])
                phone(context, trio[index], in: CGRect(x: x - width / 2, y: 600 - height / 2, width: width, height: height),
                      drawsIsland: index != 2)
            }
        }

        // Экраны по одному, на прозрачном фоне.
        for name in screens + ["dictation"] {
            let image = shot(name)
            let height = phoneHeight(520, image)
            draw(600, Int(height) + 84, to: "\(name)-\(suffix)") { phone($0, image, in: CGRect(x: 40, y: 28, width: 520, height: height), shadow: 0.8) }
        }
        let action = shot("action")
        let height = phoneHeight(520, action)
        draw(600, Int(height) + 84, to: "action-\(suffix)") {
            phone($0, action, in: CGRect(x: 40, y: 28, width: 520, height: height), drawsIsland: false, shadow: 0.8)
        }

        // Остров: слева свёрнутый, справа тот же раскрытый.
        let rows = phases.map { CGFloat($0.expanded.height) * 1080 / CGFloat($0.expanded.width) }
        let gap: CGFloat = 64
        let total = rows.reduce(0, +) + gap * CGFloat(rows.count + 1)
        draw(2000, Int(total), to: "island-\(suffix)") { context in
            background(context, CGSize(width: 2000, height: total), theme, radius: 56)
            var y = gap
            for (phase, height) in zip(phases, rows) {
                // Высота одна на всех: ширина у острова меняется вместе с содержимым.
                let wide = CGFloat(phase.compact.width) * 116 / CGFloat(phase.compact.height)
                context.setShadow(offset: CGSize(width: 0, height: -12), blur: 40, color: RGB(0.05, 0.04, 0.15).cg(0.3))
                context.place(phase.compact, in: CGRect(x: 400 - wide / 2, y: y + (height - 116) / 2, width: wide, height: 116))
                context.place(phase.expanded, in: CGRect(x: 800, y: y, width: 1080, height: height))
                context.setShadow(offset: .zero, blur: 0, color: nil)
                y += height + gap
            }
        }

        // Кадры анимации, их собирает img2webp.
        let frames = (try? files.contentsOfDirectory(at: folder.appendingPathComponent("frames"), includingPropertiesForKeys: nil)) ?? []
        for frame in frames.sorted(by: { $0.path < $1.path }) where frame.pathExtension == "png" {
            let image = load(frame)
            let height = phoneHeight(520, image)
            draw(600, Int(height) + 84, to: "frames-\(language)-\(theme.rawValue)/\(frame.lastPathComponent)") {
                phone($0, image, in: CGRect(x: 40, y: 28, width: 520, height: height), drawsIsland: false, shadow: 0.8)
            }
        }
    }
}

// Карточка, которую показывают мессенджеры. Одна на репозиторий, по-английски.
let logo = load(root.appendingPathComponent("media/doka-icon.png"))
draw(1280, 640, to: "social-preview.png") { context in
    background(context, CGSize(width: 1280, height: 640), .dark, radius: 0)
    let folder = raw.appendingPathComponent("en-dark")
    for (name, x, y) in [("keyboard", 1050.0, 72.0), ("dictation", 780.0, 28.0)] {
        let image = load(folder.appendingPathComponent("\(name).png"))
        phone(context, image, in: CGRect(x: x - 125, y: y, width: 250, height: phoneHeight(250, image)), drawsIsland: name != "keyboard")
    }
    context.place(logo, in: CGRect(x: 72, y: 120, width: 132, height: 132))
    context.write("DOKA", size: 84, weight: .bold, color: Theme.dark.text.cg(), in: CGRect(x: 72, y: 270, width: 560, height: 110))
    context.write(taglines["en"]!, size: 38, weight: .medium, color: Theme.dark.text.cg(0.78), in: CGRect(x: 72, y: 388, width: 560, height: 120))
}
print("готово: \(out.path)")
