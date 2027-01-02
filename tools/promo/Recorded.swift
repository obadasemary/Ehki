import AVFoundation

struct Recording {
    let samples: [[Float]]
    let rate: Double

    init(_ path: String) {
        let file = try! AVAudioFile(forReading: URL(filePath: path))
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try! file.read(into: buffer)
        samples = (0..<Int(file.processingFormat.channelCount)).map { Array(UnsafeBufferPointer(start: buffer.floatChannelData![$0], count: Int(buffer.frameLength))) }
        rate = file.processingFormat.sampleRate
    }

    func cut(_ start: Double, _ long: Double, channel: Int = 0, speed: Double = 1, rise: Double = 0.002, fall: Double = 0.1) -> [Double] {
        let source = samples[min(channel, samples.count - 1)]
        return (0..<Int(long * Sound.rate)).map { index in
            let time = Double(index) / Sound.rate
            let place = (start + time * speed) * rate
            let whole = Int(place)
            guard whole >= 1, whole + 2 < source.count else { return 0 }
            let part = place - Double(whole)
            let (a, b, c, d) = (Double(source[whole - 1]), Double(source[whole]), Double(source[whole + 1]), Double(source[whole + 2]))
            let value = b + 0.5 * part * (c - a + part * (2 * a - 5 * b + 4 * c - d + part * (3 * (b - c) + d - a)))
            return value * min(1, time / rise) * min(1, (long - time) / fall)
        }
    }

    func hit(near time: Double, _ long: Double, speed: Double = 1, fall: Double = 0.1) -> [Double] {
        let source = samples[0]
        let (from, to) = (Int((time - 0.03) * rate), Int((time + 0.09) * rate))
        let most = source[from..<to].reduce(Float(0)) { max($0, abs($1)) }
        let first = (from..<to).first { abs(source[$0]) > most * 0.2 } ?? from
        let piece = cut(Double(first) / rate - 0.003, long, speed: speed, fall: fall)
        let loud = piece.prefix(Int(0.25 * Sound.rate)).reduce(0) { max($0, abs($1)) }
        return piece.map { $0 / max(loud, 0.001) }
    }
}

struct Players {
    private static let strings: [(Double, Double)] = [
        (5.795, 88.10), (8.195, 86.74), (9.740, 85.94), (11.905, 85.02), (13.950, 83.91), (16.015, 83.22), (17.985, 81.89), (20.275, 81.14), (22.415, 80.37),
        (24.730, 79.08), (26.855, 78.28), (29.475, 77.01), (31.825, 76.15), (34.675, 75.01), (36.845, 73.99), (38.890, 72.85), (41.290, 71.97), (43.715, 71.20),
        (46.835, 70.06), (49.975, 69.12), (54.165, 67.95), (56.310, 67.03), (59.850, 66.08), (63.715, 65.02), (66.500, 64.13), (71.335, 63.04), (75.915, 62.04),
        (81.045, 61.03), (86.000, 59.98), (90.840, 59.24), (95.505, 58.24), (100.370, 57.17), (105.300, 56.05), (109.450, 55.09), (114.190, 54.17), (119.240, 53.08),
    ]
    private let notes: [Int: [Double]]
    let dums, teks, taps: [[Double]]

    init(_ folder: String) {
        let kanun = Recording("\(folder)/kanun.mp3")
        let darbuka = Recording("\(folder)/darbuka.mp3")
        notes = Dictionary(uniqueKeysWithValues: Self.strings.enumerated().map { index, string in
            (88 - index, kanun.hit(near: string.0, 1.5, speed: pow(2, (Double(88 - index) - string.1) / 12), fall: 0.7))
        })
        dums = [2.145, 10.200].map { darbuka.hit(near: $0, 0.6, fall: 0.3) }
        teks = [25.715, 17.475, 1.160].map { darbuka.hit(near: $0, 0.11, fall: 0.06) }
        taps = [1.040, 8.560, 9.545, 9.620, 16.620].map { darbuka.hit(near: $0, 0.055, fall: 0.04) }
    }

    func kanun(_ note: Int, at time: Double, gain: Double, pan: Double = 0, wet: Double = 0.22, in sound: inout Sound) {
        guard let samples = notes[note] else { return }
        sound.add(samples, at: time, gain: gain * (note > 76 ? 0.75 : 1), pan: pan, wet: wet)
    }

