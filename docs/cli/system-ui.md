# System UI

The agent runs inside the app, so it can't see or touch system UI such as permission alerts, the home screen or other apps. `--system` runs a command on the whole screen from the Mac instead: in the simulator the way you would click in Simulator.app, and on Android through adb, the way a person holding the device would. The app doesn't need to change, and it doesn't need to be running.

While a system alert is over the app, the agent's own commands fail with `not_ready`, so a client knows to switch to `--system`.

```bash
hammer describe --system
hammer tap --system --label Allow --traits button
```

`describe --system` lists the accessibility elements on screen. In the simulator, they are grouped by application, then by window, so the keyboard is a window of its own. A view service drawn over the app, such as the Save Password sheet, a share sheet or the photo picker, is listed as a separate application after the frontmost one. Each application has its `pid`. An element with custom accessibility actions, such as a row's `Edit work shortcut`, lists them as `actions` with `"kind": "custom"`, the same as the app's agent. When the frontmost app shows no elements, the status bar can be listed too:

```json
[
  {"frame": {"x": 57, "y": 494, "width": 140, "height": 48}, "label": "Don’t Allow", "traits": ["button"], "type": "Button"},
  {"frame": {"x": 205, "y": 494, "width": 140, "height": 48}, "label": "Allow", "traits": ["button"], "type": "Button"}
]
```

## What it supports

- **Commands:** `describe` and `tap`. Run other commands without `--system`, in the app.
- **Targets:** `--identifier`, `--label`, `--value` and `--traits` (`button`, `link`, `header`, `image`, `staticText`, `searchField`), or `--x` and `--y`. Elements have no refs.
- **Coordinates:** screen points, the same as the frames from `describe --system`.

When no element matches, the `not_found` error lists the buttons on screen.

## Picking the simulator

`--system` drives the only booted simulator. When several are booted, pass `--udid <udid>` or set `HAMMER_SIMULATOR_UDID`. A `no_simulator` error lists the booted ones.

`hammer` uses the frameworks of the selected Xcode, from `DEVELOPER_DIR` or `xcode-select`, so it only works in the simulator. Reading the screen also needs Simulator.app or, from Xcode 27, Device Hub running; `open -a Simulator` or `open -b com.apple.dt.Devices` starts it.

## Android

With `--android`, `--system` runs through the system helper, an instrumentation app built into `hammer` that holds Android's UiAutomation, the way UI tests read and touch every window:

```bash
hammer describe --android --system
hammer tap --android --system --identifier permission_allow_foreground_only_button
hammer click --android --system --identifier bff_terms_checkbox_0
hammer edge-swipe --android --system --direction down --distance 400
hammer press-key --android --system --key deviceHome
```

