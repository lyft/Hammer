import Foundation

/// The commands every agent runs, so clients can describe them before the app is running.
public enum BuiltinCommands {
    /// The parameters that pick what a command acts on: an element, a point, or the window's center.
    ///
    /// - parameter prefix: The prefix of the parameter names, for commands that take two targets.
    /// - parameter role:   What the target is for, used in the summaries.
    ///
    /// - returns: The parameters.
    public static func targetParameters(prefix: String = "", role: String = "element")
        -> [CommandDescriptor.Parameter]
    {
        return [
            .init(prefix + "ref", .string, "The ref of the \(role) from describe."),
            .init(prefix + "identifier", .string, "The accessibility identifier of the \(role)."),
            .init(prefix + "label", .string, "The accessibility label of the \(role)."),
            .init(prefix + "value", .string, "The accessibility value of the \(role)."),
            .init(prefix + "traits", .stringList,
                  "Accessibility traits the \(role) must have, such as button, header or selected."),
            .init(prefix + "x", .number, "The x coordinate in window points, instead of an element."),
            .init(prefix + "y", .number, "The y coordinate in window points, instead of an element."),
        ]
    }

    public static let swipeDirections = ["up", "down", "left", "right"]

    /// The parameters of `describe` on every platform.
    static let describeParameters: [CommandDescriptor.Parameter] = [
        .init("all", .boolean, "Include every visible view, even without accessibility information."),
    ]

    /// The examples of `describe` on every platform.
    static let describeExamples: [CommandDescriptor.Example] = [
        .init("List the elements on screen"),
        .init("Include every view, such as to find one without accessibility information", ["all": true]),
    ]

    public static let describe = CommandDescriptor(
        name: "describe",
        summary: """
            Returns the tree of visible views and accessibility elements in the key window, with their \
            identifier, label, value, traits, accessibility actions, frame in window points and whether \
            touches reach them. Each has a ref, such as e12, that other commands take to target it. \
            Containers without accessibility information are left out unless `all` is set. Other windows of \
            the app, such as a toast's, are left out unless `windows` is set.
            """,
        parameters: describeParameters + [
            .init("windows", .boolean, """
                Also list the app's other visible windows after the key window, such as a toast or banner in \
                a window of its own, in the order they are drawn. Refs in them are for reading: touches go \
                to the key window.
                """),
        ],
        examples: describeExamples + [
            .init("Include a toast or other overlay in a window of its own", ["windows": true]),
        ]
    )

    public static let tap = CommandDescriptor(
        name: "tap",
        summary: """
            Taps an element or a point. Elements match every identifier, label, value and traits given.
            """,
        parameters: targetParameters() + [
            .init("count", .integer, "The number of taps, 2 for a double tap. Defaults to 1."),
        ],
        examples: [
            .init("Tap the element with an accessibility identifier", ["identifier": "sign_in"]),
            .init("Tap the button labeled Continue", ["label": "Continue", "traits": ["button"]]),
            .init("Tap an element from describe", ["ref": "e12"]),
            .init("Double tap a point", ["x": 120, "y": 340, "count": 2]),
        ]
    )

    /// The kinds of accessibility actions: the element's own action, which `tap` usually runs too, and the
    /// actions it adds, such as a card's Dismiss.
    public static let actionKinds = ["activate", "custom"]

    /// The parameters that pick one of an element's accessibility actions.
    public static let actionParameters: [CommandDescriptor.Parameter] = [
        .init("action", .string, "The label of the action, from the element's actions in describe.",
              isRequired: true),
        .init("kind", .choice(actionKinds), """
            The kind of the action, when two have the label: activate for the element's own action, custom \
            for one it adds.
            """),
    ]

    public static let performAction = CommandDescriptor(
        name: "perform_action",
        summary: """
            Runs one of an element's accessibility actions from describe, the way a screen reader runs it, \
            such as a card's button that only a screen reader reaches. Prefer tap, which tests what a touch \
            does: use this only when the action has no touch target or a tap didn't work. It fails like tap \
            when the element isn't visible or hittable, and when it isn't enabled.
            """,
        parameters: elementParameters(role: "element") + actionParameters,
        examples: [
            .init("Run a card's Dismiss action", ["ref": "e7", "action": "Dismiss"]),
        ]
    )

    public static let longPress = CommandDescriptor(
        name: "long_press",
        summary: "Touches an element or a point and holds it.",
        parameters: targetParameters() + [
            .init("duration", .number, "The seconds to hold. Defaults to 2."),
        ],
        examples: [
            .init("Long press a cell to open its menu", ["label": "Inbox", "duration": 1]),
        ]
    )

    public static let swipe = CommandDescriptor(
        name: "swipe",
        summary: """
            Swipes over an element or a point, such as to scroll. Swiping up scrolls the content down.
            """,
        parameters: targetParameters() + [
            .init("direction", .choice(swipeDirections), "The direction the finger moves.",
                  isRequired: true),
            .init("distance", .number, "The points the finger moves. Defaults to 200."),
            .init("duration", .number, "The seconds the swipe takes. Defaults to 0.2."),
        ],
        examples: [
            .init("Scroll a list down to reveal more rows", ["identifier": "results", "direction": "up"]),
            .init("Swipe a cell left to show its actions", ["label": "Inbox", "direction": "left"]),
        ]
    )

