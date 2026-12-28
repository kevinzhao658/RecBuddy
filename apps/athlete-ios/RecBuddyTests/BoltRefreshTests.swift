import Testing
import UIKit
@testable import RecBuddy

@Suite @MainActor struct BoltRefreshTests {
    @Test func theBoltIsOneClosedOutline() {
        let box = NeonBolt.path.boundingBoxOfPath
        #expect(abs(box.width - 49) < 2 && abs(box.height - 45.5) < 1.5)
        var starts = 0, ends = 0
        NeonBolt.path.applyWithBlock { e in
            if e.pointee.type == .moveToPoint { starts += 1 }
            if e.pointee.type == .closeSubpath { ends += 1 }
        }
        #expect(starts == 1 && ends == 1)
        #expect(NeonBolt.length > 150 && NeonBolt.length < 220)
    }

    @Test func pullingDrawsTheOutlineOnce() {
        #expect(BoltView.drawn(pulled: 0) == 0)
        #expect(BoltView.drawn(pulled: 20) == 0)     // still behind the header
        #expect(BoltView.drawn(pulled: 75) > 0.3 && BoltView.drawn(pulled: 75) < 0.8)
        #expect(BoltView.drawn(pulled: 400) == 1)
    }

    @Test func lightTravelsAroundItWhileLoading() {
        let bolt = BoltView(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
        #expect(!bolt.isRunning)
        bolt.run(lessMotion: false)
        #expect(bolt.isRunning)
        bolt.stop()
        #expect(!bolt.isRunning)
        bolt.run(lessMotion: true)   // lit, but still
        #expect(!bolt.isRunning)
    }

    @Test func itReplacesTheWheelOnTheRightScrollView() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 800, height: 800))
        let left = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let right = UIScrollView(frame: CGRect(x: 400, y: 0, width: 400, height: 800))
        for s in [left, right] { s.refreshControl = UIRefreshControl(); window.addSubview(s) }
        let probe = BoltRefreshProbe(frame: right.frame)
        window.addSubview(probe)
        probe.attach()
        #expect(right.refreshControl?.subviews.contains { $0 is BoltView } == true)
        #expect(left.refreshControl?.subviews.contains { $0 is BoltView } == false)
        probe.attach()   // again: still only one
        #expect(right.refreshControl?.subviews.filter { $0 is BoltView }.count == 1)
    }
}
