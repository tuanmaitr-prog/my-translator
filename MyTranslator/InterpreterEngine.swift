import AVFoundation
import Speech
import SwiftUI

/// Trạng thái hiển thị trên màn hình: Nghỉ / Đang nghe / Đang dịch / Đang nói.
enum InterpreterState {
    case idle, listening, translating, speaking

    var label: String {
        switch self {
        case .idle: return "Nghỉ"
        case .listening: return "Đang nghe"
        case .translating: return "Đang dịch"
        case .speaking: return "Đang nói"
        }
    }
}

struct Turn: Identifiable, Codable {
    var id = UUID()
    var date = Date()
    var sourceText: String
    var sourceLang: String
    var translatedText: String
    var targetLang: String
}

enum TurnStore {
    static let key = "mytranslator_turns"

    static func load() -> [Turn] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let turns = try? JSONDecoder().decode([Turn].self, from: data) else {
            return []
        }
        return turns
    }

    static func save(_ turns: [Turn]) {
        if let data = try? JSONEncoder().encode(turns) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

/// The conversation loop: listen (one language) → translate → speak
/// (the other language) → listen (swapped) → … until Stop.
///
/// Anti-echo: recognition is always stopped before TTS starts and only
/// resumes after TTS finishes, so the mic never hears its own voice.
/// Language rotation: only ONE recognizer runs at a time — after each
/// turn the listen locale swaps to the other side of the pair.
@MainActor
final class InterpreterEngine: NSObject, ObservableObject {
    @Published var state: InterpreterState = .idle
    @Published var heardText = ""
    @Published var translatedText = ""
    @Published var turns: [Turn] = []
    @Published var errorMessage: String?
    @Published var pair: LanguagePair = LanguagePair.load() {
        didSet { pair.save(); stop() }
    }
    /// Swap the two sides of the conversation (which half is mine).
    @Published var flipped = false {
        didSet { stop() }
    }

    private let audioEngine = AVAudioEngine()
    private let synthesizer = AVSpeechSynthesizer()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    /// Fires 1.5s after the last partial result: if the speaker has gone
    /// quiet, treat the partial text as the finished sentence. iOS does
    /// not reliably deliver a final result while audio keeps streaming,
    /// so the app must not wait on isFinal alone — otherwise it listens
    /// forever and never translates.
    private var silenceTask: Task<Void, Never>?
    private var listenStartedAt = Date()
    /// Language being listened to right now (read by the UI to show
    /// live speech in the right half).
    var listenLang: Lang
    private var isRunning = false
    private var handledFinal = false
    private var emptyRestarts = 0

    override init() {
        let loadedPair = LanguagePair.load()
        self.listenLang = loadedPair.first
        super.init()
        synthesizer.delegate = self
        turns = TurnStore.load()
    }

    // MARK: - Public control

    func start() {
        guard !isRunning else { return }
        errorMessage = nil
        Task {
            let speechOK = await requestSpeechAuthorization()
            let micOK = await requestMicPermission()
            guard speechOK, micOK else {
                errorMessage = "App cần quyền Micro và Nhận dạng giọng nói. Bật trong Cài đặt → My Translator."
                return
            }
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playAndRecord, mode: .spokenAudio,
                                       options: [.defaultToSpeaker, .duckOthers])
                try session.setActive(true, options: .notifyOthersOnDeactivation)
            } catch {
                errorMessage = "Không mở được âm thanh: \(error.localizedDescription)"
                return
            }
            isRunning = true
            heardText = ""
            translatedText = ""
            listenLang = flipped ? pair.second : pair.first
            emptyRestarts = 0
            state = .listening
            beginListening(locale: listenLang)
        }
    }

    func stop() {
        isRunning = false
        handledFinal = true
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        synthesizer.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        state = .idle
    }

    /// Speak a canned quick phrase in the other person's language right now.
    func speakQuickPhrase(_ phrase: QuickPhrase) {
        let other = pair.other(of: listenLang)
        let text = phrase.text(for: other.code2)
        let turn = Turn(sourceText: phrase.text(for: listenLang.code2), sourceLang: listenLang.name,
                        translatedText: text, targetLang: other.name)
        turns.insert(turn, at: 0)
        if turns.count > 100 { turns = Array(turns.prefix(100)) }
        TurnStore.save(turns)
        translatedText = text
        heardText = phrase.text(for: listenLang.code2)
        speakAndResume(text, lang: other)
    }

    /// Speak any text aloud in the given language (replay a bubble).
    func speakText(_ text: String, lang: Lang) {
        guard !text.isEmpty else { return }
        speakAndResume(text, lang: lang)
    }

    /// Read the current translation aloud again.
    func replayTranslation() {
        guard !translatedText.isEmpty else { return }
        speakAndResume(translatedText, lang: pair.other(of: listenLang))
    }

    func clearHistory() {
        turns = []
        TurnStore.save([])
    }

    // MARK: - Listening

    private func beginListening(locale lang: Lang) {
        guard isRunning else { return }
        handledFinal = false
        listenStartedAt = Date()
        silenceTask?.cancel()
        silenceTask = nil
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: lang.bcp47)) else {
            errorMessage = "iPhone chưa hỗ trợ nhận dạng \(lang.name)."
            stop()
            return
        }
        guard recognizer.isAvailable else {
            errorMessage = "Nhận dạng giọng nói chưa sẵn sàng, kiểm tra mạng rồi bấm Bắt đầu lại."
            stop()
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = false
        recognitionRequest = request

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            Task { @MainActor in
                if let result {
                    self.heardText = result.bestTranscription.formattedString
                    if result.isFinal {
                        self.silenceTask?.cancel()
                        self.silenceTask = nil
                        let text = result.bestTranscription.formattedString
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        if !text.isEmpty {
                            await self.handleFinal(text)
                        }
                    } else {
                        // Partial only: restart the silence timer, and cap
                        // one utterance at 12s so a long monologue still
                        // gets translated instead of listening forever.
                        self.scheduleSilenceFinalize()
                        if Date().timeIntervalSince(self.listenStartedAt) > 12 {
                            await self.finalizeCurrentSpeech()
                        }
                    }
                }
                if error != nil, !self.handledFinal {
                    // Task tự kết thúc (hết ~1 phút, mất mạng, im lặng lâu): nghe lại.
                    self.emptyRestarts += 1
                    if self.emptyRestarts > 3 {
                        self.errorMessage = "Không nghe rõ, bấm Dừng rồi Bắt đầu lại nhé."
                        self.stop()
                    } else if self.isRunning {
                        self.beginListening(locale: self.listenLang)
                    }
                }
            }
        }

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            errorMessage = "Không mở được micro: \(error.localizedDescription)"
            stop()
        }
    }

    private func stopListening() {
        handledFinal = true
        silenceTask?.cancel()
        silenceTask = nil
        recognitionRequest?.endAudio()
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionTask = nil
        recognitionRequest = nil
    }

    /// The speaker went quiet (or talked too long): finish the current
    /// partial sentence now instead of waiting for a final result.
    private func finalizeCurrentSpeech() async {
        guard isRunning, !handledFinal else { return }
        let text = heardText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        silenceTask?.cancel()
        silenceTask = nil
        await handleFinal(text)
    }

    private func scheduleSilenceFinalize() {
        silenceTask?.cancel()
        silenceTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            await self.finalizeCurrentSpeech()
        }
    }

    private func handleFinal(_ text: String) async {
        stopListening()
        guard isRunning else { return }
        emptyRestarts = 0
        let from = listenLang
        let to = pair.other(of: from)
        state = .translating
        guard let translated = await TranslationService.translate(text: text, from: from, to: to),
              !translated.isEmpty else {
            errorMessage = "Dịch lỗi, nói lại câu đó giúp mình."
            state = .listening
            beginListening(locale: from)
            return
        }
        translatedText = translated
        let turn = Turn(sourceText: text, sourceLang: from.name,
                        translatedText: translated, targetLang: to.name)
        turns.insert(turn, at: 0)
        if turns.count > 100 { turns = Array(turns.prefix(100)) }
        TurnStore.save(turns)
        speakAndResume(translated, lang: to)
    }

    // MARK: - Speaking (TTS)

    /// Stop the mic, mark the speaking state, then read aloud. When TTS
    /// finishes, the delegate rotates the listen language and resumes.
    private func speakAndResume(_ text: String, lang: Lang) {
        stopListening()
        state = .speaking
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = bestVoice(for: lang)
            ?? AVSpeechSynthesisVoice(language: lang.ttsFallback)
        // AVSpeechUtterance rate: 0.5 is normal speed, 1.0 is the maximum.
        // KeyStore holds a 0.8-1.2x multiplier (default 1.0x), so scale it.
        utterance.rate = Float(0.5 * KeyStore.speechRate())
        utterance.volume = 1.0
        synthesizer.speak(utterance)
    }

    /// Best installed voice for a language: premium, then enhanced,
    /// then the plain one — closer to natural speech than the default.
    private func bestVoice(for lang: Lang) -> AVSpeechSynthesisVoice? {
        let prefix = String(lang.tts.prefix(2))
        let matches = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix(prefix) }
        return matches.first { $0.quality == .premium }
            ?? matches.first { $0.quality == .enhanced }
            ?? matches.first { $0.language == lang.tts }
            ?? matches.first
    }

    // MARK: - Permissions

    private func requestSpeechAuthorization() async -> Bool {
        await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status == .authorized)
            }
        }
    }

    private func requestMicPermission() async -> Bool {
        await withCheckedContinuation { cont in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                cont.resume(returning: granted)
            }
        }
    }
}

extension InterpreterEngine: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            // Replay of a bubble while idle: just go back to idle.
            if !self.isRunning { self.state = .idle; return }
            guard self.state == .speaking else { return }
            // Xoay lượt: lượt sau nghe ngôn ngữ còn lại.
            self.listenLang = self.pair.other(of: self.listenLang)
            self.state = .listening
            self.beginListening(locale: self.listenLang)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if self.isRunning { self.stop() }
        }
    }
}
