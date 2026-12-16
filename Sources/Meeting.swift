import Foundation

/// The state behind the panel: one running meeting and its transcript.
@MainActor
final class Meeting: ObservableObject {
    struct Line: Identifiable {
        let id = UUID()
        let time = Date()
        let who: String
        let text: String
    }

    @Published var lines: [Line] = []
    @Published var live = ["Them": "", "Me": ""] // words still being worked out
    @Published var started: Date?
    @Published var busy = false
    @Published var status = ""
    // Kept here because SwiftUI's @State needs full Xcode to compile.
    @Published var languages: [String] = []
    @Published var askConsent = false

    private var recorder: Recorder?
    private var file: FileHandle?
    private var folder = Store.folder // the current meeting's own folder

    func toggle() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        if started == nil { await start() } else { await stop() }
    }

    func stop() async {
        await recorder?.stop()
        recorder = nil
        // Let the last finished lines land before closing the file.
        await Task.yield()
        try? file?.close()
        file = nil
        Store.end()
        started = nil
        live = ["Them": "", "Me": ""]
        if status.isEmpty { status = "Saved in \(folder.path(percentEncoded: false))" }
    }

    private func start() async {
        lines = []
        status = "Getting ready…"
        do {
            let locale = Locale(identifier: UserDefaults.standard.string(forKey: "language") ?? Locale.current.identifier(.bcp47))
            let them = try await Transcriber(locale: locale) { text, final in
                DispatchQueue.main.async { self.heard("Them", text, final) }
            }
            let me = try await Transcriber(locale: locale) { text, final in
                DispatchQueue.main.async { self.heard("Me", text, final) }
            }
            let recorder = Recorder(them: them, me: me) { error in
                Task { @MainActor in
                    guard self.started != nil else { return }
                    self.status = "Recording stopped: \(error.localizedDescription)"
                    await self.stop()
                }
            }
            try await recorder.start()
            self.recorder = recorder
            (folder, file) = try Store.begin()
            started = .now
            status = ""
        } catch {
            await recorder?.stop()
            recorder = nil
            status = "Couldn't start: \(error.localizedDescription) Check Screen & System Audio Recording and Microphone in System Settings → Privacy & Security."
        }
    }

    private func heard(_ who: String, _ text: String, _ final: Bool) {
        guard started != nil else { return }
        live[who] = final ? "" : text
        guard final, !(who == "Me" && isEcho(text)) else { return }
        add(who, text)
    }

    /// Written right away, so a crash can't lose the meeting.
    private func add(_ who: String, _ text: String) {
        let line = Line(who: who, text: text)
        lines.append(line)
        try? file?.write(contentsOf: Data("[\(Store.stamp(line.time, "HH:mm:ss"))] \(who): \(text)\n".utf8))
    }

    /// Saves the screen next to the transcript and notes it at that moment in the meeting.
    func screenshot() async {
        guard started != nil else { status = "Press Start first."; return }
        do {
            let file = folder.appending(path: "\(Store.stamp(.now, "yyyy-MM-dd HH.mm.ss")).jpg")
            try await Screenshot.take().write(to: file)
            add("Screenshot", file.path(percentEncoded: false))
            status = ""
        } catch { status = "Screenshot failed: \(error.localizedDescription)" }
    }

    /// Without headphones the mic also hears the speakers. Drop "Me" lines that repeat "Them".
    private func isEcho(_ text: String) -> Bool {
        func words(_ s: String) -> [String] {
            s.lowercased().components(separatedBy: CharacterSet.alphanumerics.union(.nonBaseCharacters).inverted).filter { !$0.isEmpty }
        }
        let mine = words(text)
        let recent = lines.filter { $0.who == "Them" && $0.time.timeIntervalSinceNow > -20 }.map(\.text)
        let theirs = Set(words((recent + [live["Them"] ?? ""]).joined(separator: " ")))
        return mine.count >= 3 && Double(mine.filter(theirs.contains).count) >= 0.75 * Double(mine.count)
    }
}
