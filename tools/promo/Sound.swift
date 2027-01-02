import Foundation

struct Sound {
    static let rate = 48000.0

    private var left, right: [Float]
    private var wetLeft, wetRight: [Float]
    private var seed: UInt64 = 7

    init(length: Double) {
        let count = Int(length * Self.rate)
        (left, right, wetLeft, wetRight) = (.init(repeating: 0, count: count), .init(repeating: 0, count: count), .init(repeating: 0, count: count), .init(repeating: 0, count: count))
    }

    private mutating func noise() -> Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double(Int32(truncatingIfNeeded: seed >> 32)) / Double(Int32.max)
    }

    mutating func add(_ samples: [Double], at time: Double, gain: Double, pan: Double = 0, wet: Double = 0.15) {
        let first = Int(time * Self.rate)
        let (toLeft, toRight) = (cos((pan + 1) * .pi / 4), sin((pan + 1) * .pi / 4))
        for (index, sample) in samples.enumerated() where first + index >= 0 && first + index < left.count {
            let value = sample * gain
            left[first + index] += Float(value * toLeft)
            right[first + index] += Float(value * toRight)
            wetLeft[first + index] += Float(value * toLeft * wet)
            wetRight[first + index] += Float(value * toRight * wet)
        }
    }

    static func pitch(_ note: Int) -> Double { 440 * pow(2, Double(note - 69) / 12) }

    mutating func pluck(_ note: Int, at time: Double, long: Double = 1.6, gain: Double = 0.3, bright: Double = 0.5, pan: Double = 0, wet: Double = 0.2) {
        let period = Self.rate / Self.pitch(note)
        let size = Int(period)
        let part = period - Double(size)
        var string = (0..<size + 1).map { _ in noise() }
        for _ in 0..<Int((1 - bright) * 6) { for index in 1..<string.count { string[index] = 0.5 * (string[index] + string[index - 1]) } }
        let middle = string.reduce(0, +) / Double(string.count)
        let most = string.reduce(0.001) { max($0, abs($1 - middle)) }
        for index in string.indices { string[index] = (string[index] - middle) / most }
        let fade = pow(0.001, 1 / (long * Self.pitch(note)))
        var (place, before, slow) = (0, 0.0, 0.0)
        let samples = (0..<Int(long * Self.rate)).map { index -> Double in
            let next = (place + 1) % string.count
            let now = string[place] * (1 - part) + string[next] * part
            string[place] = fade * (0.5 * now + 0.5 * before)
            before = now
            place = next
            slow += 0.35 * (now - slow)
            return (now * 0.45 + slow * 0.55) * min(1, Double(index) / 40) * min(1, (long - Double(index) / Self.rate) * 20)
        }
        add(samples, at: time, gain: gain, pan: pan, wet: wet)
    }

    mutating func tone(_ hertz: Double, to other: Double? = nil, at time: Double, long: Double, gain: Double, rise: Double = 0.004, second: Double = 0.2, pan: Double = 0, wet: Double = 0.2) {
        var phase = 0.0
        let samples = (0..<Int(long * Self.rate)).map { index -> Double in
            let part = Double(index) / (long * Self.rate)
            phase += 2 * .pi * (hertz + ((other ?? hertz) - hertz) * (1 - pow(1 - part, 3))) / Self.rate
            let seconds = Double(index) / Self.rate
            return (sin(phase) + second * sin(phase * 2.01) + second * 0.3 * sin(phase * 3.98)) * min(1, seconds / rise) * pow(1 - part, 2.2)
        }
        add(samples, at: time, gain: gain, pan: pan, wet: wet)
    }

    mutating func hiss(at time: Double, long: Double, from: Double, to: Double, width: Double, gain: Double, swells: Bool = false, pan: Double = 0, wet: Double = 0.1) {
        var (low, band) = (0.0, 0.0)
        let samples = (0..<Int(long * Self.rate)).map { index -> Double in
            let part = Double(index) / (long * Self.rate)
            let turn = 2 * sin(.pi * (from + (to - from) * part) / Self.rate)
            low += turn * band
            band += turn * (noise() - low - width * band)
            return band * (swells ? pow(sin(.pi * part), 2) : pow(1 - part, 3) * min(1, Double(index) / 30))
        }
        add(samples, at: time, gain: gain, pan: pan, wet: wet)
    }

    mutating func key(at time: Double, deep: Bool = false, gain: Double = 1) {
        hiss(at: time, long: 0.028, from: deep ? 1700 : 3100, to: 1500, width: 0.5, gain: 0.34 * gain)
        tone(deep ? 130 : 210, to: deep ? 90 : 150, at: time, long: 0.07, gain: 0.3 * gain, second: 0.3, wet: 0.08)
    }

    mutating func dum(at time: Double, gain: Double = 1) {
        tone(130, to: 62, at: time, long: 0.34, gain: 0.34 * gain, second: 0.08, wet: 0.12)
        hiss(at: time, long: 0.02, from: 900, to: 500, width: 0.8, gain: 0.12 * gain)
    }

    mutating func tek(at time: Double, gain: Double = 1, pan: Double = 0.2) {
        hiss(at: time, long: 0.07, from: 3400, to: 2600, width: 0.35, gain: 0.15 * gain, pan: pan, wet: 0.25)
        tone(620, to: 540, at: time, long: 0.05, gain: 0.08 * gain, pan: pan)
    }

    mutating func pad(_ notes: [Int], at time: Double, long: Double, gain: Double) {
        for (index, note) in notes.enumerated() {
            let hertz = Self.pitch(note)
            let pan = Double(index) / Double(max(1, notes.count - 1)) - 0.5
            let samples = (0..<Int(long * Self.rate)).map { step -> Double in
                let seconds = Double(step) / Self.rate
                let shape = min(1, seconds / 0.5) * min(1, (long - seconds) / 0.7)
                return (sin(2 * .pi * hertz * seconds) + sin(2 * .pi * hertz * 1.004 * seconds) + 0.3 * sin(4 * .pi * hertz * seconds)) * shape
            }
            add(samples, at: time, gain: gain, pan: pan, wet: 0.4)
        }
    }

    mutating func strum(at time: Double, notes: [Int], gain: Double, pan: Double = 0, step: Double = 0.028) {
        for (index, note) in notes.enumerated() { pluck(note, at: time + Double(index) * step, long: 0.7, gain: gain, bright: 0.75, pan: pan, wet: 0.35) }
    }

    mutating func speak(at start: Double, pan: Double, notes: [Int]) {
        for (index, bar) in Kit.Voice.bars.enumerated() {
            let hertz = Self.pitch(notes[index % notes.count])
            tone(hertz, to: hertz * (index.isMultiple(of: 3) ? 1.06 : 0.95), at: start + 0.5 + bar.time, long: 0.17, gain: 0.011 * bar.tall, rise: 0.02, second: 0.5, pan: pan, wet: 0.3)
        }
    }

    mutating func lock(at time: Double) {
        hiss(at: time, long: 0.03, from: 4200, to: 3200, width: 0.25, gain: 0.3)
        tone(1150, to: 1080, at: time + 0.07, long: 0.12, gain: 0.12, second: 0.5)
        hiss(at: time + 0.07, long: 0.05, from: 2600, to: 1800, width: 0.3, gain: 0.4)
        tone(170, to: 120, at: time + 0.07, long: 0.1, gain: 0.3)
    }

    func write(to path: String) {
        var (leftOut, rightOut) = (left, right)
        for (wet, offset, isLeft) in [(wetLeft, 0, true), (wetRight, 23, false)] {
            var sum = [Float](repeating: 0, count: wet.count)
            for delay in [1687, 1931, 2053, 2251].map({ $0 + offset }) {
                var line = [Float](repeating: 0, count: delay)
                var soft: Float = 0
                for index in wet.indices {
                    let out = line[index % delay]
                    soft += 0.45 * (out - soft)
                    line[index % delay] = wet[index] + soft * 0.8
                    sum[index] += out * 0.35
                }
            }
            for delay in [347, 113] {
                var line = [Float](repeating: 0, count: delay)
                for index in sum.indices {
                    let held = line[index % delay]
                    let value = sum[index] + held * 0.6
                    line[index % delay] = value
                    sum[index] = held - 0.6 * value
                }
            }
            for index in sum.indices { if isLeft { leftOut[index] += sum[index] } else { rightOut[index] += sum[index] } }
        }
        let most = zip(leftOut, rightOut).reduce(Float(0.001)) { max($0, abs($1.0), abs($1.1)) }
        let count = leftOut.count
        var data = Data()
        func add<T>(_ value: T) { withUnsafeBytes(of: value) { data.append(contentsOf: $0) } }
        data.append("RIFF".data(using: .ascii)!); add(UInt32(36 + count * 8)); data.append("WAVEfmt ".data(using: .ascii)!)
        add(UInt32(16)); add(UInt16(3)); add(UInt16(2)); add(UInt32(48000)); add(UInt32(384000)); add(UInt16(8)); add(UInt16(32))
        data.append("data".data(using: .ascii)!); add(UInt32(count * 8))
        let tail = 0.6 * Float(Self.rate)
        for index in 0..<count {
            let fade = min(1, Float(count - index) / tail) / most * 0.9
            add(leftOut[index] * fade); add(rightOut[index] * fade)
        }
        try! data.write(to: URL(filePath: path))
    }
}

