.pragma library

// Text faces and combinations for the emoji panel: a set that works without a connection,
// and what tells a combination of emojis from one of characters.

// Topic and search words, then the faces.
const FACES = [
    ["happy smile glad joy yay", "(◕‿◕)", "(＾▽＾)", "(´｡• ᵕ •｡`)", "ヽ(・∀・)ﾉ", "(≧◡≦)", "٩(◕‿◕｡)۶", "(*^▽^*)", "\\(^o^)/", "(✿◠‿◠)", "(｡◕‿◕｡)", "^_^", ":-)", ":D", "=)", "( ◡‿◡ )", "(⌒‿⌒)"],
    ["excited party dance celebrate", "☆*:.｡.o(≧▽≦)o.｡.:*☆", "ヾ(⌐■_■)ノ♪", "♪┏(・o･)┛♪", "ᕕ( ᐛ )ᕗ", "\\(★ω★)/", "(ﾉ◕ヮ◕)ﾉ*:･ﾟ✧", "└(＾＾)┐", "~(˘▾˘~)", "(~˘▾˘)~"],
    ["love heart kiss crush valentine", "(♡°▽°♡)", "(´ ε ` )♡", "( ˘ ³˘)♥", "(づ￣ ³￣)づ", "♡( ◡‿◡ )", "(✿ ♥‿♥)", "<3", "♡", "♥", "ღ", "ෆ", "❥", "-ˋˏ ♡ ˎˊ-", "⋆˚✿˖° ♡", "(灬♥ω♥灬)", "꒰ঌ ♡ ໒꒱"],
    ["hug cuddle comfort", "(づ｡◕‿‿◕｡)づ", "(つ≧▽≦)つ", "⊂(・﹏・⊂)", "(っ˘̩╭╮˘̩)っ", "ʕっ•ᴥ•ʔっ", "(⊃｡•́‿•̀｡)⊃"],
    ["shy blush cute", "(⁄ ⁄•⁄ω⁄•⁄ ⁄)", "(〃▽〃)", "(*ﾉωﾉ)", "(//▽//)", "(｡•́‿•̀｡)", "( ⸝⸝´꒳`⸝⸝)", "(,,>﹏<,,)", "૮ ˶ᵔ ᵕ ᵔ˶ ა", "(๑>◡<๑)", ">///<", "ʚ♡ɞ", "UwU", "OwO"],
    ["sad cry tears unhappy", "(╥﹏╥)", "(ಥ﹏ಥ)", "(｡•́︿•̀｡)", "(っ˘̩╭╮˘̩)っ", "(T_T)", "(;_;)", "( ; ω ; )", "｡ﾟ(ﾟ´Д｀ﾟ)ﾟ｡", "(个_个)", ":'(", ":-(", "(︶︹︺)", "( •̯́ ₃ •̯̀)"],
    ["angry mad rage", "(╬ Ò﹏Ó)", "ヽ(`Д´)ﾉ", "(ﾉಥ益ಥ)ﾉ", "(凸ಠ益ಠ)凸", "(≖､≖╬)", "ಠ_ಠ", "(¬_¬)", ">:(", "(ง'̀-'́)ง", "(ꐦ°᷄д°᷅)"],
    ["table flip tableflip rage", "(╯°□°)╯︵ ┻━┻", "(ノಠ益ಠ)ノ彡┻━┻", "┬─┬ノ( º _ ºノ)", "┻━┻ ︵ヽ(`Д´)ﾉ︵ ┻━┻", "(┛ಠ_ಠ)┛彡┻━┻"],
    ["shrug whatever dunno idk", "¯\\_(ツ)_/¯", "┐(´д`)┌", "╮(︶▽︶)╭", "┐(￣ヘ￣)┌", "ʅ(°_°)ʃ", "¯\\(°_o)/¯"],
    ["surprised shock wow omg", "(⊙_⊙)", "w(°ｏ°)w", "Σ(°△°|||)", "(°ロ°)", "(o_O)", "O_O", "ヽ(°〇°)ﾉ", "( : ౦ ‸ ౦ : )", "(」°ロ°)」", ":O"],
    ["confused thinking hmm", "(・_・ヾ", "(¯ . ¯٥)", "(⊙.☉)7", "(・・?)", "( ͡° ͜ʖ ͡°)", "(￢‿￢ )", "(눈_눈)", "(－‸ლ)", "O.o"],
    ["lenny smirk flirt", "( ͡° ͜ʖ ͡°)", "( ͡~ ͜ʖ ͡°)", "( ͡ʘ ͜ʖ ͡ʘ)", "(͠≖ ͜ʖ͠≖)", "( ͡• ͜ʖ ͡• )", "¯\\_( ͡° ͜ʖ ͡°)_/¯", "(¬‿¬)", ";-)", "(^_~)"],
    ["cool sunglasses deal with it", "(⌐■_■)", "( •_•)>⌐■-■", "(▀̿Ĺ̯▀̿ ̿)", "ᕦ(ò_óˇ)ᕤ", "B-)", "(•̀ᴗ•́)و"],
    ["strong fight fighting win you can do it", "ᕦ(ò_óˇ)ᕤ", "(ง •̀_•́)ง", "(ง'̀-'́)ง", "୧(๑•̀ᗝ•́)૭", "(•̀o•́)ง", "٩(๑`^´๑)۶", "( •̀ᄇ• ́)ﻭ✧"],
    ["sleep sleepy tired night", "(－_－) zzZ", "(∪｡∪)｡｡｡zzZ", "(￣o￣) zzZZ", "[(－－)]..zzZ", "( ˘ω˘ )", "(－ω－) zzZ", "₍ᐢ- ̫-ᐢ₎ ᶻ 𝗓 𐰁"],
    ["hello hi wave bye greeting", "(・ω・)ノ", "( ´ ▽ ` )ﾉ", "ヾ(＾∇＾)", "(^-^*)/", "(｡･ω･)ﾉﾞ", "(╹◡╹)/", "o/", "\\o", "(* ^ ω ^)ﾉ"],
    ["thanks sorry please bow", "m(_ _)m", "(シ_ _)シ", "<(_ _)>", "(人´∀`)", "(´人`)", "(*￣▽￣)b", "(b ᵔ▽ᵔ)b"],
    ["cat kitty meow animal", "(=^･ω･^=)", "ฅ^•ﻌ•^ฅ", "(=①ω①=)", "ฅ(•ㅅ•❀)ฅ", "₍^. .^₎⟆", "ᓚᘏᗢ", "=^..^=", "/ᐠ｡ꞈ｡ᐟ\\", "(=｀ω´=)", "(^・x・^)"],
    ["dog puppy animal", "▼・ᴥ・▼", "U・ᴥ・U", "૮ ・ﻌ・ა", "∪･ω･∪", "(ᵔᴥᵔ)", "໒(＾ᴥ＾)७", "૮₍ ˶ᵔ ᵕ ᵔ˶ ₎ა"],
    ["bear panda koala animal", "ʕ•ᴥ•ʔ", "ʕ ᵔᴥᵔ ʔ", "ʕ￫ᴥ￩ʔ", "ʕ•̀ω•́ʔ✧", "(￣(ｴ)￣)", "ʕ´•ᴥ•`ʔ", "ʕノ•ᴥ•ʔノ ︵ ┻━┻"],
    ["bunny rabbit animal", "(\\(•ᴗ•)/)", "₍ᐢ. .ᐢ₎", "(・x・)", "૮₍´˶• . • ⑅ ₎ა", "/)_/)", "(\\_(\\", "꒰ᐢ. .ᐢ꒱"],
    ["fish bird pig animal", "<><", "><(((('>", "( ˘▽˘)っ♨", "(・⊝・)", "( ・(oo)・ )", "ˋ( ° ▽、° )", "くコ:彡"],
    ["magic sparkle stars", "(ﾉ◕ヮ◕)ﾉ*:･ﾟ✧", "✧･ﾟ: *✧･ﾟ:*", "｡･:*:･ﾟ★,｡･:*:･ﾟ☆", "⋆｡°✩", "✩₊˚.⋆☾⋆⁺₊✧", "₊˚⊹♡", "⊹ ࣪ ˖", "☆彡", "(∩^o^)⊃━☆", "╰( ͡° ͜ʖ ͡° )つ──☆*:・ﾟ", "✦", "✧", "★", "☆", "⁺₊⋆"],
    ["music song sing", "♪(´▽｀)", "(ﾉ≧∀≦)ﾉ ♫", "♫♪˙❥˙♪♫", "ヾ(´〇`)ﾉ♪♪♪", "♪", "♫", "♬", "ılılılllıılılıllllıılılllıllı"],
    ["flower spring nature", "✿", "❀", "(✿◠‿◠)", "⚘", "*:･ﾟ✿", "❁", "✾", "⋆˚✿˖°", "𓇼 ⋆.˚", "ꕤ", "𖡼.𖤣𖥧"],
    ["food eat coffee tea hungry", "( ˘▽˘)っ♨", "(っ˘ڡ˘ς)", "( ・ω・)⊃-[二二]", "c(_)", "☕︎", "(・ω・)っ旦"],
    ["gun shoot weapon sword", "︻╦̵̵̿╤──", "(҂‾ ▵‾)︻デ═一", "¬o( ̄- ̄メ)", "o()xxxx[{::::::::::>", "▬▬ι═══════ﺤ", "(ง︡'-'︠)ง"],
    ["dead skull ghost spooky halloween", "(✖╭╮✖)", "x_x", "(×_×)", "‹(⁰ 〇⁰)›", "ଲ(ⓛ ω ⓛ)ଲ", "☠︎︎", "☾", "ƪ(`▿▿▿▿´ƪ)"],
    ["line border divider aesthetic", "━━━━━━━━━━", "･ﾟ: *･ﾟ:* ･ﾟ:*", "──── ⋆⋅☆⋅⋆ ────", "⋆｡‧˚ʚ♡ɞ˚‧｡⋆", "»»————- ★ ————-««", "︶꒦꒷♡꒷꒦︶", "•┈••✦ ❤ ✦••┈•", "▄▀▄▀▄▀▄▀", "══════════"],
    ["arrow point direction", "→", "←", "↑", "↓", "↳", "⤷", "➜", "➤", "⇨", "⟶", "▶", "◀", "☞", "☜", "»", "«"],
    ["check mark bullet cross symbol", "✓", "✔", "✗", "✘", "•", "◦", "‣", "▪", "■", "□", "●", "○", "◆", "◇", "§", "†", "∞", "≈", "≠", "±", "°"]
];

