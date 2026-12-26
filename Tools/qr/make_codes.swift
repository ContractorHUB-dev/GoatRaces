import CoreImage
import Foundation

// Prints QR module matrices made by CoreImage, the generator the app uses: one JSON line per code.
let cases: [(String, String)] = [
    ("HTTP://192.168.145.110:4628/R/K7WQ2M", "M"), ("HTTP://192.168.1.5:4628/R/ABCDEF", "M"), ("HTTP://10.0.0.2:4628/R/Z9Y8X7", "L"),
    ("HTTP://255.255.255.255:65535/R/QQQQQQ", "M"), ("http://192.168.145.110:4628/office#r=K7WQ2M", "L"), ("http://192.168.145.110:4628/office#r=K7WQ2M", "M"),
    ("K7WQ2M", "M"), ("K7WQ2M", "H"), ("0123456789012345", "Q"), ("http://goat-races-tv.local:4628/r/K7WQ2M", "Q"),
    ("http://goat-races-tv.local:4628/r/K7WQ2M and some more text to push the version up", "M"),
    ("HTTP://192.168.145.110:4628/R/K7WQ2M", "H"), ("HTTP://192.168.145.110:4628/R/K7WQ2M", "Q"), ("The quick brown fox jumps over the lazy dog 1234567890", "H"),
]
let context = CIContext()
var lines: [String] = []
for (text, level) in cases {
    let filter = CIFilter(name: "CIQRCodeGenerator")!
    filter.setValue(Data(text.utf8), forKey: "inputMessage")
    filter.setValue(level, forKey: "inputCorrectionLevel")
    let image = filter.outputImage!
    let w = Int(image.extent.width), h = Int(image.extent.height)
    var pixels = [UInt8](repeating: 0, count: w * h * 4)
    context.render(image, toBitmap: &pixels, rowBytes: w * 4, bounds: image.extent, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
    var rows: [String] = []
    for y in 0..<h { rows.append((0..<w).map { pixels[(y * w + $0) * 4] < 128 ? "1" : "0" }.joined()) }
    let object: [String: Any] = ["text": text, "level": level, "size": w, "rows": rows]
    lines.append(String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self))
}
print(lines.joined(separator: "\n"))
