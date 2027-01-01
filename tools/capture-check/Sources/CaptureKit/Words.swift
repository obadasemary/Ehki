import Foundation

public protocol Listening: Sendable {
    func hear(_ samples: [Float]) async throws -> String
}

public enum Words {
    public static let sentences = [
        "البيلد بتاع بيترايز وقع، ابعتلي لينك اللوج على سلاك.",
        "ماتعملش ميرج للبي آر دلوقتي، استنى لما التيستات تعدي.",
        "خلينا نأجل الميتنج لبكرة عشان التيم يلحق يراجع.",
        "أنا رايح السوق بكرة الصبح أجيب خضار وفاكهة.",
        "مش أنا اللي مسحت الفايل، هو اللي مسحه.",
        "عايزك تعمل ريفاكتور للكود، وتحط النتورك في سيرفس لوحدها.",
        "الزرار مش شغال لما اليوزر يكون مش عامل لوجين.",
        "ابعت لأحمد إن الريليز هتتأخر يومين، بس ماتقولوش السبب.",
        "السكرين دي مش زي الديزاين، البادينج أكبر من اللازم.",
        "لأ استنى، مش يوم الحد، يوم التلات، خليها يوم التلات.",
    ]

    public static func split(_ text: String) -> [String] {
        let swaps: [Character: Character] = ["أ": "ا", "إ": "ا", "آ": "ا", "ٱ": "ا", "ة": "ه", "ى": "ي", "ؤ": "و", "ئ": "ي"]
        let plain = text.unicodeScalars.filter { !(0x064B...0x0652).contains($0.value) && $0.value != 0x0640 && $0.value != 0x0670 }
        return String(String.UnicodeScalarView(plain)).lowercased().map { swaps[$0] ?? $0 }
            .split { !$0.isLetter && !$0.isNumber }.map { String($0) }
    }

    public static func hits(_ heard: String, in wanted: String) -> Int {
        let heard = split(heard)
        let wanted = split(wanted)
        var row = [Int](repeating: 0, count: heard.count + 1)
        for word in wanted {
            var corner = 0
            for index in heard.indices {
                let above = row[index + 1]
                row[index + 1] = heard[index] == word ? corner + 1 : max(above, row[index])
                corner = above
            }
        }
        return row[heard.count]
    }
}
