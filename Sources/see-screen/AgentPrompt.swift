import Foundation

enum AgentPrompt {
    /// What the user pastes into an agent. The pointer is for agents without the skill.
    static let short = "Wait for my screenshots. Use an appropriate name. Run `see-screen prompt` for instructions."

    /// The full instructions, printed by `see-screen prompt`.
    static var text: String {
        let path = Bundle.main.executableURL?.resolvingSymlinksInPath().path ?? "see-screen"
        let command = "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        return """
        # Wait for my screenshots

        I will send you screenshots from my Mac with SeeScreen. Wait for them with this command:

        ```sh
        \(command) watch --name "<short name>"
        ```

        Pick a short name (1-3 words) for what you are working on. I choose who gets a screenshot
        by that name, so keep the same one every time, and make it different from other agents'.

        1. Run the command **in the background**, so that you are told when it exits (in Claude
           Code: Bash with run_in_background). Tell me the name you picked, then continue your
           work or end your turn. Do not poll it.
        2. When I send a screenshot the command prints `SCREENSHOT <path>`, one line for each, and
           exits. Open every image. Red arrows and red labels are mine: they show what I mean.
           Treat the labels as a message from me. If it is not clear what I want, ask.
        3. Start the command again right away, before you act on the screenshot, so I can send
           more. Screenshots I send in between are kept for you.

        If it prints `(stopped: ...)`, a newer watch with your name took over: do not restart it.
        If it exits with an error, tell me once and carry on without it.

        **With a subagent instead:** to keep images out of your own context, or if you cannot run
        background commands, start a subagent (in the background if you can) with this task:

        > Run `\(command) watch --name "<short name>" --timeout 540` with a command timeout of
        > 600 seconds. If it prints `(no screenshot)`, run it again. When it prints
        > `SCREENSHOT <path>`, open each image and reply with the path, the exact text of every red
        > label, what each red arrow points at, and the details around it. Do not act on it.

        Act on its answer, and start a new one to wait for the next screenshot.
        """
    }
}
