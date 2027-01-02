import CTranscribe
import Foundation

@main
struct Mac {
    static func main() {
        let arguments = CommandLine.arguments
        Engine.watchMessages()
        guard let engine = Engine(arguments[1], TRANSCRIBE_BACKEND_AUTO, "mac") else { exit(1) }
        for clip in ["s5", "s10", "s30", "s60"] {
            engine.hear(clip, samples(URL(fileURLWithPath: arguments[2]).appending(path: clip + ".wav")), "front")
        }
    }
}
