import Foundation
import Speech
import AVFoundation

@MainActor
final class SpeechRecognizerService: ObservableObject {
    @Published var transcript: String = ""
    @Published var isRecording: Bool = false
    @Published var errorMessage: String?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    func toggleRecording(onFinalResult: @escaping (String) -> Void) {
        if isRecording {
            stopRecording(commit: true, onFinalResult: onFinalResult)
        } else {
            startRecording(onFinalResult: onFinalResult)
        }
    }

    func startRecording(onFinalResult: @escaping (String) -> Void) {
        errorMessage = nil
        transcript = ""

        SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard authStatus == .authorized else {
                    self.errorMessage = "请在系统设置中允许「语音识别」权限"
                    return
                }
                self.requestMicAndBegin(onFinalResult: onFinalResult)
            }
        }
    }

    private func requestMicAndBegin(onFinalResult: @escaping (String) -> Void) {
        AVAudioApplication.requestRecordPermission { [weak self] granted in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard granted else {
                    self.errorMessage = "请在系统设置中允许「麦克风」权限"
                    return
                }
                self.beginSession(onFinalResult: onFinalResult)
            }
        }
    }

    private func beginSession(onFinalResult: @escaping (String) -> Void) {
        stopRecording(commit: false, onFinalResult: { _ in })

        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "当前设备语音识别不可用"
            return
        }

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            self.recognitionRequest = request

            let inputNode = audioEngine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }

            audioEngine.prepare()
            try audioEngine.start()
            isRecording = true

            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let result {
                        self.transcript = result.bestTranscription.formattedString
                        if result.isFinal {
                            let final = self.transcript
                            self.stopRecording(commit: false, onFinalResult: { _ in })
                            onFinalResult(final)
                        }
                    }
                    if error != nil && self.isRecording {
                        self.stopRecording(commit: false, onFinalResult: { _ in })
                    }
                }
            }
        } catch {
            errorMessage = "启动录音失败：\(error.localizedDescription)"
            isRecording = false
        }
    }

    func stopRecording(commit: Bool, onFinalResult: @escaping (String) -> Void) {
        let captured = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        isRecording = false

        if commit && !captured.isEmpty {
            onFinalResult(captured)
        }
    }
}
