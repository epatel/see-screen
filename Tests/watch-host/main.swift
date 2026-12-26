import Foundation

// Sends one capture to "two" once both are waiting, and exits when it is confirmed.
let receivers = Receivers { Remote.post(Remote.replyName, $0) }
Remote.observe(Remote.watchName) { receivers.handle($0) }
print("ready")
fflush(stdout)
let deadline = Date().addingTimeInterval(15)
var sent = false
while Date() < deadline {
    RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    if !sent, receivers.list.count == 2, let two = receivers.list.first(where: { $0.key.name == "two" }) {
        sent = receivers.deliver("/tmp/a b.png", to: two.key)
    }
    if sent, receivers.list.contains(where: { $0.key.name == "two" && $0.isBusy && $0.queue.isEmpty }) { exit(0) }
}
exit(1)
