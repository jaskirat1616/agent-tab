<p align="center"><img src="Assets/AppIcon.png" alt="Agent Tab logo" width="104"></p>

<h1 align="center">Agent Tab</h1>

<p align="center">Live agent activity at the top of your Mac.</p>

<p align="center">
  <img src="Assets/Demo/demo.gif" width="768" alt="A sample Codex run in Agent Tab, from compact to file reading, tests, an approval prompt, and completion">
</p>

Agent Tab sits at the MacBook notch and at the top center of other displays. It follows you across Spaces. With **Auto-hide** on, small signals sit on either side of the camera. The same surface expands from the screen edge for an activity preview or on hover. Hover to see the current activity, its detail, and the source when available. Turn off **Auto-hide** in the menu bar to keep the expanded status visible.

## Preview

| Compact | Live activity | On hover |
| --- | --- | --- |
| <img src="Assets/Demo/compact.png" width="270" alt="Compact Agent Tab indicators beside the MacBook camera"> | <img src="Assets/Demo/activity.png" width="270" alt="Agent Tab showing Codex reading src/session.ts"> | <img src="Assets/Demo/hover.png" width="270" alt="Hover view showing a Codex approval request to run npm test"> |

## Install

Requires macOS 14 or later and the Xcode 16 or later command-line tools.

```sh
git clone https://github.com/jaskirat1616/agent-tab.git
cd agent-tab
./Scripts/install-macos.sh
```

The installer builds and signs the app locally, installs it in `~/Applications`, and adds `agent-tab` to `~/.local/bin`. Use a new zsh terminal for automatic Codex launch. If your shell needs the CLI on its search path, add `$HOME/.local/bin` to `PATH`.

## Use it with Codex

Run `codex` from interactive zsh. Agent Tab follows the local Codex App Server, including planning, reading and searching files, editing, builds, tests, commands, Git, web search, tools, subagents, approvals, and completion. Status depends on which events the local daemon reports. Codex connections to another server are outside the native feed.

Use `AGENT_TAB_CODEX=0 codex` to skip automatic launch for a single invocation. The launcher calls the stock Codex executable.

## Use it with any CLI

Wrap a local command to show when it starts, finishes, or fails. It retains the original terminal and exit status.

```sh
agent-tab run -- claude
agent-tab run -- gemini
agent-tab run -- opencode
agent-tab run -- npm test
```

For richer status, an agent, hook, or script can report its own activity. Use the same `AGENT_TAB_SESSION` value for updates from separate processes. Commands launched through `agent-tab run` inherit their own session ID.

```sh
export AGENT_TAB_SESSION=my-agent
agent-tab status planning "Planning" "Preparing a fix"
agent-tab status testing "Running tests" "Swift package"
agent-tab status complete "Done" "Tests passed"
agent-tab clear
```

Supported phases are `thinking`, `planning`, `reading`, `writing`, `running`, `testing`, `networking`, `agents`, `responding`, `waiting`, `complete`, and `failed`. The latest reported CLI activity appears while its process is live. Standalone updates expire after 15 minutes and completion states expire after a few seconds.

## Development

The app is native SwiftUI and AppKit with no external package dependencies. The CLI bridge uses local status files under `~/Library/Application Support/Agent Tab/Events`. Codex activity is read over its local daemon socket. The app does not upload these statuses.

Use **Open Demo** from the menu bar to replay the reference animation. The shared SwiftUI component also builds for iOS 17 or later via `./Scripts/build-ios-demo.sh`.

Licensed under [MIT](LICENSE). Animation inspired by [Kevin Grajeda’s reference clip](https://kitesmotion.com/a/agent-status-island-with-pixel-icons-382541).
