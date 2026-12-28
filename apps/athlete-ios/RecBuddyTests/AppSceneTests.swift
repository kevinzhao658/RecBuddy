import Testing
import UIKit
@testable import RecBuddy

struct AppSceneTests {
    @Test func timeOfDayFollowsTheClock() {
        let expected: [(Int, TimeOfDay)] = [(0, .night), (5, .night), (6, .sunset), (7, .sunset), (8, .day), (16, .day),
                                            (17, .sunset), (19, .sunset), (20, .night), (23, .night)]
        for (hour, time) in expected { #expect(TimeOfDay(hour: hour) == time, "\(hour):00") }
    }

    @Test func everySceneHasItsPictures() {
        for scene in AppScene.pictured {
            for time in scene.times {
                #expect(UIImage(named: scene.image(time)) != nil, "\(scene.image(time))")
                #expect(UIImage(named: scene.thumbnail(time)) != nil, "\(scene.thumbnail(time))")
            }
        }
    }

    @Test func auroraStaysOnItsNightPicture() {
        for time in TimeOfDay.allCases { #expect(AppScene.aurora.shown(at: time) == .night) }
        #expect(AppScene.beach.shown(at: .sunset) == .sunset)
    }

    @Test func aMissingPhotoFallsBackToTheAurora() {
        #expect(AppScene.own.available(hasPhoto: false) == .aurora)
        #expect(AppScene.own.available(hasPhoto: true) == .own)
        #expect(AppScene.beach.available(hasPhoto: false) == .beach)
    }
}

@MainActor struct OwnBackgroundTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)

    private func photo(_ color: UIColor, _ size: CGSize = CGSize(width: 4000, height: 3000)) -> Data {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.8) { c in
            color.setFill(); c.fill(CGRect(origin: .zero, size: size))
        }
    }

    @Test func eachAccountSeesOnlyItsOwnPhoto() async throws {
        let store = OwnBackground(folder: folder)
        store.open(owner: "maya")
        try await store.save(photo(.white))
        #expect(store.image != nil)
        store.open(owner: nil)
        #expect(store.image == nil)
        store.open(owner: "marcus")
        #expect(store.image == nil)
        store.open(owner: "maya")
        #expect(store.image != nil)
        store.remove()
        let reopened = OwnBackground(folder: folder)
        reopened.open(owner: "maya")
        #expect(reopened.image == nil)
    }

    /// "Stays on this iPhone" has to include iCloud backups.
    @Test func thePhotoIsLeftOutOfBackups() async throws {
        let store = OwnBackground(folder: folder)
        store.open(owner: "maya")
        for _ in 1...2 { // replacing the photo must not bring it back
            try await store.save(photo(.white, CGSize(width: 300, height: 600)))
            let saved = folder.appending(path: "maya.jpg")
            #expect(try saved.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        }
    }

    @Test func largePhotosShrinkAndBrightOnesDarken() async throws {
        let store = OwnBackground(folder: folder)
        store.open(owner: "maya")
        try await store.save(photo(.white))
        #expect(max(store.image!.size.width, store.image!.size.height) == 2868)
        #expect(store.shade == 0.7)
        try await store.save(photo(.black, CGSize(width: 300, height: 600)))
        #expect(store.shade == 0.5)
    }

    @Test func badFilesAndSignedOutPeopleAreRefused() async {
        let store = OwnBackground(folder: folder)
        await #expect(throws: OwnBackground.Failure.self) { try await store.save(photo(.white)) }
        store.open(owner: "maya")
        await #expect(throws: OwnBackground.Failure.self) { try await store.save(Data("not a photo".utf8)) }
        #expect(store.image == nil)
    }
}
