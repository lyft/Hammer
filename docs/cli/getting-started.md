# The hammer command line tool

`hammer` drives an app that runs the [Hammer agent](../agent/getting-started.md), from a Mac, or from Linux for Android apps. In the simulator it [loads the agent](#apps-without-the-agent) into apps that don't have it. It sends real touches and key presses from inside the app, so it works for scripts, quick checks and AI agents alike.

## Install

Each release has a prebuilt `hammer` for macOS:

```bash
mkdir -p ~/.local/bin
curl -fsSL https://github.com/lyft/Hammer/releases/latest/download/hammer-macos.zip -o /tmp/hammer-macos.zip
unzip -o /tmp/hammer-macos.zip -d ~/.local/bin
```

On Linux, which drives Android only, take the build for your CPU, `x86_64` or `aarch64`:

```bash
mkdir -p ~/.local/bin
curl -fsSL https://github.com/lyft/Hammer/releases/latest/download/hammer-linux-x86_64.tar.gz | tar -xz -C ~/.local/bin
```

From a checkout of this repo you can use `swift run hammer` instead.

## First steps

With the app running in the simulator, see what is on screen:

```bash
hammer describe
```

It prints the elements on screen as JSON, each with a `ref` such as `e12`, its identifier, label, value, traits, frame and whether touches reach it (`hittable`). Then act on an element and check the result:

```bash
hammer tap --identifier sign_in
hammer type-text --identifier email --text "me@example.com"
hammer wait-for --identifier home_title --condition visible
hammer screenshot --output screen.png
```

## Apps without the agent

In the simulator, the app doesn't have to link `HammerAgent`. When no agent listens on the port, `hammer` loads one into the app at the front of the simulator and runs the command there, saying so on standard error:

```bash
hammer describe
# note: No agent was listening on port 9876, so hammer loaded one into MyApp
```

The app keeps running with its state, and the agent stays until the app quits, so only the first command after each launch takes the few seconds the load does. An app that starts its own agent is driven through that one, and nothing is loaded.

- **Which app:** the one at the front of the only booted simulator. When several are booted, pass `--udid <udid>` or set `HAMMER_SIMULATOR_UDID`.
- **How:** `hammer` attaches Xcode's debugger to the app for a moment, so it can't load the agent into Apple's own apps, such as Settings, or into an app that Xcode is debugging. Stop the debugger in Xcode, or add `HammerAgent` to the app.
- **What it needs:** Xcode, Simulator.app or Device Hub running, and a simulator with iOS 17 or later.
- **Commands:** the built-in ones. [Custom commands](../agent/custom-commands.md) need the agent in the app.
- **Port and token:** the loaded agent listens on `--port` or `HAMMER_AGENT_PORT`, and takes `HAMMER_AGENT_TOKEN` when it is set.

A `hammer` built from a checkout has no agent to load. Build one with `scripts/build-agent-library.sh <output.dylib>` and set `HAMMER_AGENT_LIBRARY` to it.

## Getting help

- `hammer commands` lists every command the app runs, including the ones it adds.
- `hammer help <command>` shows a command's arguments and examples.
- `hammer guide` prints a markdown guide for AI agents, with the workflow and every command.

These work without the app running, showing only the built-in commands.

## Next steps

- [Targeting elements](targeting.md): refs, identifiers, labels and points.
- [Live editing](live-editing.md): try view changes in the running app.
- [MCP server](mcp.md): give an AI agent the commands as tools.
- [Errors](errors.md): what failures look like and how to handle them.
- [Commands](commands.md): every built-in command.
