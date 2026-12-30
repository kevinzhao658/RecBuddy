import Testing
import UIKit
@testable import RecBuddy

struct ImageShrinkTests {
    /// Any photo the picker returns, of any size, uploads as a small JPEG.
    @Test func aProfilePhotoIsASmallJPEG() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let big = UIGraphicsImageRenderer(size: CGSize(width: 4000, height: 3000), format: format).pngData { ctx in
            UIColor.green.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 4000, height: 3000))
        }
        let data = try #require(ImageShrink.jpegForAvatar(big))
        #expect(Array(data.prefix(2)) == [0xFF, 0xD8])
        let cg = try #require(UIImage(data: data)?.cgImage)
        #expect(cg.width == 1024 && cg.height == 768)
    }
    @Test func somethingThatIsNotAPhotoIsRefused() {
        #expect(ImageShrink.jpegForAvatar(Data("hello".utf8)) == nil)
    }
}
