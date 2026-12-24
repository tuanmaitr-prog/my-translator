import SwiftUI

/// Conversation view, modelled on Apple Translate's conversation mode:
/// the other person's half is flipped 180° so they can read it from
/// across the table. No mic tap per turn — one Start begins the
/// hands-free loop (listen → translate → speak → listen …) until Stop.
///
/// Each half shows the whole exchange in one language: things that
/// person said (right, white) and translations for them (left, cyan).
/// Every bubble has a play button to hear it again.
struct ContentView: View {
    @StateObject private var engine = InterpreterEngine()
    @AppStorage("mytranslator_autostart") private var autoStart = false
    @State private var showSettings = false
    @State private var showMore = false

    private var myLang: Lang { engine.flipped ? engine.pair.second : engine.pair.first }
    private var theirLang: Lang { engine.flipped ? engine.pair.first : engine.pair.second }

    /// One bubble in one half of the screen.
    private struct Bubble: Identifiable {
        let id: String
        let text: String
        let lang: Lang
        let isOriginal: Bool
    }

    /// All bubbles for one half, oldest first. Turns are stored
    /// newest-first, so reverse them; each turn contributes exactly
    /// one bubble per half (its original or its translation).
    private func bubbles(for zoneLang: Lang) -> [Bubble] {
        engine.turns.reversed().map { turn in
            if turn.sourceLang == zoneLang.name {
                return Bubble(id: turn.id.uuidString + "-o", text: turn.sourceText,
                              lang: zoneLang, isOriginal: true)
            } else {
                return Bubble(id: turn.id.uuidString + "-t", text: turn.translatedText,
                              lang: zoneLang, isOriginal: false)
            }
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                zone(theirLang, flipped: true)
                    .frame(maxHeight: .infinity)
                divider
                zone(myLang, flipped: false)
                    .frame(maxHeight: .infinity)
                controlBar
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) { SettingsView(engine: engine) }
        .sheet(isPresented: $showMore) { MoreSheet(engine: engine) }
        .onAppear {
            // Opened from Siri ("Start translating"): begin right away.
            if autoStart {
                autoStart = false
                engine.start()
            }
        }
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack {
            Menu {
                ForEach(LanguagePair.allCases) { pair in
                    Button(pair.label) { engine.pair = pair }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(engine.pair.label)
                        .font(.headline)
                        .foregroundColor(.white)
                    Image(systemName: "chevron.down")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 10, height: 10)
                Text(engine.state.label)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button { showSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.title3)
                    .foregroundColor(.cyan)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var statusColor: Color {
        switch engine.state {
        case .idle: return .gray
        case .listening: return .green
        case .translating: return .orange
        case .speaking: return .purple
        }
    }

    // MARK: - Conversation halves

    private func zone(_ zoneLang: Lang, flipped: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(zoneLang.name)
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 8)
                    ForEach(bubbles(for: zoneLang)) { bubble in
                        bubbleRow(bubble)
                    }
                    // Speech in progress, not saved as a turn yet.
                    if (engine.state == .listening || engine.state == .translating),
                       !engine.heardText.isEmpty,
                       engine.listenLang.name == zoneLang.name {
                        liveRow(text: engine.heardText)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 16)
            }
            .onChange(of: engine.turns.count) { _ in
                withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .onChange(of: engine.heardText) { _ in
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
        .rotationEffect(flipped ? .degrees(180) : .degrees(0))
    }

    private func bubbleRow(_ bubble: Bubble) -> some View {
        HStack(alignment: .center, spacing: 8) {
            if bubble.isOriginal {
                Spacer(minLength: 40)
                playButton(text: bubble.text, lang: bubble.lang)
                Text(bubble.text)
                    .font(.title3)
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(.systemGray5))
                    .cornerRadius(18)
            } else {
                Text(bubble.text)
                    .font(.title3)
                    .foregroundColor(.cyan)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(.systemGray5))
                    .cornerRadius(18)
                playButton(text: bubble.text, lang: bubble.lang)
                Spacer(minLength: 40)
            }
        }
    }

    private func liveRow(text: String) -> some View {
        HStack {
            Spacer(minLength: 40)
            Text(text)
                .font(.title3)
                .foregroundColor(.white.opacity(0.7))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(.systemGray5))
                .cornerRadius(18)
        }
    }

