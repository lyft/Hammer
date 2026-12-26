# MCP server

`hammer mcp` runs an [MCP](https://modelcontextprotocol.io) server over standard input and output, giving an AI agent every command as a tool. Commands the app adds appear as tools too, once the app is running.

With Claude Code:

```bash
claude mcp add hammer -- ~/.local/bin/hammer mcp
```

Other clients take the same command, `hammer mcp`, in their MCP settings.

From a checkout, build `hammer` first so build output doesn't mix with the MCP messages:

```bash
swift build -c release --product hammer
claude mcp add hammer -- "$(swift build -c release --show-bin-path)/hammer" mcp
```

Set `HAMMER_AGENT_TOKEN` in the server's environment when the app uses one. The server finds the app's port at each call, so it keeps working when the app relaunches; set `HAMMER_SIMULATOR_UDID` when apps in several simulators run an agent, or `HAMMER_AGENT_PORT` to fix the port.

The `describe` and `tap` tools take a `system` argument to act on the simulator's whole screen, such as a permission alert. Set `HAMMER_SIMULATOR_UDID` when several simulators are booted. See [System UI](system-ui.md).

## Skills

To teach a coding agent the command line tool instead, copy [skills/hammer-cli](../../skills/hammer-cli/SKILL.md) into your project's skills, for example `.claude/skills/hammer-cli`. [skills/hammer-tests](../../skills/hammer-tests/SKILL.md) teaches it to write Hammer tests.
