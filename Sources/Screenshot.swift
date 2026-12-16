import AppKit
import Carbon.HIToolbox
import ScreenCaptureKit

enum Screenshot {
    /// A JPEG of the screen the pointer is on, without Earshot's own panel.
    @MainActor
    static func take() async throws -> Data {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let id = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        let content = try await SCShareableContent.current
        guard let display = content.displays.first(where: { $0.displayID == id }) ?? content.displays.first else {
            throw Transcriber.Failure(errorDescription: "No display found.")
        }
        let me = content.applications.filter { $0.processID == getpid() }
        let config = SCStreamConfiguration()
        config.width = min(2000, display.width * 2) // sharp enough to read, small enough to send to an AI
        config.height = config.width * display.height / display.width
        let image = try await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(display: display, excludingApplications: me, exceptingWindows: []), configuration: config)
        guard let jpeg = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.8]) else {
            throw Transcriber.Failure(errorDescription: "Couldn't save the image.")
        }
        return jpeg
    }
}

/// Control-Option-S, from any app. Needs no extra permission.
enum Hotkey {
    private static var action: (() -> Void)?

    static func register(_ action: @escaping () -> Void) {
        self.action = action
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), { _, _, _ in Hotkey.action?(); return noErr }, 1, &event, nil, nil)
        var key: EventHotKeyRef?
        RegisterEventHotKey(UInt32(kVK_ANSI_S), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x45415253, id: 1),
                            GetEventDispatcherTarget(), 0, &key)
    }
}
