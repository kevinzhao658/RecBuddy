import CoreImage
import ImageIO
import Observation
import UIKit

/// A photo someone picked as their background. It's kept on this phone only, one
/// per account, so it never shows on the sign-in screen or for another account.
@Observable @MainActor
final class OwnBackground {
    static let shared = OwnBackground(folder: .applicationSupportDirectory.appending(path: "Backgrounds"))

    enum Failure: Error { case unreadable, signedOut }

    private(set) var image: UIImage?
    /// How much to darken it, from how bright it is.
    private(set) var shade = 0.0
    private let folder: URL
    private var owner: String?

    init(folder: URL) { self.folder = folder }

    /// Shows this account's photo, or none when signed out.
    func open(owner: String?) {
        guard owner != self.owner else { return }
        self.owner = owner
        image = file.flatMap { UIImage(contentsOfFile: $0.path) }
        shade = image.map(Self.shade(for:)) ?? 0
    }

    func save(_ data: Data) async throws {
        guard let owner, var file else { throw Failure.signedOut }
        guard let jpeg = await Task.detached(operation: { Self.shrunk(data) }).value,
              let picture = UIImage(data: jpeg) else { throw Failure.unreadable }
        guard owner == self.owner else { throw Failure.signedOut }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try jpeg.write(to: file, options: .atomic)
        // Kept on this phone, so out of iCloud backups too. Each write makes a new file, so set it every time.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try file.setResourceValues(values)
        image = picture
        shade = Self.shade(for: picture)
    }

    func remove() {
        if let file { try? FileManager.default.removeItem(at: file) }
        image = nil
        shade = 0
    }

    private var file: URL? { owner.map { folder.appending(path: "\($0).jpg") } }

    /// Upright, and no taller than the largest iPhone screen.
    nonisolated private static func shrunk(_ data: Data) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2868,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: small).jpegData(compressionQuality: 0.85)
    }

    private static func shade(for image: UIImage) -> Double {
        guard let input = CIImage(image: image),
              let average = CIFilter(name: "CIAreaAverage", parameters: [
                  kCIInputImageKey: input, kCIInputExtentKey: CIVector(cgRect: input.extent),
              ])?.outputImage else { return 0.7 }
        var c = [UInt8](repeating: 0, count: 4)
        CIContext().render(average, toBitmap: &c, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                           format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        return shade(brightness: (0.299 * Double(c[0]) + 0.587 * Double(c[1]) + 0.114 * Double(c[2])) / 255)
    }

    /// The same range as the app's own scenes: a dark photo is treated like night, a bright one like day.
    nonisolated static func shade(brightness: Double) -> Double { min(0.7, 0.5 + max(0, brightness - 0.15) * 0.5) }
}