    public static let edgeSwipe = CommandDescriptor(
        name: "edge_swipe",
        summary: """
            Swipes from the edge of the screen, such as right from the left edge to go back.
            """,
        parameters: [
            .init("direction", .choice(swipeDirections),
                  "The direction the finger moves, starting from the opposite edge.", isRequired: true),
            .init("distance", .number, "The points the finger moves. Defaults to 200."),
            .init("duration", .number, "The seconds the swipe takes. Defaults to 0.2."),
        ],
        examples: [
            .init("Go back in a navigation controller", ["direction": "right"]),
        ]
    )

    public static let drag = CommandDescriptor(
        name: "drag",
        summary: "Touches an element or a point, moves the finger to another one and lifts it.",
        parameters: targetParameters(role: "element to start from")
            + targetParameters(prefix: "to_", role: "element to end at")
            + [.init("duration", .number, "The seconds the drag takes. Defaults to 0.5.")],
        examples: [
            .init("Move a slider's thumb to a point", ["identifier": "volume", "to_x": 300, "to_y": 420]),
            .init("Drag a row onto another one", ["ref": "e4", "to_ref": "e9", "duration": 1]),
        ]
    )

    static let pinchScale = CommandDescriptor.Parameter("scale", .number, """
        The distance between the fingers at the end divided by the one at the start, such as 2 to zoom in or \
        0.5 to zoom out.
        """, isRequired: true)

    public static let pinch = CommandDescriptor(
        name: "pinch",
        summary: """
            Touches two fingers on either side of an element or a point and moves them apart or together, \
            such as to zoom a map. A scale above 1 spreads them to zoom in, and below 1 brings them together \
            to zoom out.
            """,
        parameters: targetParameters() + [
            pinchScale,
            .init("distance", .number, """
                The points between the fingers when they're farthest apart. Defaults to 200.
                """),
            .init("duration", .number, "The seconds the pinch takes. Defaults to 0.5."),
        ],
        examples: [
            .init("Zoom a map in", ["identifier": "map", "scale": 2]),
            .init("Zoom out around a point", ["x": 200, "y": 400, "scale": 0.5]),
        ]
    )

    public static let accessibilityFocus = CommandDescriptor(
        name: "accessibility_focus",
        summary: """
            Moves VoiceOver's focus to an element without activating it, so VoiceOver speaks it. Touches \
            from Hammer reach the app under VoiceOver, so tap activates the element instead. Returns the \
            element's ref and label and whether a screen reader is running.
            """,
        parameters: targetParameters(),
        examples: [
            .init("Focus the button labeled Continue", ["label": "Continue", "traits": ["button"]]),
            .init("Focus an element from describe", ["ref": "e12"]),
            .init("Focus the element at a point", ["x": 28, "y": 84]),
        ]
    )

    public static let typeText = CommandDescriptor(
        name: "type_text",
        summary: """
            Types text with the hardware keyboard into the focused field. Pass an element to tap it first.
            """,
        parameters: [.init("text", .string, "The text to type.", isRequired: true)] + targetParameters(),
        examples: [
            .init("Tap a field and type into it", ["identifier": "email", "text": "me@example.com"]),
            .init("Type into the field that is already focused", ["text": "hello"]),
        ]
    )

    public static let pressKey = CommandDescriptor(
        name: "press_key",
        summary: "Presses a hardware keyboard key.",
        parameters: [
            .init("key", .string, """
                The key: a character, or a key name such as returnOrEnter, escape, deleteOrBackspace, \
                tab or arrowUp.
                """, isRequired: true),
        ],
        examples: [
            .init("Submit the focused field", ["key": "returnOrEnter"]),
        ]
    )

    public static let waitFor = CommandDescriptor(
        name: "wait_for",
        summary: "Waits until an element exists, is visible, is hittable or is gone.",
        parameters: targetParameters() + [
            .init("condition", .choice(["exists", "visible", "hittable", "gone"]),
                  "What to wait for. Defaults to hittable."),
            .init("timeout", .number, "The seconds to wait. Defaults to 10."),
        ],
        examples: [
            .init("Wait for the next screen after a tap",
                  ["identifier": "home_title", "condition": "visible"]),
            .init("Wait for a spinner to go away", ["identifier": "loading", "condition": "gone"]),
        ]
    )

    public static let waitForIdle = CommandDescriptor(
        name: "wait_for_idle",
        summary: "Waits until the key window has no running animations.",
        parameters: [
            .init("timeout", .number, "The seconds to wait. Defaults to 10."),
        ],
        examples: [
            .init("Wait for a transition to finish before describing the screen"),
        ]
    )

    public static let screenshot = CommandDescriptor(
        name: "screenshot",
        summary: """
            Returns a PNG image of the windows of the app's foreground scene, or of the area of one view, \
            such as to compare it before and after set_property.
            """,
        parameters: elementParameters(role: "view to capture, or none for the screen") + [
            .init("scale", .number, "The pixels per point. Defaults to 1."),
        ],
        examples: [
            .init("See the screen"),
            .init("Capture it at the device's resolution", ["scale": 3]),
            .init("Capture one view", ["ref": "e3", "scale": 2]),
        ]
    )

    /// Every builtin command.
    public static let all = [
        describe, hierarchy, inspect, tap, performAction, longPress, swipe, edgeSwipe, drag, pinch,
        accessibilityFocus, typeText, pressKey, waitFor, waitForIdle, screenshot, setProperty, setConstraint,
        addConstraint, revert,
    ]
}
