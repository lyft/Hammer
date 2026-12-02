import Foundation
import Hammer
import HammerAgentCore
import UIKit

struct AccessibilityFocusCommand: AgentCommand {
    struct Output: Encodable {
        let ref: String
        let label: String?
        let screenReaderRunning: Bool

        private enum CodingKeys: String, CodingKey {
            case ref
            case label
            case screenReaderRunning = "screen_reader_running"
        }
    }

    let descriptor = BuiltinCommands.accessibilityFocus

    @MainActor
    func run(_ arguments: Target, in context: AgentContext) async throws -> Output {
        let element = try await self.element(for: arguments, in: context)
        UIAccessibility.post(notification: .layoutChanged, argument: element.object)
        return Output(ref: context.ref(for: element), label: element.object.accessibilityLabel,
                      screenReaderRunning: UIAccessibility.isVoiceOverRunning)
    }

    @MainActor
    private func element(for target: Target, in context: AgentContext) async throws -> AccessibilityElement {
        if let ref = target.ref {
            return try context.element(for: ref)
        }

        if let query = target.query {
            return try await context.eventGenerator().element(matching: query)
        }

        guard let point = target.point else {
            throw AgentError.invalidArguments("accessibility_focus needs an element", hint: """
                Pass the element's ref from describe, any of identifier, label, value and traits, or x and y
                """)
        }

        let snapshot = try await context.eventGenerator().elementSnapshot()
        guard let element = Self.smallestElement(at: point, in: snapshot) else {
            throw AgentError.failed("No accessibility element is at \(point.x), \(point.y)",
                                    hint: "Call describe to find the element's frame", code: .notFound)
        }

        return element
    }

    static func smallestElement(at point: CGPoint, in snapshot: ElementSnapshot) -> AccessibilityElement? {
        var best: ElementSnapshot?
        func visit(_ node: ElementSnapshot) {
            if node.isVisible, node.element.object.isAccessibilityElement, node.frame.contains(point),
               best.map({ node.frame.width * node.frame.height < $0.frame.width * $0.frame.height }) ?? true
            {
                best = node
            }

            node.children.forEach(visit)
        }

        visit(snapshot)
        return best?.element
    }
}
