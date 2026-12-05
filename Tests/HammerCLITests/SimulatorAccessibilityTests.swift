#if os(macOS)
import CoreGraphics
@testable import HammerCLI
import Testing

private let screenSize = CGSize(width: 402, height: 874)

struct SimulatorAccessibilityTests {
    @Test
    func overlayIsTheFocusedElementsApp() {
        var hitTests = 0
        let pids = SimulatorAccessibility.overlayPids(frontmost: 1, focused: 2, frontmostIsEmpty: true,
                                                      screenSize: screenSize) { _ in
            hitTests += 1
            return 3
        }

        #expect(pids == [2])
        #expect(hitTests == 0)
    }

    @Test
    func emptyFrontmostAppIsHitTestedWhenFocusStaysInIt() {
        let pids = SimulatorAccessibility.overlayPids(frontmost: 1, focused: 1, frontmostIsEmpty: true,
                                                      screenSize: screenSize) { $0.y < 400 ? 1 : 2 }

        #expect(pids == [2])
    }

    @Test
    func hitTestsSkipTheFrontmostAppAndRepeats() {
        var results: [Int32?] = [1, 2, nil, 1, 3, 2]
        let pids = SimulatorAccessibility.overlayPids(frontmost: 1, focused: nil, frontmostIsEmpty: true,
                                                      screenSize: screenSize) { _ in
            results.isEmpty ? nil : results.removeFirst()
        }

        #expect(pids == [2, 3])
    }

    @Test
    func frontmostAppWithElementsIsNotHitTested() {
        let pids = SimulatorAccessibility.overlayPids(frontmost: 1, focused: 1, frontmostIsEmpty: false,
                                                      screenSize: screenSize) { _ in 2 }

        #expect(pids.isEmpty)
    }

    @Test
    func hitTestPointsCoverTheScreenCloserThanAButton() {
        let points = SimulatorAccessibility.hitTestPoints(in: screenSize)
        let rows = Set(points.map(\.y)).sorted()

        #expect(points.allSatisfy { CGRect(origin: .zero, size: screenSize).contains($0) })
        #expect(zip(rows, rows.dropFirst()).allSatisfy { $1 - $0 < 44 })
        #expect(rows.first! < 44 && screenSize.height - rows.last! < 44)
    }
}
#endif
