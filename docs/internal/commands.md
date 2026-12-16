# Built-in commands

The behavior of every built-in command, detailed enough to implement it in another agent. The [HTTP API](http-api.md) covers how commands are called and how errors are returned.

The descriptors in [BuiltinCommands.swift](../../Sources/HammerAgentCore/BuiltinCommands.swift) and [BuiltinCommands+Editing.swift](../../Sources/HammerAgentCore/BuiltinCommands+Editing.swift) are the source of truth for names, parameters, summaries and examples. The implementations are in [Sources/HammerAgent/Commands](../../Sources/HammerAgent/Commands). Keep this page in sync when changing either.

Android agents run most of these commands too, with the rules in [On Android](#on-android).

| Command | Kind | Platform |
| --- | --- | --- |
| [`describe`](#describe) | Screen | Core |
| [`hierarchy`](#hierarchy) | Screen | Core, with platform view types |
| [`inspect`](#inspect) | Screen | UIKit |
| [`screenshot`](#screenshot) | Screen | Core |
| [`tap`](#tap) | Gesture | Core |
| [`perform_action`](#perform_action) | Accessibility action | Core |
| [`long_press`](#long_press) | Gesture | Core |
| [`swipe`](#swipe) | Gesture | Core |
| [`edge_swipe`](#edge_swipe) | Gesture | Core |
| [`drag`](#drag) | Gesture | Core |
| [`pinch`](#pinch) | Gesture | Core |
| [`accessibility_focus`](#accessibility_focus) | Accessibility | Core |
| [`type_text`](#type_text) | Keyboard | Core |
| [`press_key`](#press_key) | Keyboard | Core, with platform key names |
| [`wait_for`](#wait_for) | Waiting | Core |
| [`wait_for_idle`](#wait_for_idle) | Waiting | Core |
| [`set_property`](#set_property) | Live editing | UIKit |
| [`set_constraint`](#set_constraint) | Live editing | UIKit (Auto Layout) |
| [`add_constraint`](#add_constraint) | Live editing | UIKit (Auto Layout) |
| [`revert`](#revert) | Live editing | Core |

Core commands should behave the same on every platform. UIKit commands depend on UIKit concepts; another platform would implement its own equivalent under the same name only if the arguments and output keep the same shape.

## Shared behavior

### Each run

- Commands run one at a time. Each run gets an event generator for the key window of the foreground active scene, created on first use and finished after the command, so no touch or key stays down between commands.
- If there is no foreground key window, the command fails with `not_ready`. If the window isn't ready for interaction (backgrounded, not rendering, presenting), Hammer fails with `not_ready`.
- Gestures wait for the app to process each event before returning.
- Commands without output return `{}`.

### Arguments

Arguments are validated against the descriptor before the command runs: unknown names, missing required ones and values of the wrong type fail with `invalid_arguments`. `integer` accepts only whole numbers, `stringList` only arrays of strings, `choice` only one of its values. Then each command checks the rules listed in its section.

### Targets

Most commands take a target, from these parameters:

| Parameter | Type | Meaning |
| --- | --- | --- |
| `ref` | string | A ref from `describe`, `hierarchy` or `inspect`, such as `e12`. |
| `identifier` | string | Accessibility identifier. |
| `label` | string | Accessibility label. |
| `value` | string | Accessibility value. |
| `traits` | stringList | Accessibility traits the element must all have. |
| `x`, `y` | number | A point in window points. |

Commands with a second target, `drag` and `add_constraint`, take the same parameters prefixed with `to_`.

- **One kind:** a target is a ref, a query (any of `identifier`, `label`, `value`, `traits`) or a point. Passing more than one kind, or only one of `x` and `y`, fails with `invalid_arguments`.
- **Empty:** with no target, gestures use the center of the window. Commands that need a target say so.
- **Traits:** `button`, `link`, `header`, `searchField`, `image`, `selected`, `playsSound`, `keyboardKey`, `staticText`, `summaryElement`, `notEnabled`, `updatesFrequently`, `startsMediaSession`, `adjustable`, `allowsDirectInteraction`, `causesPageTurn`, `tabBar`, `toggleButton`, `supportsZoom`. Unknown names fail with `invalid_arguments` and suggest the closest one.
- **Matching:** every query field given must equal the element's, and the element must have every trait given. Matches that activate at the same point (within 1 point), like a button and its title label, count as one. Of the rest, visible ones are preferred, then actionable ones (controls, or elements with the `button`, `link` or `adjustable` trait). If more than one is left, the command fails with `ambiguous_target`. If none match, `not_found`.
- **Touch location:** for a view, the center of its visible area. For an accessibility element that isn't a view, such as a SwiftUI one, its activation point. For a point, the point itself.
- **Visible:** a view is visible when it and every superview are not hidden, have an alpha of at least 0.01, and it is at least partly inside every clipping superview. Touching an element that isn't visible fails with `not_visible`.
- **Hittable:** a view is hittable when it is visible and a hit test at its touch location lands on it or a subview, with user interaction enabled on the way. Touching one that isn't fails with `not_hittable`.
- **Views:** commands that act on a view (`hierarchy`, `inspect`, `screenshot` and the live editing commands) resolve a point to the topmost view hit at it, and fail with `invalid_arguments` when a ref or query resolves to an accessibility element that isn't a view.
- **Web pages:** on iOS, a query that matches no view or accessibility element is matched against the elements of the window's `WKWebView` pages, with the same preference for visible and then actionable ones. A visible view or accessibility element wins over a web element, and a visible web element over a view that isn't visible. A web element's touch location is the center of its first line inside the page's viewport and the web view. It is visible when that part, clipped by the element's scrolling and clipping ancestors, isn't empty and the element isn't `visibility: hidden` or inside an element with `opacity: 0`, and hittable when it is the page's topmost element there and a hit test there lands in the web view. Reads wait up to 3 seconds for the web view to stop scrolling, and touches up to 3 seconds for the page to load and render. `type_text` with a web field waits up to 3 seconds for the field to take the focus before it types, and fails with `timed_out` otherwise. The error says if the page gave the focus to another element (such as `input#other`), didn't give it at all, or gave it while no view of the web view is the app's first responder. See [Web pages](../cli/web-pages.md) for what the page's elements are.

### Refs

- Refs are `e` plus a number for views and elements, `c` plus a number for constraints, and `w` plus a number for elements of web pages. Numbers increase for the life of the agent and are never reused.
- A `w` ref finds its element on the page again each time it is used, so it follows the element when the page scrolls. It fails with `not_found` once the element is removed or the web view loads another page, and with `invalid_arguments` for commands that take a view. A web view's refs are dropped when it loads another page, and it keeps at most 2000, dropping the ones `describe` returned longest ago but never those of the latest `describe`, so a page that keeps changing doesn't grow them forever.
- The same object keeps its ref while it is alive. Objects are held weakly, and refs of released objects are dropped the next time `describe`, `hierarchy` or `inspect` runs.
- A ref that is unknown, of the wrong kind or whose object is gone fails with `invalid_arguments`.

### Shapes

Frames are objects in window points, rounded to a tenth of a point in `describe` and to a hundredth elsewhere:

```json
{"x": 16, "y": 120, "width": 343, "height": 44}
```

`type` fields are the runtime class name of the view or element, such as `UIButton` or `SwiftUI.AccessibilityNode`. Optional fields are left out rather than set to `null`, unless a section says otherwise.

## Screen

### describe

Returns the visible accessibility tree of the key window.

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| `all` | boolean | `false` | Include visible views without accessibility information. |

The output is an array of root nodes:

```json
[
  {
    "ref": "e3",
    "type": "UIButton",
    "identifier": "sign_in",
    "label": "Sign In",
    "traits": ["button"],
    "frame": {"x": 16, "y": 600, "width": 343, "height": 50},
    "hittable": true
  }
]
```

- **Fields:** `ref`, `type`, `frame` and `hittable` are always present. `identifier`, `label` and `value` are left out when empty, `traits`, `actions` and `children` when there are none.
- **Actions:** `actions` lists the accessibility actions a screen reader offers on the element by name, as objects with a `kind` and a `label`, such as `{"kind": "custom", "label": "Dismiss"}`. `custom` is an action the element adds, such as a `UIAccessibilityCustomAction`. `activate` is the element's own action, listed only when the platform gives it a label, which iOS doesn't. Other kinds may be added, so clients should skip kinds they don't know. [`perform_action`](#perform_action) runs one.
- **Contents:** the views and accessibility elements of the window, including elements that aren't views such as SwiftUI's, back to front.
- **Web pages:** a `WKWebView` keeps its node and lists its page's visible elements, with `w` refs, after its subviews. Their `type` is the HTML tag, or `text` for a run of text. When the page can't be read, such as when it doesn't answer within 5 seconds, the node has a `pageError` string instead of the page's elements. Web views are read at the same time.
- **Filtering:** elements that aren't visible are left out. Without `all`, so are elements with no identifier, label, value or traits. Either way, a node left out is replaced by its children, so the tree only keeps the nodes that matter.

### hierarchy

Returns the view tree of the key window or of one view, including hidden views.

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| target | | window | The view to start from. |
| `depth` | integer | all | Levels of subviews to include. `0` returns only the view. Negative fails with `invalid_arguments`. |

The output is one node:

```json
{
  "ref": "e1",
  "type": "UIWindow",
  "frame": {"x": 0, "y": 0, "width": 393, "height": 852},
  "children": [
    {"ref": "e2", "type": "UIView", "viewController": "SignInViewController", "frame": {"x": 0, "y": 0, "width": 393, "height": 852}},
    {"ref": "e7", "type": "UILabel", "identifier": "error", "frame": {"x": 16, "y": 80, "width": 343, "height": 20}, "hidden": true}
  ]
}
```

- **Fields:** `identifier` is left out when empty, `hidden` unless the view is hidden, `alpha` unless it is below 1, `viewController` unless the view is a view controller's root view, and `children` when there are none.
- **Order:** children are the view's subviews in order, back to front.

### inspect

Returns a view's properties and the constraints that lay it out.

| Parameter | Type | Meaning |
| --- | --- | --- |
| target | | The view, required. |

```json
{
  "ref": "e3",
  "type": "UILabel",
  "viewController": null,
  "frameInWindow": {"x": 16, "y": 80, "width": 343, "height": 20},
  "hasAmbiguousLayout": false,
  "properties": [
    {"name": "alpha", "type": "number", "value": 1, "settable": true, "summary": "The opacity, from 0 to 1"}
  ],
  "constraints": [
    {
      "ref": "c4",
      "description": "e3.leading == e2.leading + 16",
      "first": {"ref": "e3", "type": "UILabel"},
      "firstAttribute": "leading",
      "relation": "equal",
      "second": {"ref": "e2", "type": "UIView"},
      "secondAttribute": "leading",
      "multiplier": 1,
      "constant": 16,
      "priority": 1000,
      "active": true,
      "fromAutoresizingMask": false
    }
  ],
  "superview": {"ref": "e2", "type": "UIView"},
  "subviews": []
}
```

- **Properties:** the view's supported [properties](#properties), in a fixed order, with their current value encoded as their type.
- **Constraints:** every constraint affecting the view's horizontal and vertical layout, without duplicates. `first` and `second` are a view (`ref`, `type`) or a layout guide (`ref` of its owning view, `type`, `identifier`), and are left out when missing. `secondAttribute` is left out when there is no second item. `identifier` is the constraint's own, when it has one. `description` reads like code: `first.attribute relation second.attribute * multiplier + constant @priority`, leaving out a multiplier of 1, a constant of 0 and a priority of 1000.
- **Fields:** `viewController` and `superview` are `null` when missing.

### screenshot

Captures the screen, or the area of one view, as a PNG [image](http-api.md#post-commandsname).

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| target | | screen | The view to capture. |
| `scale` | number | `1` | Pixels per point, above 0 and up to 4. |

- **Contents:** every window of the foreground scene that isn't hidden, drawn in window level order, so alerts and keyboards show. A view's capture is the area of its frame inside the window, including whatever covers it.
- **Errors:** a scale out of range, or a view whose frame is empty or outside the window, fails with `invalid_arguments`.

## Gestures

Gestures act on a target, or on the center of the window without one. They fail with `not_found`, `ambiguous_target`, `not_visible` or `not_hittable` when the target can't be touched.

### tap

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| target | | center | What to tap. |
| `count` | integer | `1` | Number of taps, `2` for a double tap. Below 1 fails with `invalid_arguments`. |

- **A real touch:** on every platform and driver, `tap` touches a point through the platform's normal touch dispatch and hit testing, so it fails where a user's finger would. Don't change it to run an accessibility action instead (such as Android's `ACTION_CLICK`), or fall back to one: that calls the element's handler without hit testing, so a test passes for something a user can't do. Accessibility actions belong in explicit commands such as [`perform_action`](#perform_action).

### perform_action

Runs one of an element's `actions` from `describe`, the way a screen reader runs it, instead of touching the element.

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| target | | required | The element, by ref or query. A point or a web page's element fails with `invalid_arguments`. |
| `action` | string | required | The action's `label`. |
| `kind` | `activate`, `custom` | any | The action's `kind`, when two actions have the label. |

- **Like a tap:** it fails with `not_found`, `ambiguous_target`, `not_visible` or `not_hittable` when the element couldn't be tapped, so an element behind a dialog or a sheet can't run its actions either. It also fails with `failed` when the element has the `notEnabled` trait.
- **Lookup:** the action is read from the element when it runs, not from the last `describe`. No action with the label and kind fails with `invalid_arguments`, with the element's actions in the hint. Two fail with `ambiguous_target`.
- **Result:** fails with `failed` when the app's action reports it didn't run, such as a handler that returns false.
- **When:** `tap` tests what a touch does, so clients should prefer it and use this only for an action with no touch target, such as a card's button that only a screen reader reaches, or when a tap didn't do it.

### long_press

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| target | | center | What to press. |
| `duration` | number | `2` | Seconds to hold. |

### swipe

Moves a finger from the target in a direction.

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| target | | center | Where the swipe starts. |
| `direction` | `up`, `down`, `left`, `right` | required | The direction the finger moves. Swiping up scrolls content down. |
| `distance` | number | `200` | Points the finger moves. |
| `duration` | number | `0.2` | Seconds the swipe takes. |

### edge_swipe

Swipes from the edge opposite the direction, such as from the left edge for `right`. The touch is marked as an edge touch, so screen edge gesture recognizers handle it, like a navigation controller's swipe back.

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| `direction` | `up`, `down`, `left`, `right` | required | The direction the finger moves. |
| `distance` | number | `200` | Points the finger moves. |
| `duration` | number | `0.2` | Seconds the swipe takes. |

### drag

Touches the start, moves to the end and lifts.

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| target | | required | Where the drag starts. |
| `to_` target | | required | Where the drag ends. |
| `duration` | number | `0.5` | Seconds the drag takes. |

Missing either target fails with `invalid_arguments`.

### pinch

Touches two fingers side by side around the target, moves them apart or together and lifts them.

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| target | | center | The point between the fingers. |
| `scale` | number | required | The distance between the fingers at the end divided by the one at the start. Above 1 zooms in, below 1 zooms out. |
| `distance` | number | `200` | The distance between the fingers where they're farthest apart: at the end of a zoom in and the start of a zoom out. |
| `duration` | number | `0.5` | Seconds the pinch takes. |

- **Distances:** `PinchDistances` in `HammerAgentCore` sets them, so every agent pinches the same way. A scale of 4 moves the fingers from 50 to 200 apart, and 0.25 from 200 to 50.
- **Errors:** a scale that isn't above 0, or is 1, and a distance that isn't above 0 fail with `invalid_arguments`.
- **Measured scale:** gesture recognizers start once the fingers have moved a little, so they report a little less than the scale, such as 1.85 for 2.

## Accessibility

### accessibility_focus

Moves the screen reader's focus to an element without activating it, so the screen reader speaks it. Touches from Hammer skip VoiceOver and TalkBack, so `tap` activates the element instead. On iOS it posts `UIAccessibility.Notification.layoutChanged` with the element.

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| target | | required | The element to focus. |

- **Points:** a point focuses the smallest visible accessibility element whose frame contains it.
- **Output:** `ref`, `label` and `screen_reader_running`. Without a screen reader, focus does nothing and `screen_reader_running` is `false`.
- **Errors:** no target fails with `invalid_arguments`, and a point with no accessibility element with `not_found`.

## Keyboard

Keys are hardware keyboard events sent to the first responder.

### type_text

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| `text` | string | required | The text to type. |
| target | | none | A field to tap first, to focus it. |

Each character is mapped to its closest key, holding shift for uppercase letters and shifted symbols. A character with no key fails with `invalid_arguments`.

### press_key

| Parameter | Type | Meaning |
| --- | --- | --- |
| `key` | string, required | A key name, or a single character. |

Key names are the cases of [KeyboardKey](../../Sources/Hammer/EventGenerator/EventGenerator+Keyboard/KeyboardKey.swift), such as `returnOrEnter`, `escape`, `deleteOrBackspace`, `tab`, `spacebar` and `arrowUp`. A name is tried before a character, so `a` is the character but `tab` is the key. Anything else fails with `invalid_arguments` and suggests the closest name. Another platform would map these names to its own keys.

## Waiting

### wait_for

Waits until an element reaches a state, checking every frame.

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| query | | required | `identifier`, `label`, `value` and `traits`. Refs and points fail with `invalid_arguments`, since the element may not exist yet. |
| `condition` | `exists`, `visible`, `hittable`, `gone` | `hittable` | The state to wait for. `gone` means no element matches. |
| `timeout` | number | `10` | Seconds to wait. |

On timeout it fails with `timed_out`, and the message says whether the element exists at that moment.

### wait_for_idle

Waits until the key window has no running animations.

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| `timeout` | number | `10` | Seconds to wait. |

On timeout it fails with `timed_out`.

## Live editing

Changes are recorded so `revert` can undo them. Only the first change to each property of each object is recorded, so reverting restores the original value, not the one before the last change. After each change the window lays out again, so the next command sees its effect. The app keeps the changes until `revert` or a relaunch.

### set_property

| Parameter | Type | Meaning |
| --- | --- | --- |
| target | | The view, required. |
| `property` | string, required | A property name as `inspect` lists it. |
| `to` | json, required | The new value, encoded as the property's type. |

```json
{"property": "alpha", "value": 0.5, "previous": 1}
```

`value` is read back after the change, so it shows what the view actually took. A property the view doesn't have fails with `invalid_arguments` and suggests the closest name. So does a read only property, or a value that isn't of the property's type.

### set_constraint

| Parameter | Type | Meaning |
| --- | --- | --- |
| `constraint` | string, required | A constraint ref from `inspect`. |
| `constant` | number | The new constant. |
| `priority` | number | The new priority, from 1 to 1000. |
| `active` | boolean | If the constraint is active. |

Returns the constraint, in the same shape as in `inspect`.

- At least one of `constant`, `priority` and `active` is required.
- Activating a constraint whose views aren't in the same window fails with `invalid_arguments`, since UIKit would raise an exception.
- Changing the priority to or from 1000 deactivates the constraint around the change, since UIKit doesn't allow it while active.

### add_constraint

Adds and activates a constraint between a view and another view, or a constant.

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| target | | required | The first view. |
| `attribute` | layout attribute | required | The first view's attribute. |
| `relation` | `equal`, `lessThanOrEqual`, `greaterThanOrEqual` | `equal` | The relation. |
| `to_` target | | none | The second view, or none for a constant. |
| `to_attribute` | layout attribute | `attribute` | The second view's attribute. |
| `multiplier` | number | `1` | Multiplier of the second attribute. |
| `constant` | number | `0` | The constant. |
| `priority` | number | `1000` | From 1 to 1000. |

Layout attributes are `left`, `right`, `top`, `bottom`, `leading`, `trailing`, `width`, `height`, `centerX`, `centerY`, `lastBaseline`, `firstBaseline`, `leftMargin`, `rightMargin`, `topMargin`, `bottomMargin`, `leadingMargin`, `trailingMargin`, `centerXWithinMargins` and `centerYWithinMargins`.

Returns the new constraint, in the same shape as in `inspect`, with the identifier `hammer-agent`. The view's `translatesAutoresizingMaskIntoConstraints` is left as is. These fail with `invalid_arguments`, before UIKit can raise an exception:

- `to_attribute` or `multiplier` without a second view.
- A constant for a position. Only `width` and `height` can be set to a constant.
- Attributes that can't be related. Sizes relate to sizes. Vertical positions relate to vertical positions. `leading`, `trailing` and their margins relate to each other and to centers, as do `left`, `right` and their margins, but the two groups can't be mixed.
- A multiplier of 0 for a position.
- Views that aren't in the same window.

### revert

| Parameter | Type | Default | Meaning |
| --- | --- | --- | --- |
| target | | every change | The view whose changes to undo. |

```json
{"reverted": ["e3.alpha = 1", "c4 is e3.leading == e2.leading + 16 again", "c12 e3.height == 44 removed"]}
```

Undoes changes newest first and returns a summary of each. A constraint change belongs to the constraint's first view, so reverting a view undoes its property changes and the constraints changed or added for it. Changes to objects that were released are skipped.

## On Android

An Android agent runs the commands in `BuiltinCommands.all(for: .android)`: every command above except `hierarchy`, `inspect` and live editing, with the same arguments, output and errors. Its own rules, which every Android agent must follow so clients can rely on them:

- **Coordinates:** frames, points and distances are in screen dp, and `screenshot`'s `scale` is pixels per dp.
- **Elements:** `describe` lists the app's Views, and for Jetpack Compose the merged semantics tree, the tree accessibility services see.
  - A View's `identifier` is the entry name of its resource id, such as `submit` for `com.example:id/submit`. A Compose node's is its `testTag`.
  - `label` is the content description, else the text. `value` is a text field's text, or `1` or `0` for a checkable element such as a switch.
  - `traits` use Hammer's trait names, from the platform's accessibility roles: `toggleButton` for a switch or checkbox, `button` for a clickable element with no more specific role, `header` for a heading, `selected` when selected or checked, `notEnabled` when disabled.
  - `actions` are a View's or Compose node's accessibility actions with a label, which TalkBack offers by name, in the order of its accessibility node: a labelled click as `activate`, such as `Confirm` for a card whose button only accessibility services reach, and the actions the app adds as `custom`, such as `Dismiss`. Actions without a label, such as a plain click or scroll, and the platform's other actions aren't listed.
- **Accessibility actions:** `perform_action` reads the screen, checks the element and runs the action through the element's accessibility node in one pass on the main thread: `View.performAccessibilityAction`, or the Compose root's `AccessibilityNodeProvider`, the path accessibility services use.
- **Windows:** commands see every window of the app on screen, such as an activity and its dialogs, listed back to front. A finishing activity's windows are left out. While the app has no window on screen, commands fail with `not_ready`, and `wait_for` keeps waiting, counting every element as gone.
- **Keys:** `press_key` also takes `deviceBack`, which goes back in the frontmost window as the device's back button does, running the app's own back handling. At the app's root, that can leave the app. `home` is the keyboard's Home key, as on iOS, since the device's home button is outside the app.
- **Edge swipes:** `edge_swipe` only reaches the app's own views. The system's back and home gestures are outside the app.
- **wait_for_idle** waits until the app draws no frames, its main thread has nothing queued, Compose has no pending work and the Espresso idling resources the app registers are idle, watching windows that open during the wait too. Work that ends later, such as a network response, needs `wait_for`.
- **Screen readers:** `accessibility_focus` performs `ACTION_ACCESSIBILITY_FOCUS` on the element's View, or on its Compose node through the Compose view's accessibility node provider. It fails with `failed` when TalkBack is on and the element can't take the focus.
- **Typing:** `type_text` commits the text through the focused field's input connection, so it types any characters, and presses enter for each line break. It fails with `not_found` when no text field has focus.

## Properties

The properties `inspect` lists and `set_property` changes, from [ViewProperties.swift](../../Sources/HammerAgent/Editing/ViewProperties.swift). A view has the properties of every class it inherits from.

| Class | Properties |
| --- | --- |
| `UIView` | `isHidden`, `alpha`, `backgroundColor`, `tintColor`, `frame`, `bounds`, `clipsToBounds`, `isUserInteractionEnabled`, `contentMode`, `layoutMargins`, `translatesAutoresizingMaskIntoConstraints`, `intrinsicContentSize` (read only), `accessibilityIdentifier`, `cornerRadius`, `borderWidth`, `borderColor` |
| `UIControl` | `isEnabled`, `isSelected` |
| `UILabel` | `text`, `textColor`, `fontSize`, `numberOfLines`, `textAlignment`, `adjustsFontSizeToFitWidth` |
| `UIButton` | `title`, `titleColor` (both for the normal state) |
| `UITextField` | `text`, `placeholder`, `textColor` |
| `UIImageView` | `imageSize` (read only) |
| `UIStackView` | `axis`, `spacing`, `alignment`, `distribution`, `isLayoutMarginsRelativeArrangement` |
| `UIScrollView` | `contentOffset`, `contentSize`, `contentInset`, `isScrollEnabled` |
| `UISwitch` | `isOn`, `onTintColor` |

Values are encoded by type:

| Type | JSON |
| --- | --- |
| `number` | A number, rounded to a hundredth in outputs. |
| `integer` | A whole number. |
| `boolean` | `true` or `false`. |
| `string` | A string, or `null`. |
| `color` | Output as `"#RRGGBB"`, or `"#RRGGBBAA"` when not opaque, resolved for the view's traits, or `null`. Input also takes a name such as `"systemBlue"`, `"label"` or `"red"`, or `{"red": 0.2, "green": 0.4, "blue": 1, "alpha": 1}`. |
| `point` | `{"x": 0, "y": 0}` |
| `size` | `{"width": 0, "height": 0}`, or `null` for `imageSize` without an image. |
| `rect` | `{"x": 0, "y": 0, "width": 0, "height": 0}` |
| `insets` | `{"top": 0, "left": 0, "bottom": 0, "right": 0}` |
| `contentMode`, `textAlignment`, `axis`, `alignment`, `distribution` | The case name as a string, such as `"scaleAspectFit"`, `"center"` or `"vertical"`. |

Objects must have exactly the listed keys. Color names are in [ValueCodec.swift](../../Sources/HammerAgent/Editing/ValueCodec.swift).
