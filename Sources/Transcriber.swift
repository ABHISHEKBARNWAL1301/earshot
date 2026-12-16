import AVFoundation
import Speech

/// Turns one audio stream into text, on this Mac, using Apple's speech model.
final class Transcriber {
    struct Failure: LocalizedError { let errorDescription: String? }

    private let analyzer: SpeechAnalyzer
    private let format: AVAudioFormat
    private let input: AsyncStream<AnalyzerInput>.Continuation
    private let results: Task<Void, Never>
    private var converter: AVAudioConverter?

    /// `onText` gets live guesses (final = false), then the settled sentence (final = true).
    init(locale: Locale, onText: @escaping (_ text: String, _ final: Bool) -> Void) async throws {
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw Failure(errorDescription: "\(locale.identifier) isn't supported on this Mac.")
        }
        let module = SpeechTranscriber(locale: locale, transcriptionOptions: [],
                                       reportingOptions: [.volatileResults], attributeOptions: [])
        // Downloads the language once, the first time it's used.
        try await AssetInventory.assetInstallationRequest(supporting: [module])?.downloadAndInstall()
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else {
            throw Failure(errorDescription: "The speech model isn't ready.")
        }
        self.format = format

        let (stream, input) = AsyncStream<AnalyzerInput>.makeStream()
        self.input = input
        analyzer = SpeechAnalyzer(modules: [module])
        results = Task {
            do {
                for try await result in module.results {
                    let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty { onText(text, result.isFinal) }
                }
            } catch { NSLog("Earshot: transcription stopped: \(error)") }
        }
        try await analyzer.start(inputSequence: stream)
    }

    func feed(_ sample: CMSampleBuffer) {
        guard let description = sample.formatDescription else { return }
        let source = AVAudioFormat(cmAudioFormatDescription: description)
        try? sample.withAudioBufferList { list, _ in
            if let buffer = AVAudioPCMBuffer(pcmFormat: source, bufferListNoCopy: list.unsafePointer) { feed(buffer) }
        }
    }

    func feed(_ buffer: AVAudioPCMBuffer) {
        if converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            converter?.primeMethod = .none
        }
        let frames = Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate
        guard let converter,
              let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames) + 64) else { return }
        var used = false
        converter.convert(to: out, error: nil) { _, status in
            status.pointee = used ? .noDataNow : .haveData
            defer { used = true }
            return used ? nil : buffer
        }
        if out.frameLength > 0 { input.yield(AnalyzerInput(buffer: out)) }
    }

    /// Waits for the last words to settle.
    func finish() async {
        input.finish()
        try? await analyzer.finalizeAndFinishThroughEndOfInput()
        await results.value
    }
}