- **Commands:** `describe`, `tap`, `click`, `swipe`, `edge_swipe`, `accessibility_focus`, `type_text`, `press_key` and `screenshot`.
- **The helper:** the first `--system` command installs it, as `com.lyft.hammer.system`, and starts it, in about a second. It is replaced when it differs from the one in `hammer`, and stops after ten idle minutes. While it runs, uiautomator and UI tests can't start, since Android lets one tool at a time hold UiAutomation: run `hammer system stop --android` before them. App commands only use a helper that runs, unless `HAMMER_SYSTEM_HELPER=auto` lets them start it too. `hammer system start`, `status` and `uninstall` do the rest. When the helper can't run, such as while a UI test holds UiAutomation, `--system` says why on standard error and runs through adb's `uiautomator` and `input` instead, which is slower; for 30 seconds after a failed start, commands don't try again, and `hammer system start --android` does. `HAMMER_SYSTEM_HELPER=0` always runs through adb, and `HAMMER_SYSTEM_HELPER_APK` points at another build of the helper.
- **Trust:** any app can listen on the helper's socket name first, so each start gives the helper a new secret, and `hammer` sends a command only to a helper that proves it holds it. When something else holds the socket, `hammer` says so and sends it nothing.
- **Interruptions:** when the helper stops answering during `describe` or `screenshot`, the command runs again through adb. Other commands fail with the error's code and say they may have run, since a tap or typed text could have reached the screen: check with `describe` before retrying.
- **Elements:** `describe` reads the accessibility nodes of every window on screen, back to front, such as the app, the status bar, the navigation bar and a permission dialog. Android 9 and earlier only list the active window. Each window is listed with its title or the package that owns it, such as `com.android.systemui`. A node's identifier is its resource id name and its label its content description or text, as in the app's agent. A text field's value is its text, and a switch's or checkbox's is `1` or `0`. A password field has `"secure": true`, and a node that scrolls lists the ways it can in `scroll`, `forward` and `backward`.
- **Targets:** `--identifier`, `--label`, `--value` and `--traits`, or `--x` and `--y`. Elements have no refs. The traits match the app's agent: `toggleButton` for a switch or checkbox, else `button` for a clickable node, `image` for an image with a content description and `staticText` for text, plus `selected` when it is selected or checked and `notEnabled`.
- **Coordinates:** screen dp, the same as the app's agent, in the screen's current rotation.
- **Clicking:** `click` performs the accessibility click action (`ACTION_CLICK`) instead of touching a point, so it toggles a checkbox, switch or radio row whose label holds a link without opening the link, and a stale or shifted read can't send it astray, as it might a `tap` at a point from `describe`: the helper looks for the element in the screen as it is when the command arrives. It takes `--identifier` and/or `--label` (the resource id name, and the content description or text; both exact), and has no coordinates. It needs the helper, and fails without it. It fails with `not_found` when none is visible, `ambiguous_target` when several match, and `invalid_arguments` when the element itself isn't clickable, or is disabled; it never clicks an element's parent instead. Check the result with `describe`: a switch's value is `1` or `0`. `tap` is unchanged.
- **Gestures:** `edge_swipe` reaches the system's gestures, such as down from the top for the notification shade. Going home or back by swiping only works with gesture navigation; `press_key` with `deviceHome`, `deviceBack` or `appSwitch` presses the device's buttons with any navigation. Its other keys are the keyboard's, so `home` is the keyboard's Home key, as in the app's agent. `tap` has no `count`, since adb can't tap twice quickly enough for a double tap.
- **Screen readers:** `accessibility_focus` performs `ACTION_ACCESSIBILITY_FOCUS` on a node in the frontmost window that contains the point, preferring one whose label matches `--label`, else the smallest, for screens without an app agent such as a permission prompt. It returns `label` and `screen_reader_running`, fails with `failed` when TalkBack is on and the node can't take the focus, and needs the helper, since adb can't focus a node.
- **Typing:** `type_text` puts the text into the focused field's text at its cursor, replacing a selection, through accessibility, so it types any text, and falls back to key presses for a field that doesn't take that. A password field that already has text reports it masked, so it gets key presses, which type what the keyboard can; other text fails with `invalid_arguments`. Without the helper it types printable ASCII only, since it uses `input text`. With a target, it taps it and waits up to 3 seconds for the text field there to take focus, and fails with `timed_out` otherwise, so it never types into another field that already had focus.
- **Screenshots:** the whole screen, including the surfaces of maps and videos that the app's agent shows as blank. The helper scales it on the device, so only the PNG `hammer` asks for crosses adb.
- **Speed:** with the helper, `describe` takes about 0.1 seconds, `tap` 0.15 and `screenshot` 0.1. Without it, `describe` takes 2 to 3 seconds, and a command that finds an element as long, since it reads the screen first; uiautomator waits for accessibility events to stop first, so on a screen that keeps changing it can fail with `timed_out` after about 30 seconds.

`--serial` picks the device, as for the app's commands.

## MCP

The tools the system driver runs take a `system` argument that does the same, such as `{"system": true, "label": "Allow"}`. Set `HAMMER_SIMULATOR_UDID` in the server's environment to pick the simulator, or `ANDROID_SERIAL` for an Android device.
