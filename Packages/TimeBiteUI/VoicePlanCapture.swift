import Foundation

#if os(iOS)
import AVFoundation
import Speech

@MainActor
final class VoicePlanCaptureController: ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var transcript = ""
    @Published var errorMessage: String?

    private let recognizer = SFSpeechRecognizer()
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    func toggle(onFinished: @escaping (String) -> Void) {
        isRecording ? stop(onFinished: onFinished) : start()
    }

    private func start() {
        Task { [weak self] in
            guard let self else { return }
            let speechOK = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
            }
            let microphoneOK = await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    continuation.resume(returning: granted)
                }
            }
            guard speechOK, microphoneOK, let recognizer, recognizer.isAvailable else {
                errorMessage = "Voice capture needs Speech Recognition and Microphone access."
                return
            }
            do {
                try AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement)
                try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
                let request = SFSpeechAudioBufferRecognitionRequest()
                request.shouldReportPartialResults = true
                self.request = request
                transcript = ""
                let input = audioEngine.inputNode
                input.removeTap(onBus: 0)
                let format = input.outputFormat(forBus: 0)
                input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
                audioEngine.prepare()
                try audioEngine.start()
                isRecording = true
                task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                    Task { @MainActor in
                        if let result { self?.transcript = result.bestTranscription.formattedString }
                        if let error { self?.errorMessage = error.localizedDescription; self?.stopEngine() }
                    }
                }
            } catch { errorMessage = error.localizedDescription; stopEngine() }
        }
    }

    private func stop(onFinished: (String) -> Void) {
        stopEngine()
        let value = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.isEmpty { onFinished(value) }
    }

    private func stopEngine() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil; task = nil; isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
#endif
