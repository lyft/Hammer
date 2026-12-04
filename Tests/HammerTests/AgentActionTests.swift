import Hammer
import HammerAgent
import HammerAgentCore
import SwiftUI
import UIKit
import XCTest

@MainActor
final class AgentActionTests: XCTestCase {
    private var agent: HammerAgent!
    private var hostEventGenerator: EventGenerator?

    override func setUp() async throws {
        try await super.setUp()
        self.agent = HammerAgent(port: 0)
        try await self.agent.start()
    }

    override func tearDown() async throws {
        self.agent.stop()
        try await self.hostEventGenerator?.finish()
        self.hostEventGenerator = nil
        try await super.tearDown()
    }

    func testDescribeListsCustomActions() async throws {
        try await self.present(self.card(actions: [self.action("Dismiss")]))

        let (data, _) = try await self.agent.run("describe")

        let output = try XCTUnwrap(String(bytes: data, encoding: .utf8))
        XCTAssertTrue(output.contains(#""actions":[{"kind":"custom","label":"Dismiss"}]"#), output)
    }

    func testPerformActionRunsTheCustomActionsHandler() async throws {
        var dismissed = false
        try await self.present(self.card(actions: [
            self.action("Share", runs: false),
            UIAccessibilityCustomAction(name: "Dismiss") { _ in
                dismissed = true
                return true
            },
        ]))

        let (_, status) = try await self.performAction("Dismiss")

        XCTAssertEqual(status, 200)
        XCTAssertTrue(dismissed)
    }

    func testPerformActionRunsATargetsSelector() async throws {
        let target = ActionTarget()
        try await self.present(self.card(actions: [
            UIAccessibilityCustomAction(name: "Dismiss", target: target,
                                        selector: #selector(ActionTarget.dismiss)),
        ]))

        let (_, status) = try await self.performAction("Dismiss")

        XCTAssertEqual(status, 200)
        XCTAssertEqual(target.count, 1)
    }

    func testPerformActionThatDidntRunFails() async throws {
        try await self.present(self.card(actions: [self.action("Share", runs: false)]))

        let (data, _) = try await self.performAction("Share")

        XCTAssertEqual(try JSONDecoder().decode(AgentErrorBody.self, from: data).code, .failed)
    }

    func testPerformActionWithAnUnknownLabelListsTheActions() async throws {
        try await self.present(self.card(actions: [self.action("Dismiss")]))

        let (data, status) = try await self.performAction("Delete")

        XCTAssertEqual(status, 400)
        let body = try JSONDecoder().decode(AgentErrorBody.self, from: data)
        XCTAssertEqual(body.code, .invalidArguments)
        XCTAssertEqual(body.hint, "Its actions are Dismiss (custom)")
    }

    func testPerformActionOnADisabledElementFails() async throws {
        var dismissed = false
        let card = self.card(actions: [
            UIAccessibilityCustomAction(name: "Dismiss") { _ in
                dismissed = true
                return true
            },
        ])
        card.accessibilityTraits.insert(.notEnabled)
        try await self.present(card)

        let (data, _) = try await self.performAction("Dismiss")

        let body = try JSONDecoder().decode(AgentErrorBody.self, from: data)
        XCTAssertEqual(body.code, .failed)
        XCTAssertTrue(body.error.contains("not enabled"), body.error)
        XCTAssertFalse(dismissed)
    }

    func testPerformActionOnACoveredElementIsNotHittable() async throws {
        var dismissed = false
        let container = UIView()
        container.setSize(width: 300, height: 100)
        let card = self.card(actions: [
            UIAccessibilityCustomAction(name: "Dismiss") { _ in
                dismissed = true
                return true
            },
        ])
        let cover = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 100))
        container.addSubview(card)
        container.addSubview(cover)
        try await self.present(container)

        let (data, _) = try await self.performAction("Dismiss")

        let body = try JSONDecoder().decode(AgentErrorBody.self, from: data)
        XCTAssertEqual(body.code, .notHittable)
        XCTAssertFalse(dismissed)
    }

    func testPerformActionRunsASwiftUIAction() async throws {
        let model = ActionModel()
        self.hostEventGenerator = try await EventGenerator(view: Text("Confirm your email")
            .frame(width: 300, height: 100)
            .accessibilityIdentifier("card")
            .accessibilityAction(named: "Dismiss") { model.count += 1 })

        let (data, _) = try await self.agent.run("describe")
        let (_, status) = try await self.performAction("Dismiss")

        let output = try XCTUnwrap(String(bytes: data, encoding: .utf8))
        XCTAssertTrue(output.contains(#""actions":[{"kind":"custom","label":"Dismiss"}]"#), output)
        XCTAssertEqual(status, 200)
        XCTAssertEqual(model.count, 1)
    }

    func testPerformActionRunsACombinedChildsButton() async throws {
        guard #available(iOS 18, *) else {
            throw XCTSkip("SwiftUI lists a combined child's button as a custom action from iOS 18")
        }

        let model = ActionModel()
        self.hostEventGenerator = try await EventGenerator(view: VStack {
            Text("Confirm your email")
            Button("Verify") { model.count += 1 }
        }
        .frame(width: 300, height: 100)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("card"))

        let (_, status) = try await self.performAction("Verify")

        XCTAssertEqual(status, 200)
        XCTAssertEqual(model.count, 1)
    }

    private func performAction(_ label: String) async throws -> (Data, Int) {
        return try await self.agent.run("perform_action", ["identifier": "card", "action": .string(label)])
    }

    private func action(_ name: String, runs: Bool = true) -> UIAccessibilityCustomAction {
        return UIAccessibilityCustomAction(name: name) { _ in runs }
    }

    private func card(actions: [UIAccessibilityCustomAction]) -> UIView {
        let card = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 100))
        card.isAccessibilityElement = true
        card.accessibilityIdentifier = "card"
        card.accessibilityLabel = "Confirm your email"
        card.accessibilityCustomActions = actions
        return card
    }

    private func present(_ view: UIView) async throws {
        if view.constraints.isEmpty {
            view.setSize(width: view.frame.width, height: view.frame.height)
        }
        self.hostEventGenerator = try await EventGenerator(view: view)
    }
}

private final class ActionTarget: NSObject {
    var count = 0

    @objc
    func dismiss() -> Bool {
        self.count += 1
        return true
    }
}

@MainActor
private final class ActionModel {
    var count = 0
}
