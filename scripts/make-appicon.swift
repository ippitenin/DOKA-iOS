#!/usr/bin/env swift
// Иконка приложения из исходника логотипа: App/AppIcon.icon, два слоя, и та же
// плитка картинкой для экранов приложения (LogoDoka). Сам исходник в приложение
// не кладём: каталог ресурсов разворачивает его в 16 МБ.
//
//   swift scripts/make-appicon.swift
//
// В исходнике (Logo_DOKA.pdf) у плитки уже скруглены углы. Для iPhone это
// брак: систему интересует полный квадрат, углы она режет сама и по своей
// кривой, а в зазоре между двумя скруглениями видна светлая кромка. Поэтому
// фон считается заново по формулам градиентов из того же файла, до самых краёв,
// а лепестки берутся картинкой с прозрачностью.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let source = root.appendingPathComponent("design/Logo_DOKA.pdf")
let assets = root.appendingPathComponent("App/AppIcon.icon/Assets")
let logo = root.appendingPathComponent("App/Assets.xcassets/LogoDoka.imageset")
let side = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func save(_ image: CGImage, as name: String, in folder: URL) {
    let url = folder.appendingPathComponent(name)
    guard let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fail("Не открыть \(url.path)")
    }
    CGImageDestinationAddImage(file, image, nil)
    guard CGImageDestinationFinalize(file) else { fail("Не записать \(url.path)") }
    print("готово: \(name)")
}

// MARK: - Фон

typealias RGB = SIMD3<Double>

/// Цвет фона в точке плитки исходника (сторона 1236, начало координат внизу слева).
func background(x: Double, y: Double) -> RGB {
    let tile = 1236.0
    // Подложка: тёмно-синий, от левого верхнего угла к правому нижнему.
    let along = min(max((x + tile - y) / (2 * tile), 0), 1)
    var color = RGB(0.105882, 0.109804, 0.184314)
        + (RGB(0.121569, 0.133333, 0.364706) - RGB(0.105882, 0.109804, 0.184314)) * along
    // Синее свечение от середины правого края.
    let blue = max(1 - hypot(x - 1236, y - 618) / 1086, 0)
    let blueAlpha = blue * 0.4
    color = RGB(0.239216, 0.368627, 0.850980) * blue * blueAlpha + color * (1 - blueAlpha)
    // Красное свечение из левого нижнего угла, с ровной сердцевиной.
    let core = 0.158475
    let red = min(max((1 - hypot(x, y) / 873.984) / (1 - core), 0), 1)
    return RGB(0.564706, 0.235294, 0.270588) * red * red + color * (1 - red)
}

func makeBackground() -> CGImage {
    var pixels = [UInt8](repeating: 255, count: side * side * 4)
    let scale = 1236.0 / Double(side)
    for row in 0..<side {
        for column in 0..<side {
            let color = background(x: (Double(column) + 0.5) * scale, y: 1236 - (Double(row) + 0.5) * scale)
            let start = (row * side + column) * 4
            for channel in 0..<3 {
                pixels[start + channel] = UInt8(min(max(color[channel] * 255 + 0.5, 0), 255))
            }
        }
    }
    // Без прозрачности совсем: пустой край иконки и был причиной кромки.
    guard let data = CGDataProvider(data: Data(pixels) as CFData),
          let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32,
                              bytesPerRow: side * 4, space: space,
                              bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                              provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    else { fail("Фон не собрался") }
    return image
}

// MARK: - Лепестки

/// Первый по вложенности объект с таким именем внутри ресурсов страницы.
func stream(_ path: [String], in resources: CGPDFDictionaryRef) -> CGPDFStreamRef? {
    var dictionary = resources
    var found: CGPDFStreamRef?
    for name in path {
        var objects: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(dictionary, "XObject", &objects), let objects,
              CGPDFDictionaryGetStream(objects, name, &found), let stream = found,
              let own = CGPDFStreamGetDictionary(stream) else { return nil }
        var nested: CGPDFDictionaryRef?
        if CGPDFDictionaryGetDictionary(own, "Resources", &nested), let nested { dictionary = nested }
    }
    return found
}

func makePetals() -> CGImage {
    // Документ держим до конца: словари внутри него живут, пока жив он сам.
    guard let document = CGPDFDocument(source as CFURL), let page = document.page(at: 1)?.dictionary else {
        fail("Нет исходника \(source.path)")
    }
    defer { withExtendedLifetime(document) {} }
    var resources: CGPDFDictionaryRef?
    guard CGPDFDictionaryGetDictionary(page, "Resources", &resources), let resources,
          let picture = stream(["X1", "X1"], in: resources), let info = CGPDFStreamGetDictionary(picture)
    else { fail("В исходнике нет картинки лепестков") }

    var maskStream: CGPDFStreamRef?
    var format = CGPDFDataFormat.raw
    var width: CGPDFInteger = 0
    guard CGPDFDictionaryGetStream(info, "SMask", &maskStream), let maskStream,
          CGPDFDictionaryGetInteger(info, "Width", &width),
          let colorData = CGPDFStreamCopyData(picture, &format),
          let maskData = CGPDFStreamCopyData(maskStream, &format),
          let jpeg = CGDataProvider(data: colorData),
          let color = CGImage(jpegDataProviderSource: jpeg, decode: nil, shouldInterpolate: true, intent: .defaultIntent),
          let gray = CGDataProvider(data: maskData),
          let mask = CGImage(width: width, height: width, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
                             space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: gray, decode: nil,
                             shouldInterpolate: true, intent: .defaultIntent),
          let petals = color.masking(mask),
          let canvas = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { fail("Лепестки не извлеклись") }

    canvas.interpolationQuality = .high
    canvas.scaleBy(x: Double(side) / 1236, y: Double(side) / 1236)
    canvas.draw(petals, in: CGRect(x: 76.911743, y: 75.910156, width: 1083.176880, height: 1083.179688))
    guard let image = canvas.makeImage() else { fail("Лепестки не нарисовались") }
    return image
}

// MARK: - Плитка для экранов приложения

/// Готовая плитка без скругления, его даёт SwiftUI.
func makeTile(_ layers: [CGImage], side: Int) -> CGImage {
    guard let canvas = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                 bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fail("Плитка не собралась") }
    canvas.interpolationQuality = .high
    for layer in layers { canvas.draw(layer, in: CGRect(x: 0, y: 0, width: side, height: side)) }
    guard let image = canvas.makeImage() else { fail("Плитка не нарисовалась") }
    return image
}

try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
let layers = [makeBackground(), makePetals()]
save(layers[0], as: "background.png", in: assets)
save(layers[1], as: "petals.png", in: assets)
// На экранах логотип не крупнее 140 pt, это 420 точек.
save(makeTile(layers, side: 420), as: "logo.png", in: logo)