    func both(_ note: Int, at time: Double, gain: Double, pan: Double = 0, in sound: inout Sound) {
        kanun(note, at: time, gain: gain, pan: pan, in: &sound)
        kanun(note - 12 >= 53 ? note - 12 : note + 12, at: time + 0.012, gain: gain * 0.55, pan: pan - 0.2, in: &sound)
    }

    func run(_ notes: [Int], at time: Double, step: Double, gain: Double, in sound: inout Sound) {
        for (index, note) in notes.enumerated() {
            kanun(note, at: time + Double(index) * step, gain: gain * (0.7 + 0.3 * Double(index) / Double(notes.count)), pan: -0.3 + 0.6 * Double(index) / Double(notes.count), wet: 0.35, in: &sound)
        }
    }

    func dum(at time: Double, gain: Double, in sound: inout Sound) { sound.add(dums[Int(time * 7) % dums.count], at: time, gain: gain, wet: 0.08) }
    func tek(at time: Double, gain: Double, in sound: inout Sound) { sound.add(teks[Int(time * 7) % teks.count], at: time, gain: gain, pan: 0.2, wet: 0.12) }

    @MainActor func touches(gain: Double, in sound: inout Sound) {
        for index in 1..<8 { sound.add(taps[index % taps.count], at: max(0.02, Typing.keyTime(index + 1)), gain: gain * (0.7 + 0.3 * hash(index)), pan: -0.1 + 0.05 * Double(index), wet: 0.05) }
        sound.add(taps[0], at: Typing.Cue.press, gain: gain * 1.1, pan: -0.3, wet: 0.05)
        sound.add(taps[1], at: Typing.Cue.release, gain: gain * 0.7, pan: -0.3, wet: 0.05)
        sound.add(taps[2], at: Typing.Cue.home + 2.2, gain: gain * 1.1, pan: 0.2, wet: 0.1)
    }
}

extension Typing {
    static func sound(_ name: String, _ folder: String) -> Sound {
        switch name {
        case "kanun": kanun(Players(folder))
        case "oud": oud(Players(folder), Recording("\(folder)/oud.mp3"))
        case "picnic": picnic(Players(folder), Recording("\(folder)/picnic.mp3"))
        default: sound()
        }
    }