// Characters below the emoji planes that draw as emojis without being asked to.
const EMOJI_BELOW = new Set([0x231A, 0x231B, 0x23E9, 0x23EA, 0x23EB, 0x23EC, 0x23F0, 0x23F3, 0x25FD, 0x25FE,
    0x2614, 0x2615, 0x267F, 0x2693, 0x26A1, 0x26AA, 0x26AB, 0x26BD, 0x26BE, 0x26C4, 0x26C5, 0x26CE, 0x26D4,
    0x26EA, 0x26F2, 0x26F3, 0x26F5, 0x26FA, 0x26FD, 0x2705, 0x270A, 0x270B, 0x2728, 0x274C, 0x274E, 0x2753,
    0x2754, 0x2755, 0x2757, 0x2795, 0x2796, 0x2797, 0x27B0, 0x27BF, 0x2B1B, 0x2B1C, 0x2B50, 0x2B55]);

function isEmoji(point, next) {
    if (next === 0xFE0E)
        return false;
    if (next === 0xFE0F || next === 0x20E3 || EMOJI_BELOW.has(point) || (point >= 0x2648 && point <= 0x2653))
        return true;
    return (point >= 0x1F1E6 && point <= 0x1FAFF) || point === 0x1F004 || point === 0x1F0CF || point === 0x1F18E
        || (point >= 0x1F191 && point <= 0x1F19A);
}

