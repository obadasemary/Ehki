import EhkiCore
import Testing

struct BuiltInWordsTests {
    private let all = Cleanup(words: WordList(own: [], builtIn: WordPack.words(in: Set(WordPack.ID.allCases))))

    @Test(arguments: [
        "بستخدم لينكس على الجهاز", "أبديت رأيي في الموضوع", "ابديت رأيي", "الكلود غالي", "كلود مونيه رسام",
        "كتبت بلوج جديد", "وبلوج تاني", "عملت فلوج", "بلوجات وفلوجات كتير", "بلوجز", "ممنوع ولوج الموقع", "ولوجات",
        "التليفون على فلايت مود", "افتح الصورة في بريفيو", "تطبيق بلينك", "بنستخدم فلينك",
        "ركبت السيرفيس", "أيكون هذا صحيحا", "فلو أب سأل ابنه",
        "محتاج سي بي ار بسرعة", "السي بي ار مهم", "راكب بي ار تي", "سافر يو اي اي",
    ])
    func correctTextStaysAsItIs(text: String) {
        #expect(all.clean(text) == text)
    }

    @Test(arguments: [
        ("ضيفها للوج", "ضيفها لـ log"), ("بص في اللوجز واللوج", "بص في الـ logs والـ log"), ("ابعت لوج", "ابعت log"),
        ("دوس على اللينك", "دوس على الـ link"), ("ابعته للينك ده", "ابعته لـ link ده"), ("لايت مود أحسن", "light mode أحسن"),
        ("في بي ار جديد", "في PR جديد"), ("البي ار دي", "الـ PR دي"), ("محتاج ريفيو", "محتاج review"), ("الريفيو خلص", "الـ review خلص"),
        ("اعمل ريبيز للبرانش على main", "اعمل rebase للـ branch على main"), ("صلحت الباج", "صلحت الـ bug"),
        ("السكرين دي", "الـ screen دي"), ("ابعت سكرين شوت", "ابعت screenshot"),
        ("زي باراجراف مثلا أو بيت رايز أو وات ايفر", "زي paragraph مثلا أو Bitrise أو whatever"),
        ("دوس على زرار أوبشن", "دوس على زرار option"), ("مش لاقي الابليكيشن", "مش لاقي الـ application"),
        ("اكتب في تي ثري كود أو في كلود كود أو كودكس", "اكتب في T3 Code أو في Claude Code أو Codex"), ("ظاهر في الهستوري", "ظاهر في الـ history"),
        ("غير اليو اي", "غير الـ UI"), ("سألت claude عن api", "سألت Claude عن API"),
    ])
    func whatIsClearlyEnglishIsStillWritten(heard: String, written: String) {
        #expect(all.clean(heard) == written)
    }

    @Test func ownWordsAreNotHeldBack() {
        let own = [Word(written: "blog", heard: ["بلوج"]), Word(written: "log", heard: ["لوج"]), Word(written: "CPR", heard: ["سي بي ار"])]
        let cleanup = Cleanup(words: WordList(own: own, builtIn: WordPack.words(in: [.developer])))
        #expect(cleanup.clean("كتبت بلوج") == "كتبت blog")
        #expect(cleanup.clean("عملت فلوج") == "عملت فـ log")
        #expect(cleanup.clean("السي بي ار") == "الـ CPR")
    }
}
