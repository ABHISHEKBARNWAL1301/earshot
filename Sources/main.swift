import AppKit
import AVFoundation

// Earshot            opens the app
// Earshot mcp        runs the MCP server on stdin/stdout
// Earshot transcribe <audio file> [locale]
let args = CommandLine.arguments
switch args.dropFirst().first {
case "mcp":
    MCP.run()
case "transcribe" where args.count > 2:
    // Not top-level await: that would stop the app's own main-actor tasks from running.
    Task {
        do {
            let file = try AVAudioFile(forReading: URL(fileURLWithPath: args[2]))
            let t = try await Transcriber(locale: Locale(identifier: args.count > 3 ? args[3] : "en-US")) { text, final in
                if final { print(text) }
            }
            while file.framePosition < file.length,
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096) {
                try file.read(into: buffer)
                t.feed(buffer)
            }
            await t.finish()
            exit(0)
        } catch {
            FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
    dispatchMain()
default:
    MainActor.assumeIsolated {
        let delegate = AppDelegate()
        NSApplication.shared.delegate = delegate
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApplication.shared.run()
    }
}
