import SwiftUI
import UIKit
import CoreImage

/// Loads bundled cover art and works out a colour for each cover.
@MainActor
enum Art {
    private static let thumbs = NSCache<NSString, UIImage>()
    private static let fulls = NSCache<NSString, UIImage>()
    private static var colours: [String: UIColor] = [:]
    private static let context = CIContext(options: [.workingColorSpace: NSNull()])

    private static func url(for name: String) -> URL? {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        return Bundle.main.url(forResource: base, withExtension: ext)
            ?? Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "Art")
    }

    /// Full-size cover, for the detail page and sharing.
    static func image(_ name: String?) -> UIImage? {
        guard let name else { return nil }
        if let hit = fulls.object(forKey: name as NSString) { return hit }
        guard let url = url(for: name), let img = UIImage(contentsOfFile: url.path) else { return nil }
        fulls.setObject(img, forKey: name as NSString)
        return img
    }

    /// Decoded thumbnail for grids and lists.
    static func thumbnail(_ name: String?, side: CGFloat = 320) -> UIImage? {
        guard let name else { return nil }
        let key = "\(name)@\(Int(side))" as NSString
        if let hit = thumbs.object(forKey: key) { return hit }
        guard let full = image(name) else { return nil }
        let thumb = full.preparingThumbnail(of: CGSize(width: side, height: side)) ?? full
        thumbs.setObject(thumb, forKey: key)
        return thumb
    }

    /// Average colour of the cover, nudged so it works as a background tint and a button fill.
    static func colour(for record: Record) -> Color {
        guard let name = record.art else { return record.categoryStyle.color }
        if let c = colours[name] { return Color(uiColor: c) }
        guard let img = thumbnail(name, side: 64), let ci = CIImage(image: img),
              let filter = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: ci.extent)]),
              let out = filter.outputImage else { return record.categoryStyle.color }
        var px = [UInt8](repeating: 0, count: 4)
        context.render(out, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(red: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
            .getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        // Keep it rich enough to read as a colour, dark enough to carry white text.
        let sat = s < 0.08 ? s : min(max(s * 1.25, 0.25), 0.85) // leave black-and-white covers grey
        let tuned = UIColor(hue: h, saturation: sat, brightness: min(max(b, 0.32), 0.62), alpha: 1)
        colours[name] = tuned
        return Color(uiColor: tuned)
    }
}