extension Typing {
    static func sound() -> Sound {
        var sound = Sound(length: length)
        for index in 0..<8 where index >= 1 { sound.key(at: max(0.02, keyTime(index + 1)), gain: 0.45 + 0.15 * hash(index)) }
        sound.pluck(50, at: 0.05, long: 2.4, gain: 0.24)
        sound.pluck(57, at: 1.5, long: 1.4, gain: 0.16)
        sound.pluck(56, at: 1.78, long: 1.6, gain: 0.18)
        sound.hiss(at: Cue.sweep - 0.12, long: 0.75, from: 500, to: 2400, width: 0.6, gain: 0.3, swells: true, pan: -0.2)
        for index in 0..<7 { sound.pluck(86 - index * 3, at: Cue.sweep + 0.12 + Double(index) * 0.055, long: 0.35, gain: 0.12, bright: 0.8, pan: 0.4 - Double(index) * 0.13) }

        let beat = Cue.app / 4
        let chords: [[Int]] = [[50, 57, 62, 65, 69], [46, 53, 58, 62, 65], [53, 60, 65, 69, 72], [48, 55, 60, 64, 67]]
        let pattern = [0, 2, 3, 2, 4, 2, 3, 1]
        for bar in 0..<12 {
            let start = Cue.apps + Double(bar - 4) * Cue.app
            let chord = chords[bar % 4]
            let isFull = (4...6).contains(bar)
            for eighth in 0..<8 {
                let time = start + Double(eighth) * beat / 2
                guard time < Cue.end - 0.1 else { continue }
                let soft = bar < 2 || (7...8).contains(bar) || time > Cue.home
                if soft, !eighth.isMultiple(of: 2), bar != 8 { continue }
                sound.pluck(chord[pattern[eighth]] + (eighth == 0 ? 0 : 12), at: time, long: 1.3, gain: (soft ? 0.12 : 0.16) * (eighth == 0 ? 1.5 : 1), bright: 0.45, pan: eighth.isMultiple(of: 2) ? -0.25 : 0.25)
            }
            if start < Cue.home { sound.pad(chord.dropFirst().map { $0 }, at: start, long: Cue.app + 0.4, gain: isFull ? 0.006 : 0.008) }
            guard (2...9).contains(bar) else { continue }
            let strength = isFull ? 1 : 0.55
            for (eighth, isDum) in [(0, true), (1, false), (3, false), (4, true), (6, false)] {
                let time = start + Double(eighth) * beat / 2
                guard time < Cue.home - 0.1, bar > 2 || eighth >= 4 else { continue }
                if isDum { sound.dum(at: time, gain: strength) } else { sound.tek(at: time, gain: strength) }
            }
            if isFull { for eighth in [2, 5, 7] { sound.tek(at: start + Double(eighth) * beat / 2, gain: 0.3, pan: -0.3) } }
        }
        sound.pad([50, 57, 62, 65], at: Cue.home, long: Cue.end - Cue.home + 0.3, gain: 0.012)

        sound.key(at: Cue.press, deep: true, gain: 1.2)
        sound.key(at: Cue.release, deep: true, gain: 0.7)
        sound.speak(at: Cue.voice, pan: 0.45, notes: [62, 65, 64, 69, 67, 65])
        for index in 0..<5 { sound.strum(at: 7.3 + Double(index) * 0.27, notes: [74, 77, 81, 86], gain: 0.07, pan: 0.5 - Double(index) * 0.25) }
        sound.tone(Sound.pitch(86), at: 9.5, long: 0.9, gain: 0.07)
        sound.tone(Sound.pitch(81), at: 9.38, long: 0.7, gain: 0.05)
        for index in 0..<3 {
            let start = Cue.apps + Double(index) * Cue.app
            sound.hiss(at: start - 0.1, long: 0.45, from: 700, to: 1500, width: 0.7, gain: 0.2, swells: true)
            sound.key(at: start + 0.05, deep: true, gain: 0.8)
            sound.strum(at: start + 0.62, notes: [74, 77, 81, 84, 86], gain: 0.07, pan: 0.2, step: 0.06)
        }
        sound.hiss(at: Cue.english - 0.1, long: 0.5, from: 1500, to: 600, width: 0.7, gain: 0.2, swells: true)
        sound.speak(at: Cue.english + 0.35, pan: -0.2, notes: [60, 65, 67, 69, 65, 64])
        for index in 0..<4 { sound.strum(at: Cue.english + 2.75 + Double(index) * 0.25, notes: [72, 76, 79, 84], gain: 0.07, pan: -0.4 + Double(index) * 0.25) }
        for index in 0..<3 { sound.strum(at: Cue.home + 0.75 + Double(index) * 0.2, notes: [74, 77, 81], gain: 0.06) }
        sound.lock(at: Cue.home + 2.2)
        for (index, note) in [50, 57, 62, 66, 69, 74, 78, 81].enumerated() {
            sound.pluck(note, at: Cue.end + 0.1 + Double(index) * 0.065, long: 3.6, gain: 0.2, bright: 0.55, pan: -0.4 + Double(index) * 0.11, wet: 0.4)
        }
        sound.dum(at: Cue.end + 0.1, gain: 0.9)
        sound.pad([50, 57, 62, 66], at: Cue.end, long: 4, gain: 0.013)
        return sound
    }
}
