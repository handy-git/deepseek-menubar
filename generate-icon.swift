import AppKit
import Foundation

// 生成 DshWeb 的 App 图标：macOS 风格圆角底板 + DeepSeek 蓝鲸鱼
// 用法: swift generate-icon.swift <鲸鱼.svg> <输出 png>

let arguments = CommandLine.arguments
guard arguments.count >= 3 else {
    print("usage: generate-icon.swift <whale.svg> <output.png>")
    exit(1)
}

let sourcePath = arguments[1]
let outputPath = arguments[2]

guard let whale = NSImage(contentsOfFile: sourcePath) else {
    print("无法读取原图: \(sourcePath)")
    exit(1)
}

let canvas: CGFloat = 1024
let inset: CGFloat = 82                 // macOS 图标四周留白
let plateRect = NSRect(x: inset, y: inset,
                       width: canvas - inset * 2,
                       height: canvas - inset * 2)
let radius = plateRect.width * 0.2237   // macOS 圆角比例
let brandBlue = NSColor(srgbRed: 77 / 255.0, green: 107 / 255.0, blue: 254 / 255.0, alpha: 1.0)

/// 等比缩放到目标框内并居中
func aspectFit(_ size: NSSize, in rect: NSRect) -> NSRect {
    guard size.width > 0, size.height > 0 else { return rect }
    let scale = min(rect.width / size.width, rect.height / size.height)
    let width = size.width * scale
    let height = size.height * scale
    return NSRect(x: rect.midX - width / 2, y: rect.midY - height / 2,
                  width: width, height: height)
}

/// 把纯黑剪影染成指定颜色，返回新的透明底图
func tinted(_ image: NSImage, color: NSColor, size: NSSize) -> NSImage {
    let tintedImage = NSImage(size: size)
    tintedImage.lockFocus()
    image.draw(in: NSRect(origin: .zero, size: size), from: .zero,
               operation: .sourceOver, fraction: 1.0)
    color.setFill()
    NSRect(origin: .zero, size: size).fill(using: .sourceAtop)
    tintedImage.unlockFocus()
    return tintedImage
}

let whaleInset = plateRect.width * 0.15
let whaleRect = aspectFit(whale.size, in: plateRect.insetBy(dx: whaleInset, dy: whaleInset))
let blueWhale = tinted(whale, color: brandBlue, size: whaleRect.size)

let image = NSImage(size: NSSize(width: canvas, height: canvas))
image.lockFocus()

let context = NSGraphicsContext.current!.cgContext
context.clear(CGRect(x: 0, y: 0, width: canvas, height: canvas))

// 底板：上白下极浅蓝的垂直渐变
let plate = NSBezierPath(roundedRect: plateRect, xRadius: radius, yRadius: radius)
plate.addClip()
NSGradient(colors: [
    NSColor.white,
    NSColor(srgbRed: 0.90, green: 0.93, blue: 0.99, alpha: 1.0)
])!.draw(in: plate, angle: -90)

// 细描边：浅底图标在浅色桌面上不至于糊边
NSColor(srgbRed: 0.80, green: 0.84, blue: 0.92, alpha: 1.0).setStroke()
plate.lineWidth = 4
plate.stroke()

blueWhale.draw(in: whaleRect, from: .zero, operation: .sourceOver, fraction: 1.0)

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    print("生成 PNG 失败")
    exit(1)
}

try! png.write(to: URL(fileURLWithPath: outputPath))
print(outputPath)
