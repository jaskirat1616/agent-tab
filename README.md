<p align="center"><img src="Assets/AppIcon.png" alt="Agent Tab logo" width="104"></p>

<h1 align="center">Agent Tab</h1>

<p align="center">Live agent activity at the top of your Mac.</p>

<p align="center">
  <a href="https://github.com/jaskirat1616/agent-tab/releases/download/v0.2.1/agent-tab-screen-recording.mp4">
    <img src="Assets/Demo/screen-recording.jpg" width="880" alt="Watch a macOS screen recording of Agent Tab following Codex, Claude, and Devin">
  </a>
</p>

Agent Tab sits at the MacBook notch and at the top center of other displays. It follows you across Spaces. With **Auto-hide** on, small signals sit on either side of the camera. The same surface expands from the screen edge for an activity preview or on hover. Hover to see the current activity, its detail, and the source when available. Turn off **Auto-hide** in the menu bar to keep the expanded status visible.

Run several agents at once, even multiple sessions of the same CLI. The compact notch shows the active count and the hover view shows each agent’s current activity. Approval requests take priority automatically. Open **Sessions** in the menu bar to pin a specific terminal session or return to **Follow activity**.

## Preview

| Compact | Live activity | On hover |
| --- | --- | --- |
| <img src="Assets/Demo/compact.png" width="270" alt="Compact Agent Tab indicators beside the MacBook camera"> | <img src="Assets/Demo/activity.png" width="270" alt="Agent Tab showing Codex reading src/session.ts"> | <img src="Assets/Demo/hover.png" width="270" alt="Hover view showing a Codex approval request to run npm test"> |

| Concurrent sessions | Idle butterfly |
| --- | --- |
| <img src="Assets/Demo/sessions.png" width="400" alt="Two Claude sessions, Gemini, and Devin sharing the notch, with an approval request in focus"> | <img src="Assets/Demo/butterfly.gif" width="400" alt="Color and ASCII characters shift across the idle butterfly's wings"> |

## Install

Requires macOS 14 or later and the Xcode 16 or later command-line tools.

```sh
git clone https://github.com/jaskirat1616/agent-tab.git
cd agent-tab
./Scripts/install-macos.sh
```

The installer builds and signs the app locally, installs it in `~/Applications`, and adds `agent-tab` to `~/.local/bin`. Open **Agent Tab** from Applications. Use a new zsh terminal to load automatic tracking or run `source ~/.local/share/agent-tab/codex.zsh` in an existing one. If your shell needs the CLI on its search path, add `$HOME/.local/bin` to `PATH`.

## Agent integrations

| Agent | Activity |
| --- | --- |
| Codex | Live planning, tools, commands, edits, tests, approvals, and completion from the local Codex App Server |
| Claude Code, Devin, Gemini CLI | Live prompts, tools, approval requests when reported, and idle through optional lifecycle hooks |
| OpenCode, Cursor, Qwen, Copilot, and other CLIs | Start, exit, and failure through the terminal wrapper |

Run `codex` from interactive zsh for automatic launch. Use `AGENT_TAB_CODEX=0 codex` to skip launch for a single invocation. The launcher calls the stock Codex executable.

Enable richer tracking under **Settings → Agents**, or run the commands below and restart the affected CLI sessions. Agent Tab adds its own hooks to each CLI configuration. The first change creates a backup beside the original file.

```sh
agent-tab integration enable claude
agent-tab integration enable devin
agent-tab integration enable gemini
```

Use `integration status` or `integration disable` with the same agent name to check or remove the managed hooks.

### Any terminal command

The interactive zsh integration wraps common agent commands including `claude`, `devin`, `gemini`, `opencode`, `cursor-agent`, and `qwen`. Existing aliases and functions take precedence. Wrap any other local command explicitly to track its lifetime while preserving terminal input, output, and exit status.

```sh
agent-tab run -- opencode
agent-tab run -- npm test
```

For richer status, an agent, hook, or script can report its own activity. Commands launched through `agent-tab run` inherit a session ID. For standalone updates, use the same `AGENT_TAB_SESSION` value across processes.

```sh
export AGENT_TAB_SESSION=my-agent
export AGENT_TAB_AGENT=my-cli
agent-tab status planning "Planning" "Preparing a fix"
agent-tab status testing "Running tests" "Swift package"
agent-tab status complete "Done" "Tests passed"
agent-tab idle
agent-tab clear
```

Supported phases are `thinking`, `planning`, `reading`, `writing`, `running`, `testing`, `networking`, `agents`, `responding`, `waiting`, `complete`, and `failed`. Standalone updates expire after 15 minutes and completion states expire after a few seconds. Use `AGENT_TAB_TRACKING=0` to suppress shell tracking and managed hook reporting for one invocation.

## Settings

- **Display** controls auto-hide, display coverage, hover delay, activity previews, and launch at login.
- **Agents** manages optional live integrations.
- **Idle** lets you pick Butterfly, ASCII Field, Starfield, Rain, Rotate all, or Off. When active sessions go idle, the notch shows the selected animation. Butterfly and ASCII Field use a color-shifting character grid inspired by [General Intuition](https://www.generalintuition.com/). With Reduce Motion enabled, the notch shows a still frame.

## Development

The app is native SwiftUI and AppKit with no external package dependencies. Codex activity is read over its local daemon socket. The CLI bridge stores status metadata locally under `~/Library/Application Support/Agent Tab/Events`. The lifecycle integrations record the session state, provider, and project folder name while leaving prompt and tool payloads out of the status files. The app keeps these statuses on the Mac.

Use **Open Demo** from the menu bar to replay the reference animation. The shared SwiftUI component also builds for iOS 17 or later via `./Scripts/build-ios-demo.sh`.

Licensed under [MIT](LICENSE). Animation inspired by [Kevin Grajeda’s reference clip](https://kitesmotion.com/a/agent-status-island-with-pixel-icons-382541).
