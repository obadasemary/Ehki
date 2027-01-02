import EhkiEngines
import EhkiLibrary
import Foundation

struct RepeatedLines {
    private struct Word {
        var text: [Character]
        var time: Double
    }

    var fewestWords = 4
    var mostDifferent = 0.2
    var leastShared = 0.8
    var longestEcho = 0.6
    var quieterThanLoudest: Float = 25
    var quietest: Float = -60
    var timeError = 0.8
    var timeErrorPerSecond = 0.1

    func remove(from lines: [Meeting.Line], me: some AudioSource, others: some AudioSource) throws -> [Meeting.Line] {
        let theirs = lines.filter { $0.track == .others }
        return try lines.filter { line in
            guard line.track == .me else { return true }
            let near = theirs.filter { $0.start < line.end && $0.end + longestEcho > line.start }
            guard isSame(line, as: near) else { return true }
            return try share(of: line, in: me, under: others) < leastShared
        }
    }

    private func isSame(_ line: Meeting.Line, as others: [Meeting.Line]) -> Bool {
        let mine = words(of: line)
        let theirs = others.flatMap(words)
        guard mine.count >= fewestWords, let match = closest(mine.map(\.text), in: theirs.map(\.text)),
              Double(match.differences) <= mostDifferent * Double(mine.count)
        else { return false }
        let middle = (theirs[match.range.lowerBound].time + theirs[match.range.upperBound - 1].time) / 2
        let longest = others.map { $0.end - $0.start }.max() ?? 0
        return abs((mine[0].time + mine[mine.count - 1].time) / 2 - middle) <= timeError + timeErrorPerSecond * longest
    }

    private func share(of line: Meeting.Line, in me: some AudioSource, under others: some AudioSource) throws -> Double {
        let late = Int(longestEcho * Sound.rate) / SpeechCutter.frame
        let first = Int(line.start * Sound.rate)
        let count = Int((line.end - line.start) * Sound.rate)
        let before = late * SpeechCutter.frame
        let mine = loud(try EchoRemover.samples(of: me, from: first, count: count))
        let theirs = loud(try EchoRemover.samples(of: others, from: first - before, count: count + before))
        let talking = mine.indices.filter { mine[$0] }
        guard !talking.isEmpty else { return 0 }
        return Double(talking.count { theirs[$0...min(theirs.count - 1, $0 + late)].contains(true) }) / Double(talking.count)
    }

    private func loud(_ samples: [Float]) -> [Bool] {
        let levels = stride(from: 0, to: samples.count, by: SpeechCutter.frame).map { start in
            Sound.decibels(Sound.rms(samples[start..<min(samples.count, start + SpeechCutter.frame)]))
        }
        let least = max(quietest, (levels.max() ?? 0) - quieterThanLoudest)
        return levels.map { $0 >= least }
    }

    private func words(of line: Meeting.Line) -> [Word] {
        let found = TextRules.folded(line.text).split { !$0.isLetter && !$0.isNumber }.map(Array.init)
        let letters = Double(found.reduce(0) { $0 + $1.count + 1 })
        var before = 0
        return found.map { word in
            defer { before += word.count + 1 }
            return Word(text: word, time: line.start + (line.end - line.start) * (Double(before) + Double(word.count) / 2) / letters)
        }
    }

    private func closest(_ mine: [[Character]], in theirs: [[Character]]) -> (range: Range<Int>, differences: Int)? {
        var row = (0...theirs.count).map { (differences: 0, start: $0) }
        for (place, word) in mine.enumerated() {
            var next = [(differences: place + 1, start: 0)]
            for (index, other) in theirs.enumerated() {
                let same = (row[index].differences + (Self.isAlike(word, other) ? 0 : 1), row[index].start)
                let extra = (row[index + 1].differences + 1, row[index + 1].start)
                let missing = (next[index].differences + 1, next[index].start)
                next.append([same, extra, missing].min { $0.0 < $1.0 }!)
            }
            row = next
        }
        guard let end = row.indices.min(by: { row[$0].differences < row[$1].differences }), row[end].start < end else { return nil }
        return (row[end].start..<end, row[end].differences)
    }

    private static func isAlike(_ one: [Character], _ two: [Character]) -> Bool {
        if one == two { return true }
        guard min(one.count, two.count) >= 4, !one.contains(where: \.isNumber), !two.contains(where: \.isNumber) else { return false }
        var row = Array(0...two.count)
        for (place, letter) in one.enumerated() {
            var before = row[0]
            row[0] = place + 1
            for (index, other) in two.enumerated() {
                let least = min(row[index + 1] + 1, row[index] + 1, before + (letter == other ? 0 : 1))
                before = row[index + 1]
                row[index + 1] = least
            }
        }
        return row[two.count] <= max(one.count, two.count) / 4
    }
}
