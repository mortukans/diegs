import Foundation
import AVFoundation
import Combine
import Speech
import UIKit

/// Records from the microphone and turns speech into text with Apple's speech recognizer.
@MainActor
final class SpeechRecorder: ObservableObject {
    @Published var isRecording = false
    @Published var transcript = ""
    @Published var seconds = 0
    @Published var errorMessage: String?

    /// Gets the text and the seconds as soon as a recording ends, whoever ended it.
    var onFinish: ((String, Int) -> Void)?

    private let engine = AVAudioEngine()
    private var starting = false
    private var watchers: Set<AnyCancellable> = []
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var timer: Timer?
    /// Results of an earlier recording can still arrive after the next one has begun.
    private var recordingNumber = 0

    /// Latvian first; if the phone can't recognise Latvian, the user is told to type or use keyboard dictation.
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "lv-LV"))

    init() {
        let center = NotificationCenter.default
        // A call, Siri or an alarm takes the microphone away and nothing gives it back.
        center.publisher(for: AVAudioSession.interruptionNotification)
            .filter { ($0.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.stop() } }
            .store(in: &watchers)
        // Headphones plugged in or out: iOS stops the engine.
        center.publisher(for: .AVAudioEngineConfigurationChange, object: engine)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { if let self, !self.engine.isRunning { self.stop() } } }
            .store(in: &watchers)
        // Recording can't go on in the background; saved right here, as iOS may close the app without a word.
        center.publisher(for: UIApplication.didEnterBackgroundNotification)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.stop() } }
            .store(in: &watchers)
    }

    var isAvailable: Bool { recognizer?.isAvailable ?? false }

    func start() async {
        guard !isRecording, !starting else { return }
        starting = true
        defer { starting = false }
        errorMessage = nil
        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "Šis telefons neatpazīst latviešu runu. Raksti tekstu vai izmanto tastatūras mikrofona pogu."
            return
        }
        let speechOK = await Self.requestSpeechAuthorization()
        let micOK = await AVAudioApplication.requestRecordPermission()
        guard speechOK, micOK else {
            errorMessage = "Atļauj mikrofonu un runas atpazīšanu iPhone iestatījumos."
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            self.request = request

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.makeTap(request))
            engine.prepare()
            try engine.start()

            recordingNumber += 1
            transcript = ""
            seconds = 0
            isRecording = true
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.seconds += 1 }
            }

            task = recognizer.recognitionTask(with: request, resultHandler: Self.makeResultHandler(owner: self, number: recordingNumber))
        } catch {
            errorMessage = "Neizdevās sākt ierakstu: \(error.localizedDescription)"
            cleanup()
        }
    }

    private func handle(text: String?, finished: Bool, number: Int) {
        guard number == recordingNumber, isRecording else { return }
        if let text { transcript = text }
        if finished { cleanup() }
    }

    // These closures run on audio/speech background threads, so they are built outside the main actor.
    nonisolated private static func requestSpeechAuthorization() async -> Bool {
        await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0 == .authorized) }
        }
    }

    nonisolated private static func makeTap(_ request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
        { buffer, _ in request.append(buffer) }
    }

    nonisolated private static func makeResultHandler(owner: SpeechRecorder, number: Int) -> (SFSpeechRecognitionResult?, Error?) -> Void {
        { [weak owner] result, error in
            let text = result?.bestTranscription.formattedString
            let finished = error != nil || (result?.isFinal ?? false)
            Task { @MainActor in owner?.handle(text: text, finished: finished, number: number) }
        }
    }

    func stop() {
        request?.endAudio()
        cleanup()
    }

    private func cleanup() {
        guard isRecording || engine.isRunning else { return }
        let wasRecording = isRecording
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        timer?.invalidate()
        timer = nil
        isRecording = false
        if wasRecording { onFinish?(transcript, seconds) }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
