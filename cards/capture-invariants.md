# capture-invariants

Rules for capturing, delivering and installing that the code does not make obvious, and what breaks without them.

## Every capture needs the user

Any local process can send a request over distributed notifications, and the app holds the Screen Recording permission. So each capture goes through the system picker and the annotate window, where the user confirms. Never add a silent or full-screen capture that a message can start: it would let any process borrow the permission. This also holds for new triggers, such as a serial button.

All triggers go through `AppDelegate.trigger(file:destination:completion:)`.

## Permission and signing

- Screen Recording permission is tied to the bundle id and the signing identity. Changing either makes macOS ask again. Ad hoc signing (`IDENTITY=-`) asks after every build.
- The CLI must not capture by itself: macOS would then ask for permission for the terminal. It asks the app instead.
- After the permission is granted, the app must be restarted.

## Images

- ImageIO decodes lazily. `Shot(url:)` reads all bytes first, because the temporary capture is deleted right after loading. With `CGImageSourceCreateWithURL` the arrows were drawn on a fully transparent image.
- A transparent image looks white in most viewers. Check the alpha of a pixel before you conclude that something is white.
- Annotation coordinates are image pixels with the origin at the top left. View points are converted in `CanvasView`.

## Delivery to waiting agents

- `see-screen watch` sends a heartbeat every 3 s. The app drops a watcher after 10 s of silence.
- A capture stays queued until the watcher confirms it, and the watcher confirms only after printing. It can arrive twice, but is not lost while the app runs. The queue is in memory only.
- After it confirms, an agent stays listed as busy for up to 30 minutes, so that new captures queue for it.
- If the chosen agent leaves while the user annotates, the choice falls back to the clipboard, never to another agent.
- A newer watch with the same name and folder replaces the older one.

## Testing next to the installed app

The installed app and a test build listen to the same notifications. Set `SEE_SCREEN_CHANNEL` to a unique value for any test that sends messages, as `Tests/watch-e2e.sh` does.

`make install` restarts the app but must leave `see-screen watch` processes alone: they are waiting agents.
