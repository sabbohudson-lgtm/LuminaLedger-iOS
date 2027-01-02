import Foundation
import AVFoundation
import Speech

/// iOS 专属：按住说话实时语音转文字引擎（兼容 iOS 16+，使用原生 AVAudioEngine + SFSpeechRecognizer）
@MainActor
final class VoiceSpeechRecognizer: ObservableObject {
    enum StartOutcome {
        case started
        case requestedPermission
        case denied(String)
        case failed(String)
    }

    @Published var isListening: Bool = false
    @Published var transcript: String = ""
    @Published var audioLevel: Double = 0.0

    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private lazy var speechRecognizer: SFSpeechRecognizer? = {
        SFSpeechRecognizer(locale: Locale(identifier: "zh-CN")) ?? SFSpeechRecognizer()
    }()

    private var finalizeCallback: ((String) -> Void)?
    private var finalizeTimerTask: Task<Void, Never>?
    private var hasDeliveredFinal: Bool = false

    func startHoldToTalk(onOutcome: @escaping (StartOutcome) -> Void) {
        let speechStatus = SFSpeechRecognizer.authorizationStatus()
        let micStatus = AVAudioSession.sharedInstance().recordPermission

        if speechStatus == .notDetermined || micStatus == .undetermined {
            requestPermissions { granted in
                if granted {
                    onOutcome(.requestedPermission)
                } else {
                    onOutcome(.denied("请在系统「设置 → Heynote」开启麦克风和语音识别权限"))
                }
            }
            return
        }

        guard speechStatus == .authorized else {
            onOutcome(.denied("未开启语音识别权限，请在系统「设置 → Heynote」中允许"))
            return
        }
        guard micStatus == .granted else {
            onOutcome(.denied("未开启麦克风权限，请在系统「设置 → Heynote」中允许"))
            return
        }
        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            onOutcome(.failed("当前语音识别服务暂不可用，请稍后重试或直接文字输入"))
            return
        }

        cleanupAudioAndTask()
        transcript = ""
        audioLevel = 0.0
        hasDeliveredFinal = false
        finalizeCallback = nil

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.addsPunctuation = false
            self.recognitionRequest = request

            let inputNode = audioEngine.inputNode
            inputNode.removeTap(onBus: 0)
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            guard recordingFormat.sampleRate > 0, recordingFormat.channelCount > 0 else {
                cleanupAudioAndTask()
                onOutcome(.failed("未检测到可用麦克风输入"))
                return
            }

            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
                request.append(buffer)
                let level = VoiceSpeechRecognizer.computeLevel(from: buffer)
                Task { @MainActor [weak self] in
                    guard let self, self.isListening else { return }
                    self.audioLevel = self.audioLevel * 0.55 + level * 0.45
                }
            }

            audioEngine.prepare()
            try audioEngine.start()
            isListening = true

            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let result {
                        let text = result.bestTranscription.formattedString
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        if !text.isEmpty {
                            self.transcript = text
                        }
                        if result.isFinal, self.finalizeCallback != nil {
                            self.deliverFinalIfNeeded()
                        }
                    }
                    if error != nil, self.finalizeCallback != nil {
                        self.deliverFinalIfNeeded()
                    }
                }
            }

            onOutcome(.started)
        } catch {
            cleanupAudioAndTask()
            onOutcome(.failed("启动语音录音失败：\(error.localizedDescription)"))
        }
    }

    func stopAndFinalize(onFinalText: @escaping (String) -> Void) {
        guard isListening else {
            onFinalText(transcript.trimmingCharacters(in: .whitespacesAndNewlines))
            return
        }
        isListening = false
        audioLevel = 0.0
        hasDeliveredFinal = false
        finalizeCallback = onFinalText

        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()

        finalizeTimerTask?.cancel()
        finalizeTimerTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 320_000_000)
            guard let self else { return }
            self.deliverFinalIfNeeded()
        }
    }

    func cancel() {
        finalizeTimerTask?.cancel()
        finalizeTimerTask = nil
        finalizeCallback = nil
        hasDeliveredFinal = true
        isListening = false
        transcript = ""
        audioLevel = 0.0
        cleanupAudioAndTask()
    }

    private func deliverFinalIfNeeded() {
        guard !hasDeliveredFinal else { return }
        hasDeliveredFinal = true
        finalizeTimerTask?.cancel()
        finalizeTimerTask = nil
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let cb = finalizeCallback
        finalizeCallback = nil
        cleanupAudioAndTask()
        cb?(text)
    }

    private func cleanupAudioAndTask() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func requestPermissions(completion: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { speechAuth in
            guard speechAuth == .authorized else {
                Task { @MainActor in completion(false) }
                return
            }
            AVAudioSession.sharedInstance().requestRecordPermission { micGranted in
                Task { @MainActor in completion(micGranted) }
            }
        }
    }

    private nonisolated static func computeLevel(from buffer: AVAudioPCMBuffer) -> Double {
        guard let channelData = buffer.floatChannelData?[0] else { return 0 }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return 0 }
        var sumSq: Float = 0
        for i in 0..<frames {
            let s = channelData[i]
            sumSq += s * s
        }
        let rms = sqrt(sumSq / Float(frames))
        let scaled = min(1.0, max(0.0, Double(rms) * 8.5))
        return scaled
    }
}