    private static func kanun(_ players: Players) -> Sound {
        var sound = Sound(length: length)
        let eighth = Cue.app / 8
        let start = Cue.apps - 4 * Cue.app
        players.touches(gain: 0.13, in: &sound)
        players.both(74, at: 0.04, gain: 0.3, in: &sound)
        players.both(69, at: 1.5, gain: 0.24, in: &sound)
        players.both(68, at: 1.78, gain: 0.26, in: &sound)
        players.run([86, 84, 82, 81, 79, 77, 76, 74, 73], at: Cue.sweep + 0.05, step: 0.062, gain: 0.14, in: &sound)

        let melody: [[Int]] = [
            [62, 0, 69, 0, 65, 0, 69, 0], [62, 0, 69, 0, 65, 0, 64, 0], [69, 0, 69, 70, 69, 67, 65, 67], [69, 0, 67, 65, 64, 65, 62, 0],
            [74, 0, 74, 76, 77, 76, 74, 73], [74, 72, 70, 69, 70, 72, 69, 0], [67, 69, 70, 69, 67, 65, 64, 67], [65, 0, 0, 64, 62, 0, 0, 0],
            [65, 0, 67, 69, 0, 70, 69, 0], [67, 0, 65, 64, 65, 0, 0, 0], [62, 0, 0, 0, 69, 0, 0, 0], [65, 0, 0, 0, 0, 0, 0, 0],
        ]
        let roots = [62, 62, 62, 57, 62, 58, 55, 57, 62, 60, 58, 57]
        for (bar, line) in melody.enumerated() {
            let isFull = (4...6).contains(bar)
            let strength = isFull ? 1.0 : bar < 2 || bar > 8 ? 0.72 : 0.85
            for (index, note) in line.enumerated() where note > 0 {
                let time = start + (Double(bar * 8 + index)) * eighth + 0.012 * (hash(bar * 8 + index) - 0.5)
                guard time < Cue.end - 0.25 else { continue }
                players.both(note, at: time, gain: 0.3 * strength * (index.isMultiple(of: 4) ? 1.1 : 0.88), pan: 0.1, in: &sound)
                if index < 7, line[index + 1] == 0, isFull || bar == 3 { players.kanun(note, at: time + eighth, gain: 0.1 * strength, pan: 0.15, in: &sound) }
            }
            let first = start + Double(bar * 8) * eighth
            if first < Cue.end - 0.5 {
                players.kanun(roots[bar], at: first, gain: 0.2 * strength, pan: -0.25, in: &sound)
                if first + 4 * eighth < Cue.end - 0.4 { players.kanun(roots[bar] >= 60 ? roots[bar] - 5 : roots[bar] + 7, at: first + 4 * eighth, gain: 0.13 * strength, pan: -0.25, in: &sound) }
            }
            guard (1...9).contains(bar) else { continue }
            for (index, isDum) in [(0, true), (1, false), (3, false), (4, true), (6, false)] {
                let time = first + Double(index) * eighth
                guard time < Cue.home - 0.1, bar > 1 || index >= 4 else { continue }
                if isDum { players.dum(at: time, gain: 0.6 * strength, in: &sound) } else { players.tek(at: time, gain: 0.26 * strength, in: &sound) }
            }
            if isFull { for index in [2, 5, 7] { players.tek(at: first + Double(index) * eighth, gain: 0.09, in: &sound) } }
        }
        players.run([62, 64, 65, 67, 69, 70, 73], at: Cue.end - 0.42, step: 0.06, gain: 0.2, in: &sound)
        for (index, note) in [62, 69, 74, 77, 81, 86].enumerated() { players.kanun(note, at: Cue.end + 0.02 + Double(index) * 0.03, gain: 0.26, pan: -0.3 + Double(index) * 0.12, wet: 0.4, in: &sound) }
        players.dum(at: Cue.end + 0.02, gain: 0.34, in: &sound)
        for (index, note) in [69, 70, 69, 65, 62].enumerated() { players.both(note, at: Cue.end + 1.3 + Double(index) * eighth, gain: 0.2 - 0.01 * Double(index), in: &sound) }
        return sound
    }

    private static func oud(_ players: Players, _ oud: Recording) -> Sound {
        var sound = Sound(length: length)
        players.touches(gain: 0.1, in: &sound)
        for channel in 0..<2 {
            let pan = channel == 0 ? -0.5 : 0.5
            sound.add(oud.cut(5.2, 27.35, channel: channel, rise: 0.02, fall: 0.5), at: 0.05, gain: 2.3, pan: pan, wet: 0.16)
            sound.add(oud.cut(52.79, 2.95, channel: channel, rise: 0.02, fall: 0.5), at: Cue.end - 0.1, gain: 1.9, pan: pan, wet: 0.3)
        }
        for bar in -3..<6 {
            let time = Cue.apps + Double(bar) * Cue.app
            guard time < Cue.home - 0.2 else { continue }
            let strength = (0...2).contains(bar) ? 1.0 : 0.7
            players.dum(at: time, gain: 0.42 * strength, in: &sound)
            players.tek(at: time + Cue.app * 0.375, gain: 0.1 * strength, in: &sound)
            players.tek(at: time + Cue.app * 0.75, gain: 0.13 * strength, in: &sound)
            players.kanun(57, at: time, gain: 0.07 * strength, pan: -0.2, in: &sound)
        }
        players.dum(at: Cue.end, gain: 0.22, in: &sound)
        for (index, note) in [57, 64, 69].enumerated() { players.kanun(note, at: Cue.end + 1.9 + Double(index) * 0.09, gain: 0.12, wet: 0.4, in: &sound) }
        return sound
    }

    private static func picnic(_ players: Players, _ song: Recording) -> Sound {
        var sound = Sound(length: length)
        players.touches(gain: 0.09, in: &sound)
        for channel in 0..<2 { sound.add(song.cut(0.38, length, channel: channel, rise: 0.02, fall: 2.2), at: 0, gain: 0.7, pan: channel == 0 ? -1 : 1, wet: 0) }
        return sound
    }
}
