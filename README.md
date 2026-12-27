# see-screen

Menu bar app that grabs a piece of the screen, lets you mark it up in a second or two, and hands it to Claude Code.

```mermaid
flowchart LR
    hotkey[Hotkey / menu] --> app[SeeScreen.app]
    cli[see-screen shot] --> app
    serial[Serial button, later] -.-> app
    app --> pick[Select region or window] --> mark[Arrows + text]
    mark --> clip[Clipboard]
    mark --> file[~/.see-screen/shot-*.png]
```

## Requirements

- macOS 14 or later
- Swift 6 or later: Xcode 16+, or its command line tools (`xcode-select --install`). Running the tests needs Xcode.
- Optional: an Apple Development certificate, which Xcode creates when you sign in with an Apple ID. `make` finds it by itself. Without one the app is signed ad hoc, and macOS asks for the Screen Recording permission again after every build.

`~/.local/bin` must be on your `PATH` for the `see-screen` command.

## Install

    make install

Puts the app in `~/Applications`, the `see-screen` command in `~/.local/bin` and a `see-screen` skill in `~/.claude/skills`.
On the first capture, allow SeeScreen under Screen Recording, then quit and reopen it.

## Use

1. Press **⌃⌥S**. Drag a region, or press space to pick a window.
2. **Drag** for an arrow, **click** for text. ⌘Z undoes, Return finishes, Esc cancels.
3. In Claude Code press **Ctrl+V** to attach the image, or Cmd+V to paste its path. Or just say "look at my screenshot".

Claude can also ask for a capture itself with `see-screen shot`. `see-screen annotate <image>` marks up an existing file.

### Let agents wait for captures

![Four steps: an agent waits, you capture part of the screen, you annotate it with an arrow and a label, and it becomes a PNG file](docs/how-it-works.png)

After installing, paste this setup prompt into Claude Code:

```text
Wait for my screenshots. Use an appropriate name
```

The agent picks a short name for what it is working on, and you see that name under **Send to**. To choose the name yourself, or to use a subagent:

```text
Wait for my screenshots with a background subagent. Use the name "css fix".
```

For other agents, choose **Copy Agent Prompt** in the menu and paste it. It is the same sentence, plus a pointer to `see-screen prompt`, which prints the full instructions.

| | The agent waits itself | A subagent waits |
|---|---|---|
| Who sees the image | The agent | The subagent, which describes it to the agent |
| Best for | Fine visual details | Keeping images out of the agent's context, or agents that cannot run background commands |

Either way `see-screen watch --name "css fix"` does the waiting. It exits when you send a capture, which wakes the agent, and the agent then starts it again.

Several agents can wait at once. Pick one under **Send to** when you annotate (⌘1–9, ⌘0 for the clipboard), or start from its name in the menu.
The last agent you used is preselected. One that is busy with a capture gets the next when it waits again.

The newest 20 captures are kept.

Change the hotkey (letters and digits, with ctrl/opt/shift/cmd), then restart the app:

    defaults write com.memention.see-screen hotkey "cmd+shift+7"

## Adding a serial trigger

Every trigger goes through `AppDelegate.trigger(file:destination:completion:)`. A serial listener only needs to call `captureFromUser()` on the main thread.

## Develop

`make test`, `make run`. `make app IDENTITY=-` signs ad hoc, but macOS then asks for permission again after each build.

## License

MIT, see [LICENSE](LICENSE).
