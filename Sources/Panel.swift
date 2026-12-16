import Speech
import SwiftUI

struct PanelView: View {
    @ObservedObject var meeting: Meeting
    @AppStorage("language") private var language = Locale.current.identifier(.bcp47)
    @AppStorage("consentShown") private var consentShown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            transcript
            footer
        }
        .padding(14)
        .frame(minWidth: 300, maxWidth: .infinity, minHeight: 260, maxHeight: .infinity)
        .background(.regularMaterial)
        .task {
            let all = await SpeechTranscriber.supportedLocales.map { $0.identifier(.bcp47) }
            meeting.languages = all.sorted { name($0) < name($1) }
            if let match = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: language)) {
                language = match.identifier(.bcp47)
            } else { language = "en-US" }
        }
        .alert("Tell people you're recording", isPresented: $meeting.askConsent) {
            Button("Start") { consentShown = true; toggle() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Many places require everyone's consent before a meeting is transcribed.")
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Circle().fill(meeting.started == nil ? Color.secondary.opacity(0.4) : .red).frame(width: 8, height: 8)
            if let started = meeting.started {
                Text(started, style: .timer).monospacedDigit()
            } else {
                Text("Earshot").fontWeight(.semibold)
            }
            Spacer()
            Button(meeting.started == nil ? "Start" : "Stop") {
                if meeting.started == nil && !consentShown { meeting.askConsent = true } else { toggle() }
            }
            .buttonStyle(.borderedProminent)
            .tint(meeting.started == nil ? .accentColor : .red)
            .disabled(meeting.busy)
        }
    }

    private var transcript: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 6) {
                ForEach(meeting.lines) { row($0.who, $0.text).textSelection(.enabled) }
                ForEach(["Them", "Me"], id: \.self) { who in
                    if let text = meeting.live[who], !text.isEmpty { row(who, text).opacity(0.5) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .defaultScrollAnchor(.bottom)
        .overlay {
            if meeting.lines.isEmpty && meeting.live.values.allSatisfy(\.isEmpty) {
                Text(meeting.started == nil ? "Press Start when your meeting begins." : "Listening…")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ who: String, _ text: String) -> Text {
        if who == "Screenshot" { return Text("\(Image(systemName: "camera")) Screenshot saved").foregroundStyle(.secondary) }
        let name = Text(who).fontWeight(.semibold).foregroundStyle(who == "Me" ? Color.secondary : .accentColor)
        return Text("\(name)  \(text)")
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !meeting.status.isEmpty {
                Text(meeting.status).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
            HStack {
                Button { Task { await meeting.screenshot() } } label: { Label("Screenshot", systemImage: "camera") }
                    .help("Control-Option-S works from any app")
                    .disabled(meeting.started == nil)
                Spacer()
                Menu {
                    Picker("Language", selection: $language) {
                        ForEach(meeting.languages, id: \.self) { Text(name($0)).tag($0) }
                    }
                    .pickerStyle(.menu)
                    Button("Open Meetings") {
                        try? FileManager.default.createDirectory(at: Store.folder, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(Store.folder)
                    }
                    Divider()
                    Button("Quit Earshot") { NSApp.terminate(nil) }
                } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
        }
    }

    private func toggle() { Task { await meeting.toggle() } }

    private func name(_ id: String) -> String {
        id == "mul-IN" ? "Indian languages (mixed)" : Locale.current.localizedString(forIdentifier: id) ?? id
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let meeting = Meeting()
    private var item: NSStatusItem!
    private var panel: NSPanel!

    func applicationDidFinishLaunching(_ notification: Notification) {
        Store.end() // clears live.md if the last run crashed

        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 360),
                        styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.sharingType = .none // asks macOS to leave the panel out of screen sharing
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: PanelView(meeting: meeting).ignoresSafeArea())
        panel.center()
        panel.setFrameAutosaveName("Earshot")
        panel.orderFrontRegardless()

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "ear", accessibilityDescription: "Earshot")
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        Hotkey.register { [meeting] in Task { await meeting.screenshot() } }
    }

    @objc private func togglePanel() {
        if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard meeting.started != nil else { return .terminateNow }
        Task { await meeting.stop(); sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }
}
