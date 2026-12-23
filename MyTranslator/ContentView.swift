import SwiftUI

struct ContentView: View {
    @StateObject private var engine = InterpreterEngine()
    @AppStorage("mytranslator_autostart") private var autoStart = false
    @State private var showSettings = false
    @State private var showFullscreen = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    pairPicker
                    statusPill
                    heardCard
                    translationCard
                    startStopButton
                    if let error = engine.errorMessage {
                        Text(error)
                            .foregroundColor(.red)
                            .font(.callout)
                    }
                    quickPhrases
                    historyList
                }
                .padding()
            }
            .navigationTitle("My Translator")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView(engine: engine) }
            .sheet(isPresented: $showFullscreen) { FullscreenView(text: engine.translatedText, engine: engine) }
            .onAppear {
                // Opened from Siri ("Start translating"): begin right away.
                if autoStart {
                    autoStart = false
                    engine.start()
                }
            }
        }
    }

    private var pairPicker: some View {
        Picker("Cặp ngôn ngữ", selection: $engine.pair) {
            ForEach(LanguagePair.allCases) { pair in
                Text(pair.label).tag(pair)
            }
        }
        .pickerStyle(.segmented)
    }

    private var statusPill: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(statusColor)
                .frame(width: 12, height: 12)
            Text(engine.state.label)
                .font(.headline)
            Spacer()
            Text("Nghe: \(engine.pair.first.name) ↔ \(engine.pair.second.name)")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(10)
    }

    private var statusColor: Color {
        switch engine.state {
        case .idle: return .gray
        case .listening: return .green
        case .translating: return .orange
        case .speaking: return .purple
        }
    }

    private var heardCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Nghe được")
                .font(.caption)
                .foregroundColor(.secondary)
            Text(engine.heardText.isEmpty ? "—" : engine.heardText)
                .font(.title3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .cornerRadius(12)
    }

    private var translationCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Bản dịch — bấm để phóng to")
                .font(.caption)
                .foregroundColor(.secondary)
            Text(engine.translatedText.isEmpty ? "—" : engine.translatedText)
                .font(.system(size: 30, weight: .bold))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.systemBackground))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(.separator), lineWidth: 1))
        .onTapGesture {
            if !engine.translatedText.isEmpty { showFullscreen = true }
        }
    }

    private var startStopButton: some View {
        Button {
            if engine.state == .idle {
                engine.start()
            } else {
                engine.stop()
            }
        } label: {
            Text(engine.state == .idle ? "Bắt đầu trò chuyện" : "Dừng")
                .font(.title2.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
        }
        .buttonStyle(.borderedProminent)
        .tint(engine.state == .idle ? .green : .red)
    }

    private var quickPhrases: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Câu nhanh")
                .font(.headline)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(QuickPhrase.all) { phrase in
                    Button(phrase.label) { engine.speakQuickPhrase(phrase) }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var historyList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Lịch sử")
                    .font(.headline)
                Spacer()
                if !engine.turns.isEmpty {
                    Button("Xóa") { engine.clearHistory() }
                        .font(.callout)
                }
            }
            ForEach(engine.turns) { turn in
                VStack(alignment: .leading, spacing: 2) {
                    Text(turn.sourceText)
                        .font(.callout)
                        .foregroundColor(.secondary)
                    Text(turn.translatedText)
                        .font(.callout.bold())
                    Text("\(turn.sourceLang) → \(turn.targetLang)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
                Divider()
            }
        }
    }
}

struct FullscreenView: View {
    let text: String
    let engine: InterpreterEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Text(text)
                .font(.system(size: 44, weight: .bold))
                .multilineTextAlignment(.center)
                .padding()
            HStack(spacing: 16) {
                Button("Đọc lại") { engine.replayTranslation() }
                    .buttonStyle(.borderedProminent)
                Button("Đóng") { dismiss() }
                    .buttonStyle(.bordered)
            }
            Spacer()
        }
        .padding()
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
                }
                Section("Tốc độ đọc") {
                    Slider(value: $speechRate, in: 0.8...1.2, step: 0.05)
                    Text(String(format: "Tốc độ: %.2fx", speechRate))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Section("Siri") {
                    Text("Nói “Hey Siri, open My Translator” để mở app, hoặc “Hey Siri, start translating in My Translator” để mở thẳng vào chế độ nghe.")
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