// Parts of an emoji, or nothing to see: joiners, selectors, the keycap, spaces, tags.
function isNeutral(point) {
    return point === 0x20 || point === 0x200D || point === 0x20E3 || (point >= 0xFE00 && point <= 0xFE0F)
        || (point >= 0xE0020 && point <= 0xE007F);
}

// By hand: QML's Array.from() cuts an emoji into its two halves.
function pointsOf(text) {
    const points = [];
    for (let i = 0; i < text.length; i++) {
        const point = text.codePointAt(i);
        points.push(point);
        if (point > 0xFFFF)
            i++;
    }
    return points;
}

/** "emoji": nothing but emojis; "text": none at all; "mixed": both. */
function kindOf(text) {
    const points = pointsOf(text);
    let emojis = 0;
    let others = 0;
    for (let i = 0; i < points.length; i++) {
        if (isNeutral(points[i]))
            continue;
        if (isEmoji(points[i], points[i + 1]))
            emojis++;
        else
            others++;
    }
    return others === 0 ? "emoji" : emojis === 0 ? "text" : "mixed";
}

function isMark(point) {
    return (point >= 0x300 && point <= 0x36F) || (point >= 0x483 && point <= 0x489) || (point >= 0x64B && point <= 0x65F)
        || (point >= 0x6D6 && point <= 0x6ED) || (point >= 0xE34 && point <= 0xE3A) || (point >= 0xE47 && point <= 0xE4E)
        || (point >= 0x1AB0 && point <= 0x1AFF) || (point >= 0x1DC0 && point <= 0x1DFF) || (point >= 0x200B && point <= 0x200F)
        || (point >= 0x2060 && point <= 0x206F) || (point >= 0x20D0 && point <= 0x20FF) || (point >= 0xFE00 && point <= 0xFE2F);
}

/** About how wide it draws, in ems. Measuring hundreds for real would hold a frame. */
function widthOf(text) {
    let width = 0;
    for (const point of pointsOf(text)) {
        if (isMark(point))
            continue;
        if (point < 0x250)
            width += " .,:;'`|!()[]ijl".includes(String.fromCodePoint(point)) ? 0.33 : 0.6;
        else if (point >= 0x1F000 || (point >= 0x2E80 && point <= 0xA4CF) || (point >= 0xFF00 && point <= 0xFF60))
            width += 1.1;
        else
            width += 0.75;
    }
    return width;
}

let built = null;
/** Every face once, with the words of all the topics it stands under. */
function faces() {
    if (built)
        return built;
    const byText = new Map();
    for (const row of FACES) {
        for (const text of row.slice(1)) {
            const known = byText.get(text);
            byText.set(text, known ? known + " " + row[0] : row[0]);
        }
    }
    built = Array.from(byText, ([text, words]) => ({ text: text, words: words }));
    return built;
}

/** Faces of which every searched word begins one of the words. */
function searchFaces(query) {
    const wanted = query.toLowerCase().split(/\s+/).filter(word => word.length > 0);
    return faces().filter(face => {
        const words = face.words.split(" ");
        return wanted.every(part => words.some(word => word.startsWith(part)));
    });
}
