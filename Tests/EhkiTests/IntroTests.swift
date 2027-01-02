@testable import Ehki
import EhkiCore
import Foundation
import SwiftUI
import Testing

@MainActor
struct IntroTests {
    private nonisolated static let resources = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Resources")
    private static let keys = IntroKeys(SpeakingKeys.standard)

    private static func table(_ language: String) throws -> [String: String] {
        let data = try Data(contentsOf: resources.appending(path: "\(language).lproj/Intro.strings"))
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String])
    }

    private static func blanks(_ text: String) -> Int { text.components(separatedBy: "%@").count }

    private static func stage(_ scene: IntroScene, isRightToLeft: Bool) -> IntroStage {
        IntroStage(scene: scene, keys: keys, texts: IntroTexts { $0 }, isRightToLeft: isRightToLeft, theme: .named(.nabra), scheme: .light)
    }

    @Test(arguments: try! FileManager.default.contentsOfDirectory(atPath: resources.path).filter { $0.hasSuffix(".lproj") })
    func everyIntroTextIsWritten(folder: String) throws {
        let table = try Self.table(String(folder.dropLast(6)))
        #expect(Set(table.keys) == Set(try Self.table("en").keys))
        #expect(table.values.allSatisfy { !$0.isEmpty })
        for (key, value) in table { #expect(Self.blanks(key) == Self.blanks(value), "\(key)") }
        var asked: Set<String> = ["Notes", "Messages", "Skip", "Back", "Next"]
        let texts = IntroTexts { key in
            asked.insert(key)
            return table[key] ?? ""
        }
        for scene in IntroScene.allCases {
            for style in HoldKey.Style.allCases {
                #expect(!texts.title(scene, style: style).isEmpty)
                #expect(texts.steps(scene, style: style, keys: "KEY").allSatisfy { !$0.isEmpty && !$0.contains("%@") })
            }
            #expect(texts.picture(scene, story: "STORY").contains("STORY"))
            _ = texts.detail(scene)
        }
        #expect(asked == Set(table.keys))
    }

    @Test func allNineLanguagesHaveTheIntro() throws {
        let folders = try FileManager.default.contentsOfDirectory(atPath: Self.resources.path).filter { $0.hasSuffix(".lproj") }
        #expect(folders.count == 9)
    }

    @Test func theIntroShowsTheChosenKeysAndHowTheyWork() {
        let texts = IntroTexts { $0 }
        let press = IntroKeys([SpeakingKeys([.leftControl], key: 49, style: .press), SpeakingKeys([.rightCommand], style: .hold)])
        #expect(press.title.contains("Space"))
        #expect(!press.title.contains("Command"))
        #expect(texts.title(.keys, style: press.style) == "Press, speak, press again.")
        #expect(texts.steps(.keys, style: press.style, keys: press.title)[0].contains("Space"))
        #expect(Self.keys.style == .hold)
        #expect(IntroKeys([]).title.contains("Option"))
    }

    @Test func englishWordsInTheStoryAreOnesEhkiWritesFromTheStart() {
        let words = Set(WordPack.all.filter(\.startsOn).flatMap(\.words).map(\.written))
        let english = IntroStory.mixed.split(separator: " ").map { $0.trimmingCharacters(in: .punctuationCharacters) }
            .filter { $0.contains { $0.isASCII && $0.isLetter } }
        #expect(english == ["file"])
        #expect(english.allSatisfy(words.contains))
    }

    @Test(arguments: IntroScene.allCases)
    func stepsLightUpInOrderAndTheStillPictureShowsTheEnd(scene: IntroScene) {
        let count = IntroTexts { $0 }.steps(scene, style: .hold, keys: "").count
        let seen = stride(from: 0, to: scene.length, by: 0.05).compactMap(scene.step)
        #expect(seen == seen.sorted())
        #expect(Set(seen).count == count)
        #expect(scene.still < scene.length)
        if count > 0 { #expect(scene.step(at: scene.still) == count - 1) }
        #expect(abs(scene.playTime.truncatingRemainder(dividingBy: scene.length) - scene.still) < 0.0001)
    }

    @Test func theClockStopsWhileHiddenAndStartsAgainFromThere() {
        let clock = IntroClock()
        #expect(clock.time(at: .now + 5) == 0)
        clock.run(true)
        #expect(clock.time(at: .now + 5) > 4.9)
        clock.run(false)
        let held = clock.time(at: .now)
        #expect(clock.time(at: .now + 60) == held)
        clock.run(true)
        #expect(clock.time(at: .now + 2) < 3)
        clock.restart()
        #expect(clock.time(at: .now) < 1)
    }

    @Test func sentencesAreLaidOutFromTheirOwnSide() {
        let mixed = IntroSentence(IntroStory.mixed, size: 50)
        let english = IntroSentence(IntroStory.text(.cursor, isArabic: false), size: 50)
        #expect(mixed.isRightToLeft && !english.isRightToLeft)
        #expect(mixed.words.map(\.x) == mixed.words.map(\.x).sorted(by: >))
        #expect(english.words.map(\.x) == english.words.map(\.x).sorted())
        #expect(mixed.words.filter(\.isLatin).count == 1)
        #expect(mixed.end(from: .zero).x < 0 && english.end(from: .zero).x > 0)
        #expect((mixed.words + english.words).allSatisfy { !$0.path.isEmpty && $0.width > 0 })
        #expect(IntroSentence(IntroStory.mixed, size: 50, fitting: 200).width < 210)
    }

    @Test func everyMovementStartsAndEndsAtRest() {
        #expect(QandeelMovement.all.count == 6)
        for movement in QandeelMovement.all {
            for time in [0, movement.length] {
                var pose = movement.pose(at: time)
                pose[.spin] = pose[.spin].remainder(dividingBy: 2 * .pi)
                #expect(QandeelPose.Channel.allCases.allSatisfy { abs(pose[$0]) < 0.001 })
            }
            #expect(movement.pose(at: movement.length / 2) != QandeelPose())
        }
    }

    @Test func hearingAndUnsureLookDifferentFromTheStart() {
        for time in [0.3, 0.5, 0.7, 0.9] {
            let (hearing, unsure) = (QandeelMovement.hearing.pose(at: time), QandeelMovement.unsure.pose(at: time))
            #expect(abs(hearing[.tilt] - unsure[.tilt]) + abs(hearing[.rightArm] - unsure[.rightArm]) > 0.7)
        }
    }

    @Test func asleepQandeelIsTheMarkAndSmallQandeelTooIsTheMark() {
        func qandeel(_ radius: Double, wake: Double = 1, scale: Double = 1) -> Qandeel {
            Qandeel(radius: radius, time: 0, wake: wake, sharpness: scale) { _ in QandeelPose() }
        }
        let box = qandeel(44, wake: 0).bell.loop(0).cgPath.boundingBoxOfPath
        let loop = MarkShape.loop(0)
        let angle = loop.degrees * .pi / 180
        #expect(abs(box.width / 2 - hypot(loop.rx * cos(angle), loop.ry * sin(angle))) < 0.5)
        #expect(qandeel(18).isMark && !qandeel(20).isMark)
        #expect(qandeel(30, scale: 0.5).isMark)
    }

    @Test(arguments: IntroScene.allCases, [true, false])
    func qandeelKeepsClearOfTheWrittenWords(scene: IntroScene, isRightToLeft: Bool) {
        let stage = Self.stage(scene, isRightToLeft: isRightToLeft)
        for time in stride(from: 0.5, to: scene.length, by: 0.1) {
            let words = stage.wordsBox(at: time)
            guard !words.isNull else { continue }
            let arms = stage.qandeel(time, 1).braids.boundingRect
            #expect(!arms.intersects(words), "\(scene) at \(time): \(arms.maxY) \(words.minY)")
        }
    }

    @Test(arguments: ThemeName.allCases, [ColorScheme.light, .dark])
    func storyIsReadableInEveryTheme(name: ThemeName, scheme: ColorScheme) {
        let colors = Theme.named(name).colors(scheme)
        let texts = [
            (colors.ink, colors.card), (colors.dim, colors.card), (colors.ink, colors.wash), (colors.ink, colors.page), (colors.dim, colors.page),
            (colors.good, colors.card),
        ]
        for (text, back) in texts { #expect(Self.contrast(text, back) >= 4.5, "\(String(text, radix: 16)) on \(String(back, radix: 16))") }
        for mark in [colors.english, colors.arabic, colors.blend, colors.voice, colors.accent] {
            #expect(Self.contrast(mark, colors.card) >= 3, "\(String(mark, radix: 16)) on card")
        }
    }

    private static func contrast(_ first: Int, _ second: Int) -> Double {
        func light(_ hex: Int) -> Double {
            zip([16, 8, 0], [0.2126, 0.7152, 0.0722]).reduce(0) { sum, part in
                let value = Double(hex >> part.0 & 0xFF) / 255
                return sum + part.1 * (value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4))
            }
        }
        let pair = [light(first), light(second)].sorted()
        return (pair[1] + 0.05) / (pair[0] + 0.05)
    }
}
