import AppIntents
import Foundation

/// Siri entry point: "Hey Siri, start translating in My Translator"
/// opens the app and starts listening right away.
///
/// Plain "Hey Siri, open My Translator" needs no code at all — Siri
/// opens any installed app by its display name. This shortcut adds the
/// one extra step: opening straight into the conversation loop.
struct StartTranslatingIntent: AppIntent, OpenIntent {
    static var title: LocalizedStringResource = "Start Translating"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(true, forKey: "mytranslator_autostart")
        return .result()
    }
}

struct MyTranslatorShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartTranslatingIntent(),
            phrases: [
                "Start translating in \(.applicationName)",
                "Start translator in \(.applicationName)",
                "Bắt đầu dịch trong \(.applicationName)"
            ],
            shortTitle: "Start Translating",
            systemImageName: "mic.fill"
        )
    }
}
