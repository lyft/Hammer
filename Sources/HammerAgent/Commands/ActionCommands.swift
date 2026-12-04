import Foundation
import Hammer
import HammerAgentCore
import UIKit

/// An accessibility action of an element in describe's output, which `perform_action` runs by its label.
struct AccessibilityAction: Encodable, Equatable {
    static let custom = "custom"

    let kind: String
    let label: String

    /// The element's actions with a name. iOS's own action, `accessibilityActivate()`, has none, so only the
    /// custom actions are listed.
    ///
    /// - parameter object: The view or accessibility element.
    ///
    /// - returns: The actions.
    @MainActor
    static func actions(of object: NSObject) -> [AccessibilityAction] {
        return (object.accessibilityCustomActions ?? []).map {
            AccessibilityAction(kind: Self.custom, label: $0.name)
        }
    }
}

struct PerformActionCommand: AgentCommand {
    struct Arguments: Decodable {
        private enum CodingKeys: String, CodingKey {
            case action
            case kind
        }

        let target: Target
        let action: String
        let kind: String?

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.target = try Target(from: decoder)
            self.action = try container.decode(String.self, forKey: .action)
            self.kind = try container.decodeIfPresent(String.self, forKey: .kind)
        }
    }

    let descriptor = BuiltinCommands.performAction

    @MainActor
    func run(_ arguments: Arguments, in context: AgentContext) async throws -> NoOutput {
        let eventGenerator = try await context.eventGenerator()
        let element = try self.element(for: arguments.target, eventGenerator: eventGenerator,
                                       context: context)
        // Like a tap, the action needs an element a user can reach
        _ = try eventGenerator.windowHitPoint(for: element)
        let ref = context.ref(for: element)
        guard !element.object.accessibilityTraits.contains(.notEnabled) else {
            throw AgentError.failed("Element \(ref) is not enabled",
                                    hint: "Screen readers can't run its actions either")
        }

        // Read when it runs, since the app can change its actions at any time
        let actions = element.object.accessibilityCustomActions ?? []
        let isCustom = (arguments.kind ?? AccessibilityAction.custom) == AccessibilityAction.custom
        let matches = isCustom ? actions.filter { $0.name == arguments.action } : []
        guard let action = matches.first else {
            let listed = AccessibilityAction.actions(of: element.object)
                .map { "\($0.label) (\($0.kind))" }
            throw AgentError.invalidArguments(
                "\(ref) has no action \"\(arguments.action)\"",
                hint: listed.isEmpty ? "It has no accessibility actions"
                    : "Its actions are \(listed.joined(separator: ", "))")
        }

        guard matches.count == 1 else {
            throw AgentError.failed("\(ref) has \(matches.count) actions labeled \"\(arguments.action)\"",
                                    hint: "They can't be told apart, run them with a screen reader",
                                    code: .ambiguousTarget)
        }

        guard action.run() else {
            throw AgentError.failed("The app didn't run the action \"\(arguments.action)\"")
        }

        return NoOutput()
    }

    @MainActor
    private func element(for target: Target, eventGenerator: EventGenerator, context: AgentContext) throws
        -> AccessibilityElement
    {
        if let ref = target.ref {
            guard !ObjectReferences.isWebElementRef(ref) else {
                throw AgentError.invalidArguments("Elements of web pages have no accessibility actions",
                                                  hint: "Tap the element instead")
            }

            return try context.element(for: ref)
        }

        guard let query = target.query else {
            throw AgentError.invalidArguments("This command needs an element", hint: """
                Pass the element's ref from describe, or any of identifier, label, value and traits
                """)
        }

        return try eventGenerator.element(matching: query)
    }
}

extension UIAccessibilityCustomAction {
    /// Runs the action as VoiceOver does, through its handler or its target's selector.
    ///
    /// - returns: If the app reports the action ran.
    @MainActor
    fileprivate func run() -> Bool {
        if let handler = self.actionHandler {
            return handler(self)
        }

        guard let target = self.target as? NSObject, target.responds(to: self.selector) else {
            return false
        }

        typealias Method = @convention(c) (NSObject, Selector, UIAccessibilityCustomAction) -> Bool
        let method = unsafeBitCast(target.method(for: self.selector), to: Method.self)
        return method(target, self.selector, self)
    }
}
