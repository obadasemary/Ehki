const theme = q.get('theme') || 'nabra', mode = q.get('mode') || 'light', show = q.get('show') || 'home';
L = q.get('lang') || 'ar'; C = THEMES[theme][mode];
const NAME = { home: ['الرئيسية', 'أول شاشة بتفتح'], history: ['السجل', 'كل اللي قلته، والكلام المفتوح بيوريك اتسمع إزاي'], numbers: ['الأرقام', 'البنفسجي عربي والأزرق إنجليزي'], words: ['الكلمات', 'إضافة كلمة، وكلماتك، والمجموعات الجاهزة'], settings1: ['الإعدادات، الجزء الأول', 'الإملاء، واختيار الألوان، ومين بيسمع'], settings2: ['الإعدادات، الجزء التاني', 'الترجمة، والخصوصية، وعن البرنامج'], first1: ['أول مرة تفتح احكي: 1 و2', 'شوفه، وبعدين الميكروفون'], first2: ['أول مرة تفتح احكي: 3 و4', 'تسهيلات الاستخدام، وبعدين جربه'], pill: ['شريط الكلام', 'كل حالة ليها علامة جوه فتحة الرمز'], picker: ['اختيار الألوان', 'الجزء ده جوه الإعدادات'] };
const word = { light: 'فاتح', dark: 'غامق' }, lang = { en: 'بالإنجليزي', de: 'بالألماني' };
const frame = (h, p, body, c = C, w) => `<section class="pic" dir="rtl" style="${vars(c)}${w ? `;width:${w}px` : ''}"><div class="cap"><h1>${h}</h1><p>${p}</p></div>${body}</section>`;
const inLang = b => `<div dir="${L == 'ar' ? 'rtl' : 'ltr'}" lang="${L}">${b}</div>`;
if (EXTRA[show]) document.body.innerHTML = EXTRA[show]();
else {
  const body = SCREENS[show] ? SCREENS[show]() : show == 'first1' ? FIRST[0]() + '<div style="height:22px"></div>' + FIRST[1]() : show == 'first2' ? FIRST[2]() + '<div style="height:22px"></div>' + FIRST[3]() : show == 'pill' ? `<div class="pg">${PILLS().map(([n, p]) => `<div><span class="n">${n}</span>${p}</div>`).join('')}</div>` : '';
  document.body.innerHTML = frame(`${NAME[show][0]}${L != 'ar' ? ' ' + lang[L] : ''}`, `${THEMES[theme].ar} · ${word[mode]} · ${NAME[show][1]}`, inLang(body));
}
