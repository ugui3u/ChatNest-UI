#if !SWIFT_PACKAGE
    import Testing
    import Foundation
    @testable import ChatNest

    @MainActor
    struct PreferenceTests {
        @Test func notesIntersectSearchAndCategory() {
            var data = LocalPreferences()
            data.notes = []
            data.save(SavedNote(text: "  Orion  "))
            data.save(SavedNote(text: "Orion"))
            data.save(SavedNote(text: "Orion", health: true))
            data.save(SavedNote(text: "  "))
            #expect(data.filtered("ori", healthOnly: false).count == 2)
            #expect(data.filtered(" oRi ", healthOnly: true).count == 1)
            #expect(data.filtered("Delta", healthOnly: true).isEmpty)
            data.automatic = false
            data.save(SavedNote(text: "Orion"))
            var edited = data.notes[0]
            edited.text = "Changed"
            data.save(edited)
            #expect(data.notes.count == 3)
            #expect(data.notes[0].text == "Changed")
        }
        @Test func savedPreferencesRestoreIndependently() throws {
            let suite = "ChatNest.Preferences." + UUID().uuidString
            let db = try #require(UserDefaults(suiteName: suite))
            defer { db.removePersistentDomain(forName: suite) }
            let store = PreferenceStore(defaults: db)
            #expect(store.value.nickname == "莺")
            store.value.nickname = "Nova"
            store.value.behavior.chat = "Chat preview"
            store.value.behavior.kernel = "Kernel preview"
            store.value.behavior.tone = "直言不讳"
            store.value.behavior.warmth = 0
            store.value.enabled = false
            store.value.notes = []
            store.value.togglePlugin("Marketing")
            #expect(PreferenceStore(defaults: db).value == store.value)
            #expect(!PreferenceStore(defaults: nil).value.notes.isEmpty)
            #expect(PreferenceStore(defaults: nil).value.behavior.chat != store.value.behavior.chat)
        }
        @Test func pluginListHasNoDuplicates() {
            var data = LocalPreferences()
            let n = data.installed.count
            data.togglePlugin("GitHub")
            #expect(data.installed.count == n - 1)
            data.togglePlugin("GitHub")
            #expect(Set(data.installed).count == n)
        }
    }
#endif