    private func playButton(text: String, lang: Lang) -> some View {
        Button { engine.speakText(text, lang: lang) } label: {
            Image(systemName: "play.circle.fill")
                .font(.title2)
                .foregroundColor(.cyan)
        }
    }

    // MARK: - Divider (swap sides)

    private var divider: some View {
        ZStack {
            Divider().background(Color(.systemGray3))
            Button {
                engine.flipped.toggle()
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.headline)
                    .foregroundColor(.cyan)
                    .padding(10)
                    .background(Color(.systemGray5))
                    .clipShape(Circle())
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Controls: one Start/Stop, no per-turn mic tap

    private var controlBar: some View {
        VStack(spacing: 6) {
            if let error = engine.errorMessage {
                Text(error)
                    .foregroundColor(.red)
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }
            ZStack {
                VStack(spacing: 6) {
                    Button {
                        if engine.state == .idle {
                            engine.start()
                        } else {
                            engine.stop()
                        }
                    } label: {
                        Image(systemName: engine.state == .idle ? "mic.fill" : "stop.fill")
                            .font(.system(size: 30))
                            .foregroundColor(.white)
                            .frame(width: 76, height: 76)
                            .background(engine.state == .idle ? Color.green : Color.red)
                            .clipShape(Circle())
                    }
                    Text(statusHint)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                HStack {
                    Spacer()
                    Button { showMore = true } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title)
                            .foregroundColor(.cyan)
                    }
                    .padding(.trailing, 20)
                }
            }
            .padding(.bottom, 8)
        }
    }

    private var statusHint: String {
        switch engine.state {
        case .idle: return "Bấm để bắt đầu trò chuyện"
        case .listening: return "Đang nghe — cứ nói tự nhiên"
        case .translating: return "Đang dịch…"
        case .speaking: return "Đang nói…"
        }
    }
}

/// Quick phrases + clear history, behind the "…" button so the
/// conversation screen stays clean.
struct MoreSheet: View {
    @ObservedObject var engine: InterpreterEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Câu nhanh — bấm để nói ngay bằng ngôn ngữ của người đối diện.")
                    .font(.callout)
                    .foregroundColor(.secondary)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(QuickPhrase.all) { phrase in
                        Button(phrase.label) { engine.speakQuickPhrase(phrase) }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)
                    }
                }
                Spacer()
                if !engine.turns.isEmpty {
                    Button("Xóa lịch sử", role: .destructive) { engine.clearHistory() }
                        .frame(maxWidth: .infinity)
                }
            }
            .padding()
            .navigationTitle("Thêm")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var engine: InterpreterEngine
    @Environment(\.dismiss) private var dismiss
    @State private var apiKey = ""
    @State private var model = ""
    @State private var speechRate = 1.0

    var body: some View {
        NavigationView {
            Form {
                Section("Gemini API key") {
                    SecureField("Dán key Gemini vào đây", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Link("Lấy key miễn phí tại Google AI Studio",
                         destination: URL(string: "https://aistudio.google.com/apikey")!)
                    Text("Không có key, app vẫn dịch bằng MyMemory (chất lượng thấp hơn). Key chỉ lưu trên máy này.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Section("Model Gemini") {
                    TextField("Model", text: $model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Text("Mặc định: gemini-3.5-flash-lite (miễn phí). Model cũ gemini-2.0-flash đã bị Google tắt từ 1/6/2026.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Section("Tốc độ đọc") {
                    Slider(value: $speechRate, in: 0.8...1.2, step: 0.05)
                    Text(String(format: "Tốc độ: %.2fx", speechRate))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Section("Siri") {
                    Text("Nói “Hey Siri, open My Translator” để mở app.")
                        .font(.callout)
                }
            }
            .navigationTitle("Cài đặt")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") {
                        KeyStore.save(apiKey: apiKey, model: model, speechRate: speechRate)
                        dismiss()
                    }
                }
            }
            .onAppear {
                apiKey = KeyStore.apiKey()
                model = KeyStore.model()
                speechRate = KeyStore.speechRate()
            }
        }
    }
}
