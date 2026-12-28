import CoreImage
import Foundation
import UIKit

enum MangaThemeEngine {
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    static var wallpapersDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("manga_wallpapers", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func saveWallpaperImage(_ image: UIImage) -> String? {
        let normalized = downscaleUpright(image, maxDimension: 1280)
        guard let data = normalized.jpegData(compressionQuality: 0.86) else { return nil }
        let filename = "\(UUID().uuidString).jpg"
        let url = wallpapersDirectory.appendingPathComponent(filename)
        do {
            try data.write(to: url, options: [.atomic])
            return filename
        } catch {
            return nil
        }
    }

    static func loadWallpaperImage(filename: String) -> UIImage? {
        let url = wallpapersDirectory.appendingPathComponent(filename)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    static func deleteWallpaperImage(filename: String) {
        let url = wallpapersDirectory.appendingPathComponent(filename)
        try? FileManager.default.removeItem(at: url)
    }

    /// 归一化方向并合理缩放，避免高分辨率大图占用过多内存或 CoreImage 后旋转
    static func downscaleUpright(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        guard size.width > 0 && size.height > 0 else { return image }
        let longest = max(size.width, size.height)
        let scale = longest > maxDimension ? (maxDimension / longest) : 1.0
        let targetSize = CGSize(width: round(size.width * scale), height: round(size.height * scale))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    /// 将任意彩色或黑白二次元图转成高对比日漫黑白墨线质感（Noir + 高对比 + 清晰锐化）
    static func makeMonochromeMangaImage(from source: UIImage) -> UIImage {
        guard let cgInput = source.cgImage else { return source }
        let ciInput = CIImage(cgImage: cgInput)

        var current = ciInput

        if let noir = CIFilter(name: "CIPhotoEffectNoir") {
            noir.setValue(current, forKey: kCIInputImageKey)
            if let out = noir.outputImage {
                current = out
            }
        }

        if let controls = CIFilter(name: "CIColorControls") {
            controls.setValue(current, forKey: kCIInputImageKey)
            controls.setValue(0.0, forKey: kCIInputSaturationKey)
            controls.setValue(1.30, forKey: kCIInputContrastKey)
            controls.setValue(0.03, forKey: kCIInputBrightnessKey)
            if let out = controls.outputImage {
                current = out
            }
        }

        if let sharpen = CIFilter(name: "CISharpenLuminance") {
            sharpen.setValue(current, forKey: kCIInputImageKey)
            sharpen.setValue(0.55, forKey: kCIInputSharpnessKey)
            if let out = sharpen.outputImage {
                current = out
            }
        }

        guard let rendered = ciContext.createCGImage(current, from: ciInput.extent) else {
            return source
        }
        return UIImage(cgImage: rendered, scale: source.scale, orientation: .up)
    }
}
