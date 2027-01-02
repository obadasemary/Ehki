#!/usr/bin/python3
import json
import sys

SOURCE = "https://github.com/obadasemary/Ehki"
TEXTS = {
    "en-US": ("Ehki - احكي", "Arabic and English dictation", "dictation,voice,keyboard,arabic,egyptian,speech to text,transcribe,offline,private,typing,masri", """Speak, and Ehki writes: Egyptian Arabic, English, or both in the same sentence.

SPEAK FROM THE KEYBOARD
Add the Ehki keyboard, tap Speak in the app you are using, and the text lands where you are writing. It also types Arabic and English letters.

YOUR VOICE STAYS WITH YOU
Listening happens on your iPhone or iPad, even offline. No Ehki account, no ads, no tracking, and no server of ours.

IT LEARNS YOUR WORDS
• Fix a word once, and it is written right next time.
• Ready lists for programming, work and design write common English terms in English letters.

AND MORE
• A history you can search, or turn off.
• Numbers: the time you saved and the words you wrote, counted on your device.
• Five themes, each light and dark.
• If you want, your words, settings and history in your own iCloud, on all your devices.

WHY FULL ACCESS?
iPhone and iPad do not let a keyboard use the microphone without it. Ehki's keyboard never uses the internet and does not save what you type with your fingers.

GOOD TO KNOW
This is a first version, and it can mishear. English words that are not in your lists may come out in Arabic letters.

Ehki is free and open source:"""),
    "ar-SA": ("Ehki - احكي", "إملاء صوتي بالمصري والإنجليزي", "املاء,صوت,كيبورد,عربي,مصري,كتابة بالصوت,تفريغ,تحويل الصوت لنص,بدون انترنت,خصوصية", """اتكلم، واحكي يكتب: بالمصري، أو بالإنجليزي، أو الاتنين في نفس الجملة.

اتكلم من الكيبورد
ضيف كيبورد احكي، ودوس «اتكلم» في التطبيق اللي فاتحه، والكلام ينزل مكان ما بتكتب. وكمان بتكتب بيه حروف عربي وإنجليزي.

صوتك بيفضل معاك
السمع بيحصل على الـ iPhone أو الـ iPad نفسه، حتى من غير إنترنت. من غير حساب في احكي، ولا إعلانات، ولا تتبع، ولا سيرفر بتاعنا.

بيتعلم كلماتك
• صلّح الكلمة مرة، وهتتكتب صح بعد كده.
• قوايم جاهزة للبرمجة والشغل والتصميم بتكتب الكلمات الإنجليزي المشهورة بحروف إنجليزي.

وكمان
• سجل تقدر تدور فيه، أو تقفله.
• الأرقام: الوقت اللي وفرته والكلمات اللي كتبتها، محسوبة على جهازك.
• خمس أشكال، كل واحد فاتح وغامق.
• لو حابب، كلماتك وإعداداتك وسجلك في الـ iCloud بتاعك، على كل أجهزتك.

ليه «السماح بالوصول الكامل»؟
الآيفون والآيباد مش بيسمحوا لأي كيبورد يستخدم الميكروفون من غيره. كيبورد احكي عمره ما بيستخدم الإنترنت، ومش بيحفظ اللي بتكتبه بإيدك.

مهم تعرف
دي أول نسخة، وممكن تسمع غلط. الكلمات الإنجليزي اللي مش في قوايمك ممكن تتكتب بحروف عربي.

احكي مجاني ومفتوح المصدر:"""),
    "de-DE": ("Ehki - احكي", "Diktat: Arabisch und Englisch", "diktat,diktieren,sprache,tastatur,arabisch,ägyptisch,spracherkennung,transkription,offline,privat", """Sprich, und Ehki schreibt: ägyptisches Arabisch, Englisch oder beides im selben Satz.

SPRICH ÜBER DIE TASTATUR
Füge die Ehki-Tastatur hinzu, tippe in der geöffneten App auf die Sprechtaste, und der Text erscheint dort, wo du schreibst. Arabische und englische Buchstaben kannst du damit auch tippen.

DEINE STIMME BLEIBT BEI DIR
Die Erkennung läuft auf deinem iPhone oder iPad, auch offline. Kein Ehki-Konto, keine Werbung, kein Tracking und kein Server von uns.

ES LERNT DEINE WÖRTER
• Korrigiere ein Wort einmal, und es wird beim nächsten Mal richtig geschrieben.
• Fertige Listen für Programmieren, Arbeit und Design schreiben gängige englische Begriffe in lateinischen Buchstaben.

UND MEHR
• Ein Verlauf, den du durchsuchen oder abschalten kannst.
• Zahlen: gesparte Zeit und geschriebene Wörter, auf deinem Gerät gezählt.
• Fünf Designs, jeweils hell und dunkel.
• Auf Wunsch Wörter, Einstellungen und Verlauf in deiner eigenen iCloud, auf allen deinen Geräten.

WARUM VOLLER ZUGRIFF?
Ohne ihn darf eine Tastatur auf iPhone und iPad das Mikrofon nicht nutzen. Die Ehki-Tastatur nutzt nie das Internet und speichert nicht, was du mit den Fingern tippst.

GUT ZU WISSEN
Dies ist eine erste Version, und sie kann sich verhören. Gesprochen werden können Arabisch und Englisch. Englische Wörter, die nicht in deinen Listen stehen, können in arabischen Buchstaben erscheinen.

Ehki ist kostenlos und quelloffen:"""),
    "es-ES": ("Ehki - احكي", "Dictado en árabe e inglés", "dictado,voz,teclado,árabe,egipcio,voz a texto,transcribir,sin conexión,privado,escribir", """Habla y Ehki escribe: árabe egipcio, inglés o los dos en la misma frase.

HABLA DESDE EL TECLADO
Añade el teclado de Ehki, toca el botón de hablar en la app que estés usando y el texto aparece donde escribes. También sirve para teclear letras árabes e inglesas.

TU VOZ SE QUEDA CONTIGO
La escucha ocurre en tu iPhone o iPad, incluso sin conexión. Sin cuenta de Ehki, sin anuncios, sin rastreo y sin servidores nuestros.

APRENDE TUS PALABRAS
• Corrige una palabra una vez y la próxima se escribirá bien.
• Listas preparadas de programación, trabajo y diseño escriben los términos ingleses habituales en letras latinas.

Y ADEMÁS
• Un historial que puedes consultar o desactivar.
• Números: el tiempo ahorrado y las palabras escritas, contados en tu dispositivo.
• Cinco temas, cada uno claro y oscuro.
• Si quieres, tus palabras, ajustes e historial en tu propio iCloud, en todos tus dispositivos.

¿POR QUÉ ACCESO TOTAL?
El iPhone y el iPad no permiten que un teclado use el micrófono sin él. El teclado de Ehki nunca usa internet y no guarda lo que tecleas con los dedos.

CONVIENE SABER
Es una primera versión y puede entender mal. Escucha árabe e inglés. Las palabras inglesas que no estén en tus listas pueden salir en letras árabes.

Ehki es gratis y de código abierto:"""),
    "fr-FR": ("Ehki - احكي", "Dictée en arabe et en anglais", "dictée,voix,clavier,arabe,égyptien,transcription,hors ligne,privé,parler,écrire", """Parlez, Ehki écrit : arabe égyptien, anglais, ou les deux dans la même phrase.

PARLEZ DEPUIS LE CLAVIER
Ajoutez le clavier Ehki, touchez le bouton pour parler dans l’app ouverte, et le texte arrive là où vous écrivez. Il permet aussi de taper des lettres arabes et anglaises.

VOTRE VOIX RESTE CHEZ VOUS
L’écoute se fait sur votre iPhone ou iPad, même hors ligne. Pas de compte Ehki, pas de publicité, pas de suivi et aucun serveur à nous.

IL APPREND VOS MOTS
• Corrigez un mot une fois, il sera bien écrit la prochaine fois.
• Des listes prêtes pour la programmation, le travail et le design écrivent les termes anglais courants en lettres latines.

ET AUSSI
• Un historique à consulter, ou à désactiver.
• Des chiffres : le temps gagné et les mots écrits, comptés sur votre appareil.
• Cinq thèmes, chacun clair et sombre.
• Si vous le voulez, vos mots, réglages et historique dans votre propre iCloud, sur tous vos appareils.

POURQUOI L’ACCÈS COMPLET ?
Sans lui, l’iPhone et l’iPad ne laissent pas un clavier utiliser le micro. Le clavier Ehki n’utilise jamais internet et n’enregistre pas ce que vous tapez avec les doigts.

BON À SAVOIR
C’est une première version, qui peut mal entendre. Elle écoute l’arabe et l’anglais. Les mots anglais absents de vos listes peuvent sortir en lettres arabes.

Ehki est gratuit et open source :"""),
    "ja": ("Ehki - احكي", "アラビア語と英語の音声入力", "音声入力,ディクテーション,キーボード,アラビア語,エジプト,英語,文字起こし,オフライン,プライバシー", """話すだけで、Ehkiが書きます。エジプトのアラビア語、英語、または同じ文の中で両方。

キーボードから話す
Ehkiキーボードを追加し、使っているアプリで話すボタンをタップすると、入力中の場所に文字が入ります。アラビア文字と英字のキー入力もできます。

声はあなたの手元に
聞き取りはiPhoneやiPadの中で行われ、オフラインでも動きます。Ehkiのアカウント、広告、追跡、当方のサーバーはありません。

あなたの言葉を覚える
• 単語を一度直せば、次から正しく書きます。
• プログラミング、仕事、デザインの単語リストが、よく使う英語の用語を英字で書きます。

そのほか
• 検索できる履歴。オフにもできます。
• 節約した時間と書いた語数を、デバイス上で集計。
• 5つのテーマ、それぞれライトとダーク。
• 希望すれば、単語、設定、履歴を自分のiCloudに保存し、すべてのデバイスで使えます。

なぜフルアクセスが必要？
iPhoneとiPadでは、これがないとキーボードがマイクを使えません。Ehkiキーボードはインターネットを一切使わず、指で入力した内容も保存しません。

ご注意
最初のバージョンのため、聞き間違えることがあります。聞き取れるのはアラビア語と英語です。リストにない英単語は、アラビア文字で書かれることがあります。

Ehkiは無料のオープンソースです："""),
    "pt-BR": ("Ehki - احكي", "Ditado em árabe e inglês", "ditado,voz,teclado,árabe,egípcio,voz para texto,transcrever,offline,privado,digitar", """Fale e o Ehki escreve: árabe egípcio, inglês ou os dois na mesma frase.

FALE PELO TECLADO
Adicione o teclado do Ehki, toque no botão de falar no app que estiver usando e o texto aparece onde você escreve. Ele também digita letras árabes e inglesas.

SUA VOZ FICA COM VOCÊ
A escuta acontece no seu iPhone ou iPad, mesmo offline. Sem conta do Ehki, sem anúncios, sem rastreamento e sem servidor nosso.

ELE APRENDE SUAS PALAVRAS
• Corrija uma palavra uma vez e ela sai certa na próxima.
• Listas prontas de programação, trabalho e design escrevem os termos comuns em inglês com letras latinas.

E MAIS
• Um histórico que você pode pesquisar ou desligar.
• Números: o tempo economizado e as palavras escritas, contados no seu aparelho.
• Cinco temas, cada um claro e escuro.
• Se quiser, suas palavras, ajustes e histórico no seu próprio iCloud, em todos os seus aparelhos.

POR QUE ACESSO TOTAL?
O iPhone e o iPad não deixam um teclado usar o microfone sem ele. O teclado do Ehki nunca usa a internet e não guarda o que você digita com os dedos.

BOM SABER
Esta é uma primeira versão e pode entender errado. Ela ouve árabe e inglês. Palavras em inglês fora das suas listas podem sair em letras árabes.

O Ehki é gratuito e de código aberto:"""),
    "tr": ("Ehki - احكي", "Arapça ve İngilizce dikte", "dikte,ses,klavye,arapça,mısır,konuşma,yazıya dökme,çevrimdışı,gizlilik,yazma", """Konuşun, Ehki yazsın: Mısır Arapçası, İngilizce ya da aynı cümlede ikisi birden.

KLAVYEDEN KONUŞUN
Ehki klavyesini ekleyin, kullandığınız uygulamada konuşma düğmesine dokunun; metin yazdığınız yere gelir. Arapça ve İngilizce harfleri de yazar.

SESİNİZ SİZDE KALIR
Dinleme iPhone veya iPad’inizde olur, çevrimdışıyken bile. Ehki hesabı, reklam, takip ve bize ait bir sunucu yok.

KELİMELERİNİZİ ÖĞRENİR
• Bir kelimeyi bir kez düzeltin, sonraki sefer doğru yazılır.
• Programlama, iş ve tasarım için hazır listeler, yaygın İngilizce terimleri Latin harfleriyle yazar.

DAHASI
• Arayabileceğiniz ya da kapatabileceğiniz bir geçmiş.
• Sayılar: kazandığınız zaman ve yazdığınız kelimeler, cihazınızda hesaplanır.
• Her biri açık ve koyu beş tema.
• İsterseniz kelimeleriniz, ayarlarınız ve geçmişiniz kendi iCloud’unuzda, tüm cihazlarınızda.

NEDEN TAM ERİŞİM?
iPhone ve iPad, bu izin olmadan bir klavyenin mikrofonu kullanmasına izin vermez. Ehki klavyesi interneti hiç kullanmaz ve parmaklarınızla yazdıklarınızı kaydetmez.

BİLMENİZ İYİ OLUR
Bu ilk sürümdür ve yanlış duyabilir. Arapça ve İngilizce dinler. Listelerinizde olmayan İngilizce kelimeler Arap harfleriyle çıkabilir.

Ehki ücretsiz ve açık kaynaklıdır:"""),
    "zh-Hans": ("Ehki - احكي", "阿拉伯语和英语语音输入", "语音输入,听写,键盘,阿拉伯语,埃及,英语,语音转文字,离线,隐私,打字", """您说，Ehki 写：埃及阿拉伯语、英语，或在同一句话里混用两种语言。

用键盘说话
添加 Ehki 键盘，在正在使用的 App 中轻点说话按钮，文字就会出现在您输入的位置。它也可以输入阿拉伯字母和英文字母。

声音留在您身边
识别在您的 iPhone 或 iPad 上完成，离线也能用。无需 Ehki 帐户，没有广告，没有跟踪，也没有我们的服务器。

学会您的用词
• 一个词改正一次，下次就会写对。
• 现成的编程、工作和设计词表，会把常见英文术语写成英文字母。

还有
• 可以搜索的历史记录，也可以关闭。
• 数字：节省的时间和写下的字词，在您的设备上统计。
• 五种主题，均有浅色和深色。
• 如果您愿意，可把词语、设置和历史记录保存在自己的 iCloud 中，在所有设备上使用。

为什么需要完全访问？
没有它，iPhone 和 iPad 不允许键盘使用麦克风。Ehki 键盘从不使用互联网，也不会保存您用手指输入的内容。

请注意
这是第一个版本，可能会听错。它能听懂阿拉伯语和英语。不在词表中的英文单词可能会写成阿拉伯字母。

Ehki 免费且开源："""),
}

listing = {
    place: {"name": name, "subtitle": subtitle, "keywords": keywords, "description": f"{text}\n{SOURCE}"}
    for place, (name, subtitle, keywords, text) in TEXTS.items()
}
LIMITS = {"name": 30, "subtitle": 30, "keywords": 100, "description": 4000}
long = [f"{place} {field}: {len(value)}" for place, fields in listing.items() for field, value in fields.items() if len(value) > LIMITS[field]]
if long:
    sys.exit("\n".join(long))
json.dump(listing, sys.stdout, ensure_ascii=False, indent=2)
