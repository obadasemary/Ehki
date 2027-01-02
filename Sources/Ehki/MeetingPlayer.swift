import AVFAudio
import EhkiEngines
import EhkiMeetings
import Observation

@MainActor
@Observable
final class MeetingPlayer {
    private(set) var playing: Int?
    private var player: AVAudioPlayer?
    private var ending: Task<Void, Never>?

    func toggle(_ line: Meeting.Line, from sound: MeetingSound) {
        let isSame = playing == line.id
        stop()
        guard !isSame else { return }
        let range = Int(max(0, line.start - 0.3) * Sound.rate)..<Int((line.end + 0.3) * Sound.rate)
        guard let samples = try? sound.samples(in: range), !samples.isEmpty, let player = try? AVAudioPlayer(data: Self.wave(samples)) else { return }
        self.player = player
        playing = line.id
        player.play()
        ending = Task {
            try? await Task.sleep(for: .seconds(player.duration + 0.1))
            if !Task.isCancelled { stop() }
        }
    }

    func stop() {
        ending?.cancel()
        player?.stop()
        (player, playing) = (nil, nil)
    }

    static func wave(_ samples: [Float]) -> Data {
        let sound = samples.map { Int16(max(-1, min(1, $0)) * 32_767).littleEndian }.withUnsafeBytes { Data($0) }
        var data = Data("RIFF".utf8)
        func add(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        func addShort(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        add(UInt32(36 + sound.count))
        data += Data("WAVEfmt ".utf8)
        add(16)
        addShort(1)
        addShort(1)
        add(UInt32(Sound.rate))
        add(UInt32(Sound.rate) * 2)
        addShort(2)
        addShort(16)
        data += Data("data".utf8)
        add(UInt32(sound.count))
        return data + sound
    }
}
