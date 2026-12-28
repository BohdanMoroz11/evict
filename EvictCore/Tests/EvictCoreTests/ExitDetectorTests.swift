import Foundation
import Testing
@testable import EvictCore

/// Builds synthetic walks second by second.
private struct Walk {
    var samples: [SensorSample] = []
    var time = Date(timeIntervalSince1970: 1_000_000)
    var height = 0.0
    var steps = 0

    mutating func add(_ reading: SensorSample.Reading) {
        samples.append(SensorSample(time: time, reading: reading))
    }

    mutating func climb(_ metres: Double, seconds: Int, steps count: Int = 0) {
        for _ in 0..<seconds {
            time += 1
            height += metres / Double(seconds)
            add(.altitude(metres: height))
        }
        steps += count
        add(.steps(total: steps))
    }

    /// Fixes one second apart.
    mutating func stand(east: Double, accuracy: Double, seconds: Int) {
        for _ in 0..<seconds {
            time += 1
            add(.position(east: east, north: 0, accuracy: accuracy))
        }
    }

    func proof(_ thresholds: ExitThresholds = .init()) -> ExitProof? {
        var detector = ExitDetector(thresholds: thresholds)
        return samples.lazy.compactMap { detector.ingest($0) }.first
    }
}

@Suite struct ExitDetectorTests {
    @Test(arguments: [(30, 0), (100, 90)]) // elevator, stairs
    func descentThenGPSFix(seconds: Int, steps: Int) {
        var walk = Walk()
        walk.add(.wifi(connected: true))
        walk.climb(0, seconds: 60, steps: 20)
        walk.climb(-10, seconds: seconds, steps: steps)
        #expect(walk.proof() == nil)
        walk.stand(east: 60, accuracy: 18, seconds: 20)
        #expect(walk.proof() == nil)
        walk.stand(east: 60, accuracy: 18, seconds: 1)
        #expect(walk.proof() == .descentAndPosition)
    }

    /// What ended the first two real mornings too early: stray fixes about 50 m off.
    @Test func strayFixesInTheElevatorAndLobbyAreNotAnExit() {
        var walk = Walk()
        walk.climb(-8, seconds: 8)
        walk.add(.position(east: 47, north: 0, accuracy: 19))
        walk.climb(-4, seconds: 4)
        walk.add(.position(east: 70, north: 0, accuracy: 21))
        walk.stand(east: 51, accuracy: 21, seconds: 60)
        walk.stand(east: 70, accuracy: 21, seconds: 10)
        walk.stand(east: 10, accuracy: 21, seconds: 1)
        walk.stand(east: 70, accuracy: 21, seconds: 10)
        #expect(walk.proof() == nil)
    }

    @Test func fixesDuringTheRideDoNotCount() {
        var walk = Walk()
        for _ in 0..<40 {
            walk.climb(-1, seconds: 1)
            walk.add(.position(east: 70, north: 0, accuracy: 20))
        }
        #expect(walk.proof() == nil)
    }

    @Test func sparseFixesAreNotEnough() {
        var walk = Walk()
        walk.climb(-10, seconds: 30)
        for _ in 0..<3 {
            walk.add(.position(east: 70, north: 0, accuracy: 20))
            walk.time += 30
        }
        #expect(walk.proof() == nil)
    }

    @Test func descentThenWalkingWithoutWifi() {
        var walk = Walk()
        walk.add(.wifi(connected: true))
        walk.climb(-10, seconds: 30)
        walk.add(.wifi(connected: false))
        walk.climb(0, seconds: 20, steps: 30)
        #expect(walk.proof() == nil) // lobby
        walk.climb(0, seconds: 40, steps: 100)
        #expect(walk.proof() == .descentAndSteps)
    }

    @Test func pacingAroundTheFlatIsNotAnExit() {
        var walk = Walk()
        walk.add(.wifi(connected: false))
        for _ in 0..<20 { walk.climb(0, seconds: 30, steps: 50) }
        walk.add(.position(east: 60, north: 0, accuracy: 80)) // vague indoor fix
        walk.add(.position(east: 40, north: 0, accuracy: 15)) // drifting indoor fix
        #expect(walk.proof() == nil)
    }

    @Test func goingBackUpCancelsTheDescent() {
        var walk = Walk()
        walk.climb(-10, seconds: 30)
        walk.climb(10, seconds: 30)
        walk.add(.wifi(connected: false))
        walk.climb(0, seconds: 60, steps: 200)
        walk.stand(east: 65, accuracy: 20, seconds: 60)
        #expect(walk.proof() == nil)
    }

    @Test func secondDescentStillCounts() {
        var walk = Walk()
        walk.climb(-10, seconds: 30)
        walk.climb(10, seconds: 30)
        walk.climb(-10, seconds: 30)
        walk.stand(east: 65, accuracy: 20, seconds: 30)
        #expect(walk.proof() == .descentAndPosition)
    }

    @Test func weatherDriftIsNotADescent() {
        var walk = Walk()
        walk.climb(-16, seconds: 2 * 3600)
        walk.stand(east: 65, accuracy: 20, seconds: 60)
        #expect(walk.proof() == nil)
    }

    @Test func farAwayNeedsNoBarometer() {
        var walk = Walk()
        walk.stand(east: 200, accuracy: 20, seconds: 2)
        #expect(walk.proof() == nil)
        walk.stand(east: 200, accuracy: 20, seconds: 1)
        #expect(walk.proof() == .farAway)
    }

    @Test func preciseFixesHeldLongEnoughNeedNoDescent() {
        var walk = Walk()
        for _ in 0..<20 {
            walk.add(.position(east: 60, north: 0, accuracy: 8))
            walk.time += 1
        }
        #expect(walk.proof() == nil)
        walk.add(.position(east: 60, north: 0, accuracy: 8))
        #expect(walk.proof() == .heldPosition)
    }

    @Test func jumpingIndoorFixesAreNotHeld() {
        var walk = Walk()
        for i in 0..<120 {
            walk.add(.position(east: i % 10 == 0 ? 15 : 60, north: 0, accuracy: 8))
            walk.time += 1
        }
        #expect(walk.proof() == nil)
    }

    @Test func invalidFixIsIgnored() {
        var walk = Walk()
        walk.add(.position(east: 5000, north: 0, accuracy: -1))
        #expect(walk.proof() == nil)
    }

    @Test func calibrationSetsDescentFromTheRealDrop() throws {
        var walk = Walk()
        walk.climb(0, seconds: 30)
        walk.climb(-24, seconds: 60)
        walk.add(.marker(Calibration.outMarker))
        walk.time += 1
        walk.climb(-20, seconds: 60) // downhill afterwards must not count
        let calibration = try #require(Calibration(walk: walk.samples))
        #expect(abs(calibration.drop - 24) < 0.01)
        #expect(abs(calibration.thresholds.descentMetres - 16) < 0.01)
        #expect(Calibration(walk: [walk.samples[0]]) == nil)
    }

    @Test func logRoundTripsAndToleratesACutOffLine() throws {
        var walk = Walk()
        walk.climb(-1, seconds: 2)
        walk.add(.position(east: 1, north: -2, accuracy: 3))
        walk.add(.wifi(connected: false))
        walk.add(.marker("out"))
        let text = try walk.samples.map(SampleLog.encode).joined(separator: "\n")
        #expect(SampleLog.decode(text + "\n{\"time\":12") == walk.samples)
    }
}
