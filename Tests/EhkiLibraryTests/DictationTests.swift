import EhkiLibrary
import Testing

struct DictationTests {
    @Test func keepsWhatWasHeardWhenTheTextIsFixed() {
        var dictation = Dictation(text: "محتاجين ميرج", heard: "محتاجين ميرج", appName: "Notes", appBundleID: "com.apple.Notes", listener: .tinyASR)
        dictation.text = "محتاجين merge"
        #expect(dictation.heard == "محتاجين ميرج")
    }
}
