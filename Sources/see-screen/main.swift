import AppKit

let usage = """
usage: see-screen shot                 select a region/window, annotate, print the PNG path
       see-screen annotate <image>     annotate an existing image, print the PNG path
       see-screen watch --name <name> [--timeout <seconds>]
                                       wait until the user sends you a capture, print its path
       see-screen prompt               print instructions that make an agent wait for captures
       see-screen last                 print the path of the newest capture

Run without arguments (or open SeeScreen.app) to start the menu bar app.
"""

let args = Array(CommandLine.arguments.dropFirst())

switch args.first {
case "shot" where args.count == 1:
    exit(Remote.request(file: nil))
case "annotate" where args.count == 2:
    exit(Remote.request(file: URL(fileURLWithPath: args[1]).standardizedFileURL.path))
case "watch":
    guard let options = WatchOptions(Array(args.dropFirst())) else {
        FileHandle.standardError.write(Data((usage + "\n").utf8))
        exit(2)
    }
    exit(Remote.watch(name: options.name, folder: FileManager.default.currentDirectoryPath, timeout: options.timeout))
case "prompt" where args.count == 1:
    print(AgentPrompt.text)
case "last" where args.count == 1:
    guard let url = Store.all().last else {
        FileHandle.standardError.write(Data("no captures yet\n".utf8))
        exit(1)
    }
    print(url.path)
case nil:
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
case "-h", "--help":
    print(usage)
default:
    FileHandle.standardError.write(Data((usage + "\n").utf8))
    exit(2)
}
