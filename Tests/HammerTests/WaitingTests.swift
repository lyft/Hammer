import CoreGraphics
import Hammer
import UIKit
import XCTest

@MainActor
final class WaitingTests: XCTestCase {
    func testWaitUntilVisibleWithIdentifier() async throws {
        let view = UIButton(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        view.accessibilityIdentifier = "my_button"
        view.setContentHuggingPriority(.required, for: .vertical)
        view.setContentHuggingPriority(.required, for: .horizontal)
        view.backgroundColor = .green

        let eventGenerator = try await EventGenerator(view: view)
        try await eventGenerator.waitUntilHittable(timeout: 1)

        view.isHidden = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            view.isHidden = false
        }

        XCTAssertFalse(eventGenerator.viewIsVisible("my_button"))
        try await eventGenerator.waitUntilVisible("my_button", timeout: 1)
        XCTAssertTrue(eventGenerator.viewIsVisible("my_button"))
    }

    func testWaitUntilVisible() async throws {
        let view = UIButton(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        view.accessibilityIdentifier = "my_button"
        view.setContentHuggingPriority(.required, for: .vertical)
        view.setContentHuggingPriority(.required, for: .horizontal)
        view.backgroundColor = .green

        let eventGenerator = try await EventGenerator(view: view)
        try await eventGenerator.waitUntilHittable(timeout: 1)

        view.isHidden = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            view.isHidden = false
        }

        XCTAssertFalse(eventGenerator.viewIsVisible(view))
        try await eventGenerator.waitUntilVisible(view, timeout: 1)
        XCTAssertTrue(eventGenerator.viewIsVisible(view))
    }

    func testWaitUntilVisibleMove() async throws {
        let view = UIButton()
        view.accessibilityIdentifier = "my_button"
        view.backgroundColor = .green

        let scrollView = PatternScrollView()
        scrollView.setSize(width: 300, height: 300)
        scrollView.addSubview(view, at: CGRect(x: 0, y: 400, width: 50, height: 50))

        let eventGenerator = try await EventGenerator(view: scrollView)
        try await eventGenerator.waitUntilHittable(timeout: 1)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            scrollView.scrollRectToVisible(view.frame, animated: false)
        }

        XCTAssertFalse(eventGenerator.viewIsVisible("my_button"))
        try await eventGenerator.waitUntilVisible("my_button", timeout: 1)
        XCTAssertTrue(eventGenerator.viewIsVisible("my_button"))
    }

    func testWaitUntilHittableWithIdentifier() async throws {
        let view = UIButton(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        view.accessibilityIdentifier = "my_button"
        view.setContentHuggingPriority(.required, for: .vertical)
        view.setContentHuggingPriority(.required, for: .horizontal)
        view.backgroundColor = .green

        let eventGenerator = try await EventGenerator(view: view)
        try await eventGenerator.waitUntilHittable(timeout: 1)

        view.isUserInteractionEnabled = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            view.isUserInteractionEnabled = true
        }

        XCTAssertFalse(eventGenerator.viewIsHittable("my_button"))
        try await eventGenerator.waitUntilHittable("my_button", timeout: 1)
        XCTAssertTrue(eventGenerator.viewIsHittable("my_button"))
    }

    func testWaitTimeoutsNameTheElement() async throws {
        let view = UIButton(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        view.accessibilityIdentifier = "my_button"
        view.setContentHuggingPriority(.required, for: .vertical)
        view.setContentHuggingPriority(.required, for: .horizontal)
        view.backgroundColor = .green

        let eventGenerator = try await EventGenerator(view: view)
        try await eventGenerator.waitUntilHittable(timeout: 1)

        do {
            try await eventGenerator.waitUntilExists("my_other_button", timeout: 0.1)
            XCTFail("Waiting for a missing element should throw")
        } catch HammerError.unableToFindElement(let query) {
            XCTAssertEqual(query.identifier, "my_other_button")
        }

        view.isUserInteractionEnabled = false
        do {
            try await eventGenerator.waitUntilHittable("my_button", timeout: 0.1)
            XCTFail("Waiting for an element that ignores touches should throw")
        } catch HammerError.elementIsNotHittable(let query) {
            XCTAssertEqual(query.identifier, "my_button")
        }

        view.isHidden = true
        do {
            try await eventGenerator.waitUntilVisible("my_button", timeout: 0.1)
            XCTFail("Waiting for a hidden element should throw")
        } catch HammerError.elementIsNotVisible(let query) {
            XCTAssertEqual(query.identifier, "my_button")
        }
    }

    func testViewForIdentifierWithTimeout() async throws {
        let view = UIButton(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        view.accessibilityIdentifier = "my_button"
        view.setContentHuggingPriority(.required, for: .vertical)
        view.setContentHuggingPriority(.required, for: .horizontal)
        view.backgroundColor = .green

        let eventGenerator = try await EventGenerator(view: view)
        try await eventGenerator.waitUntilHittable(timeout: 1)

        let button = try await eventGenerator.viewWithIdentifier("my_button", ofType: UIButton.self,
                                                                 timeout: 0.1)
        XCTAssertEqual(button, view)
    }

    func testViewForIdentifierWithInvalidIdentifier() async throws {
        let view = UIButton(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        view.accessibilityIdentifier = "my_button"
        view.setContentHuggingPriority(.required, for: .vertical)
        view.setContentHuggingPriority(.required, for: .horizontal)
        view.backgroundColor = .green

        let eventGenerator = try await EventGenerator(view: view)
        try await eventGenerator.waitUntilHittable(timeout: 1)

        let expectation = XCTestExpectation(description: "View is not found")

        do {
            _ = try eventGenerator.viewWithIdentifier("my_other_button", ofType: UIButton.self)
        } catch HammerError.unableToFindView(let identifier) {
            XCTAssertEqual(identifier, "my_other_button")
            expectation.fulfill()
        }

        await self.fulfillment(of: [expectation], timeout: 1)
    }

    func testTimeoutLeavesOutBlockedMainThread() async throws {
        let eventGenerator = try await EventGenerator(view: UIView())

        var isDone = false
        DispatchQueue.main.async {
            usleep(1_000_000)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isDone = true
            }
        }

        try await eventGenerator.waitUntil(isDone, timeout: 0.5)
    }

    func testTimeoutCountsBusyMainThread() async throws {
        let eventGenerator = try await EventGenerator(view: UIView())

        var isDone = false
        DispatchQueue.main.async {
            let end = CACurrentMediaTime() + 1
            while CACurrentMediaTime() < end {}
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isDone = true
            }
        }

        do {
            try await eventGenerator.waitUntil(isDone, timeout: 0.5)
            XCTFail("Time the main thread is busy should count against the timeout")
        } catch HammerError.waitConditionTimeout {}
    }
}
