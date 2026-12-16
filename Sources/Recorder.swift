import ScreenCaptureKit

/// Captures what the Mac plays ("Them") and the microphone ("Me") as two separate streams.
final class Recorder: NSObject, SCStreamOutput, SCStreamDelegate {
    private let them: Transcriber, me: Transcriber
    private let onStop: (Error) -> Void
    private let queue = DispatchQueue(label: "earshot.audio")
    private var stream: SCStream?

    init(them: Transcriber, me: Transcriber, onStop: @escaping (Error) -> Void) {
        (self.them, self.me, self.onStop) = (them, me, onStop)
    }

    func start() async throws {
        guard let display = try await SCShareableContent.current.displays.first else {
            throw Transcriber.Failure(errorDescription: "No display found.")
        }
        // macOS ties system audio to a display. Only sound is read; no screen output is added.
        let config = SCStreamConfiguration()
        (config.width, config.height) = (2, 2)
        config.capturesAudio = true
        config.captureMicrophone = true
        config.excludesCurrentProcessAudio = true

        let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []),
                              configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        try stream.addStreamOutput(self, type: .microphone, sampleHandlerQueue: queue)
        try await stream.startCapture()
        self.stream = stream
    }

    func stop() async {
        try? await stream?.stopCapture()
        stream = nil
        await them.finish()
        await me.finish()
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard sample.isValid else { return }
        if type == .audio { them.feed(sample) } else if type == .microphone { me.feed(sample) }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) { onStop(error) }
}
