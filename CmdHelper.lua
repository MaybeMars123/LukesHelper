script_name("CmdHelper")
script_author("Antigravity")
script_version("2.3")

local imgui    = require("mimgui")
local encoding = require("encoding")
local sampev   = require("samp.events")
local cjson    = require("cjson")
local ffi      = require("ffi")

encoding.default = "CP1251"
local u8 = encoding.UTF8

local CONFIG_PATH = getWorkingDirectory() .. "\\config\\CmdHelper.json"

local function chat(text)
    sampAddChatMessage(u8:decode("{4DA6FF}[CmdHelper]{FFFFFF} " .. text), -1)
end

-- =====================================================================
-- БАЗА КОМАНД ARIZONA RP
-- =====================================================================
local DEFAULT_COMMANDS = {
    "members","stats","mn","mm","gps","report","rep","time","id","help","settings","setspawn","spawn",
    "donate","quest","quests","bp","battlepass","inv","invent","phone","call","sms","ad","history",
    "wbook","cbook","jobprogress","online","leaders","zams","admins","helpers","orgs","skill","skills",
    "showpass","showlic","showmc","showbadge","showskill","pay","trade","accept","cancel","promo",
    "present","rewards","top","me","do","try","todo","s","b","w","c","r","rb","f","fb","d","gov","vr",
    "al","j","jb","fam","fammenu","m","megaphone","n","gd","accent","desc","pame","cars","lock","jlock",
    "key","engine","lights","fillcar","repcar","park","fixmycar","eject","pull","trunk","tuning","sellcar",
    "sellcarto","rentcar","tow","radio","music","house","dom","biz","bizinfo","sellhouse","sellbiz",
    "rentroom","hotel","bank","atm","deposit","withdraw","transfer","tax","insurance","lavka","storage",
    "warehouse","locker","safe","wardrobe","lmenu","gmenu","govmenu","invite","uninvite","giverank",
    "fwarn","unfwarn","blacklist","unblacklist","fmute","funmute","demote","dismiss","expel","gwarn",
    "ungwarn","cuff","uncuff","gotome","ungotome","ram","putobject","strafs","carm","scutes","demoute","giveticket","taketicket","incar","arrest","su","unsu","clear","wanted","pursuit",
    "find","z","frisk","take","ticket","writeticket","unmask","bot","bk","taser","agenda","giveplate",
    "heal","cure","medcard","recept","givelic","lic","news","live","edit","adlist","mask","armour",
    "usedrugs","usemed","eat","drink","smoke","anim","anims","dance","sit","lay","hi","kiss","hug","shake",
    "fish","sellfish","craft","getguns","sellgun","dropgun","q","quit","rec","recon","re","hud","fontsize",
    "pagesize","timestamp","headmove","dl","fpslimit","fogdist","st","sw","weather","settime","afk","sleep",
    "vc","vicecity","pol","ctime","phstop","cmdhelper","cmdpos","cmdalias"
}
local DEFAULT_SET = {}
for _, c in ipairs(DEFAULT_COMMANDS) do DEFAULT_SET[c] = true end

-- Чат-команды, аргумент которых можно автоматически конвертировать EN->RU
local TEXT_CHAT_CMDS = {
    r = true, rb = true, f = true, fb = true, b = true, n = true, s = true,
    m = true, megaphone = true, vr = true, fam = true, j = true, jb = true,
    al = true, gd = true, d = true, gov = true, c = true,
    me = true, ["do"] = true, try = true, todo = true,
    report = true, rep = true, ad = true
}
-- Команды вида /cmd [id] [текст]
local ID_TEXT_CHAT_CMDS = { w = true, sms = true }

local DESCRIPTIONS = {
    members="онлайн организации", stats="статистика", mn="главное меню", mm="главное меню",
    gps="навигатор", report="жалоба / вопрос админу", rep="жалоба / вопрос админу",
    time="время", id="ID игрока по нику", help="помощь", phone="телефон", call="позвонить",
    sms="SMS", ad="объявление", donate="донат", inv="инвентарь", invent="инвентарь",
    pay="передать деньги", trade="обмен", me="действие от 1 лица", ["do"]="описание от 3 лица",
    try="попытка (удачно/неудачно)", todo="реплика + действие", s="крикнуть", b="OOC чат",
    n="OOC чат", w="шёпот", r="рация организации", rb="OOC рация", f="чат фракции",
    fb="OOC фракции", d="деп. рация", gov="гос. новости", vr="VIP чат", j="чат работы",
    jb="OOC работы", fam="семейный чат", m="мегафон", megaphone="мегафон",
    cars="мой транспорт", lock="закрыть транспорт", key="ключи", engine="двигатель",
    lights="фары", fillcar="заправить", repcar="починить", park="припарковать",
    fixmycar="эвакуировать свой т/с", eject="выкинуть из т/с", pull="вытащить из его т/с",
    house="меню дома", biz="меню бизнеса", bank="банк", lmenu="меню лидера",
    gmenu="меню организации", govmenu="меню правительства", invite="принять в организацию",
    uninvite="уволить", giverank="изменить ранг", fwarn="выговор", unfwarn="снять выговор",
    blacklist="в чёрный список", unblacklist="убрать из ЧС", fmute="мут в рации",
    funmute="снять мут", cuff="надеть наручники", uncuff="снять наручники",
    gotome="вести за собой", ungotome="отпустить", incar="посадить в т/с",
    arrest="посадить", su="выдать розыск", unsu="понизить розыск", clear="снять розыск",
    wanted="список розыска", pursuit="погоня GPS", find="найти игрока", frisk="обыскать",
    take="изъять предметы", ticket="штраф", writeticket="выписать штраф", unmask="снять маску",
    taser="тайзер", bk="подкрепление", agenda="повестка", heal="вылечить",
    medcard="мед. карта", givelic="выдать лицензию", showpass="показать паспорт",
    showlic="показать лицензии", showmc="показать медкарту", showbadge="показать удостоверение",
    mask="маска", armour="бронежилет", usedrugs="наркотики", usemed="аптечка",
    anim="анимации", anims="анимации", q="выход", quit="выход", rec="реконнект",
    hud="HUD", fontsize="размер шрифта", pagesize="строк в чате", timestamp="время в чате",
    headmove="поворот головы", dl="инфо о т/с", fpslimit="лимит FPS", afk="AFK",
    accept="принять", cancel="отменить", pol="меню PoliceHelper", ctime="RP-часы + /time"
}

local ARGS = {
    invite="[id]", uninvite="[id] [причина]", giverank="[id] [ранг]", fwarn="[id] [причина]",
    unfwarn="[id]", blacklist="[id] [причина]", unblacklist="[id]", fmute="[id] [минуты] [причина]",
    funmute="[id]", cuff="[id]", uncuff="[id]", gotome="[id]", ungotome="[id]",
    arrest="[id]", su="[id] [уровень] [причина]", unsu="[id] [уровень] [причина]",
    clear="[id]", find="[id]", pursuit="[id]", z="[id]", frisk="[id]", take="[id]",
    ticket="[id] [сумма] [причина]", writeticket="[id] [сумма] [причина]", unmask="[id]",
    heal="[id] [цена]", givelic="[id]", pay="[id] [сумма]", trade="[id]",
    sms="[номер] [текст]", call="[номер]", id="[ник / часть ника]",
    showpass="[id]", showlic="[id]", showmc="[id]", showbadge="[id]",
    me="[действие]", ["do"]="[описание]", try="[действие]", todo="[фраза*действие]",
    s="[текст]", b="[текст]", n="[текст]", w="[id] [текст]", r="[текст]", rb="[текст]",
    f="[текст]", fb="[текст]", d="[текст]", gov="[текст]", m="[текст]", vr="[текст]",
    fam="[текст]", report="[текст]", rep="[текст]", ad="[текст]",
    eject="[id]", pull="[id]", incar="[id] [место]", fontsize="[-3..5]",
    pagesize="[10..20]", fpslimit="[20..90]", sellcarto="[id] [цена]"
}

-- =====================================================================
-- РАСКЛАДКИ (CP1251) И УМНЫЙ ДЕТЕКТОР EN->RU
-- =====================================================================
local RU_TO_EN = {
    ["\233"]="q",["\246"]="w",["\243"]="e",["\234"]="r",["\229"]="t",["\237"]="y",
    ["\227"]="u",["\248"]="i",["\249"]="o",["\231"]="p",["\245"]="[",["\250"]="]",
    ["\244"]="a",["\251"]="s",["\226"]="d",["\224"]="f",["\239"]="g",["\240"]="h",
    ["\238"]="j",["\235"]="k",["\228"]="l",["\230"]=";",["\253"]="'",
    ["\255"]="z",["\247"]="x",["\241"]="c",["\236"]="v",["\232"]="b",
    ["\242"]="n",["\252"]="m",["\225"]=",",["\254"]=".",["\184"]="`",
    ["\201"]="q",["\214"]="w",["\211"]="e",["\202"]="r",["\197"]="t",["\205"]="y",
    ["\195"]="u",["\216"]="i",["\217"]="o",["\199"]="p",["\213"]="{",["\218"]="}",
    ["\212"]="a",["\219"]="s",["\194"]="d",["\192"]="f",["\207"]="g",["\208"]="h",
    ["\206"]="j",["\203"]="k",["\196"]="l",["\198"]=":",["\221"]="\"",
    ["\223"]="z",["\215"]="x",["\209"]="c",["\204"]="v",["\200"]="b",
    ["\210"]="n",["\220"]="m",["\193"]="<",["\222"]=">",["\168"]="~",
    ["."]="/", [","]="/"
}

local RU_TO_EN_CHAT = {}
for k, v in pairs(RU_TO_EN) do
    local b = k:byte()
    if b and ((b >= 192 and b <= 255) or b == 168 or b == 184) then
        RU_TO_EN_CHAT[k] = v
    end
end

local EN_TO_RU = {
    ["q"]="\233",["w"]="\246",["e"]="\243",["r"]="\234",["t"]="\229",["y"]="\237",
    ["u"]="\227",["i"]="\248",["o"]="\249",["p"]="\231",["["]="\245",["]"]="\250",
    ["a"]="\244",["s"]="\251",["d"]="\226",["f"]="\224",["g"]="\239",["h"]="\240",
    ["j"]="\238",["k"]="\235",["l"]="\228",[";"]="\230",["'"]="\253",
    ["z"]="\255",["x"]="\247",["c"]="\241",["v"]="\236",["b"]="\232",
    ["n"]="\242",["m"]="\252",[","]="\225",["."]="\254",["`"]="\184",
    ["/"]=".",["?"]=",",
    ["Q"]="\201",["W"]="\214",["E"]="\211",["R"]="\202",["T"]="\197",["Y"]="\205",
    ["U"]="\195",["I"]="\216",["O"]="\217",["P"]="\199",["{"]="\213",["}"]="\218",
    ["A"]="\212",["S"]="\219",["D"]="\194",["F"]="\192",["G"]="\207",["H"]="\208",
    ["J"]="\206",["K"]="\203",["L"]="\196",[":"]="\198",["\""]="\221",
    ["Z"]="\223",["X"]="\215",["C"]="\209",["V"]="\204",["B"]="\200",
    ["N"]="\210",["M"]="\220",["<"]="\193",[">"]="\222",["~"]="\168"
}

local function lowerCP(s)
    return (s:gsub(".", function(c)
        local b = c:byte()
        if b >= 192 and b <= 223 then return string.char(b + 32) end
        if b == 168 then return "\184" end
        return c:lower()
    end))
end

local function convertEnToRu(text)
    local out = {}
    for i = 1, #text do
        local ch = text:sub(i, i)
        out[#out + 1] = EN_TO_RU[ch] or ch
    end
    return table.concat(out)
end

local function convertRuToEn(text)
    local out = {}
    for i = 1, #text do
        local ch = text:sub(i, i)
        out[#out + 1] = RU_TO_EN_CHAT[ch] or ch
    end
    return table.concat(out)
end

local function hasCyrillic(text)
    for i = 1, #text do
        local b = text:byte(i)
        if b and ((b >= 192 and b <= 255) or b == 168 or b == 184) then
            return true
        end
    end
    return false
end

-- Русские гласные в CP1251 (а е ё и о у ы э ю я)
local RU_VOWEL_BYTES = {
    [224]=true,[229]=true,[184]=true,[232]=true,[238]=true,
    [243]=true,[251]=true,[253]=true,[254]=true,[255]=true
}
-- Невозможные начальные буквы в русских словах (ь, ъ, ы)
local RU_BAD_START = { [252]=true, [250]=true, [251]=true }

-- Белый список английских / SA-MP слов и аббревиатур (никогда не конвертим!)
local EN_WHITELIST = {}
for _, w in ipairs({
    "ok","okay","go","gg","wp","gl","hf","afk","dm","db","mg","rp","nonrp","nrp","sk","tk","pg","rk","ck",
    "qq","bb","ku","hi","hello","hey","bye","yes","no","bro","dude","man","pls","plz","please","thx","ty",
    "thanks","sry","sorry","lol","kek","xd","omg","wtf","idk","brb","ez","vip","adm","admin","admins",
    "id","lvl","hp","ap","lv","ls","sf","vc","lspd","sfpd","lvpd","rcsd","rcpd","fbi","swat","gov","cnn","lsmc",
    "sfmc","lvmc","lsa","sfa","msp","pd","mvd","code","control","fps","ping","ban","warn","jail","mute",
    "kick","report","rep","trade","pay","biz","car","cars","house","vr","arizona","rodina","kingman",
    "phoenix","tucson","scottdale","chandler","brainburg","mesa","yuma","surprise","prescott","glendale",
    "winslow","payson","gilbert","page","sedona","holiday","wednesday","yava","faraway","christmas",
    "mirage","love","drake","space","discord","tg","vk","youtube","gps","hud","cleo","samp",
    "moonloader","fraps","obs","alt","ctrl","tab","esc","shift","enter","pvp","pve","npc","bot","lag",
    "lags","bug","fix","top","pro","noob","sos","help","stop","wait","fast","full","all","min","max",
    "buy","sell","price","drop","spawn","tp","re","rec","off","on","up","down","left","right","good",
    "bad","nice","cool","cop","cops","police","adev","cmd","test","check","ready","start","end","open",
    "close","push","pull","run","walk","drive","park","lock","unlock","heal","kill","dead","win","lose",
    "the","and","you","for","are","not","with","this","that","from","have","just","like","what","when",
    "where","who","why","how","can","will","get","got","let","see","now","here","there","one","two",
    "three","four","five","time","day","work","money","bank","taxi","bus","gun","guns","mask","time"
}) do EN_WHITELIST[w] = true end

-- Словарь частых русских слов (CP1251 нижний регистр)
local COMMON_RU_SET = {}
for _, w in ipairs({
    "я","в","и","к","с","у","о","а","не","на","но","да","ну","ты","он","мы","вы","то","до","по","за",
    "из","от","об","же","ли","бы","ни","че","чо","чё","хз","спс","пж","пжл","привет","прив","здарова",
    "здоров","пока","как","что","где","кто","когда","куда","откуда","почему","зачем","чего","кого","кому",
    "чем","так","там","тут","здесь","уже","еще","ещё","есть","нет","был","была","было","были","буду",
    "будет","будешь","будем","иди","иду","стой","подожди","жди","дай","давай","можно","нельзя","надо",
    "нужно","хочу","могу","знаю","понял","понятно","ясно","спасибо","извини","прости","сорян","хорошо",
    "плохо","норм","нормально","круто","класс","супер","стоп","хай","дела","брат","друг","чел","пацан",
    "мужик","народ","ребята","всем","все","всё","это","этот","эта","эти","мой","моя","моё","твой","наш",
    "ваш","его","ее","её","их","сам","сама","очень","просто","только","даже","если","или","потому",
    "чтобы","сейчас","щас","ща","потом","сегодня","вчера","завтра","теперь","тоже","опять","снова",
    "всегда","никогда","ничего","никто","нигде","какой","какая","какое","какие","сколько","много","мало",
    "больше","меньше","лучше","хуже","быстро","быстрее","скоро","долго","рядом","далеко","близко","дом",
    "машина","тачка","авто","деньги","бабки","вирты","цена","купить","продать","продам","куплю","обмен",
    "торг","розыск","штраф","паспорт","лицензии","обыск","арест","тюрьма","коп","менты","полиция",
    "помоги","помощь","помогите","админ","репорт","жалоба","варн","бан","мут","деморган","кпз","фракция",
    "ранг","лидер","зам","инвайт","собес","строй","патруль","пост","рация","оружие","патроны","броник",
    "маска","аптечка","хил","еда","вода","ключ","ключи","открой","закрой","сядь","выходи","выйди",
    "поехали","гоу","едем","еду","лечу","бегу","лагает","краш","вылет","пинг","фпс","дискорд","телега",
    "форум","сайт","скрипт","хелпер","биндер","команда","чат","раскладка","ой","блин","жесть","капец",
    "ужас","ого","вау","ага","угу","ладно","лан","пофиг","фигня","бред","правда","точно","конечно",
    "наверно","наверное","может","вроде","типа","типо","короче","кстати","вообще","совсем","прямо",
    "прям","чисто","реально","серьезно","серьёзно","шучу","прикол","смешно","хаха","ахах","ахаха",
    "пожалуйста","делаешь","делает","делать","сделай","сделал","скажи","сказал","говори","говорит",
    "пиши","пишет","смотри","видел","вижу","слышу","знаешь","помню","думаю","кажется","хотел","хочешь",
    "можешь","должен","должна","готов","готова","занят","свободен","пришел","пришёл","ушел","ушёл",
    "вышел","зашел","зашёл","сел","встал","упал","умер","убил","слил","купил","продал","отдал","взял",
    "нашел","нашёл","потерял","забыл","успел","успею","приеду","подожду","вернусь","минуту","секунду",
    "сек","мин","час","часа","часов","раз","раза","два","три","четыре","пять","десять","сто","тысяча",
    "миллион","кк","тыс","млн","здравствуйте","добрый","день","вечер","утро","ночи","документы","права"
}) do COMMON_RU_SET[u8:decode(w)] = true end

local function isUrlOrHandle(token)
    if token:find("_", 1, true) or token:sub(1, 1) == "@" or token:find("://", 1, true) then
        return true
    end
    local low = token:lower()
    if low:find("%.gg") or low:find("%.com") or low:find("%.ru") or low:find("%.net")
        or low:find("%.org") or low:find("%.me/") or low:find("%.tv") or low:find("www%.") then
        return true
    end
    -- Слэш внутри слова с буквами с обеих сторон (например abc/def) — путь или URL
    if token:match("%a/%a") then return true end
    return false
end

-- Проверка одного токена: похож ли он на русское слово, набранное в EN-раскладке?
-- Возвращает: true (точно рус. слово в EN), false (точно EN), nil (нейтрал: ник, URL, число, 1 буква)
local function classifyWord(token)
    if isUrlOrHandle(token) then return nil end
    -- Снимаем внешние знаки ! ? ) ( - " на краях (но НЕ трогаем ; ' [ ] , . если рядом с буквой!)
    local core = token:match("^[%(%\"%-!%?]*([^%(%\"%-!%?]+)[%)%\"%-!%?]*$") or token
    if #core == 0 or core:match("^[%d%p]+$") then return nil end

    -- Проверяем белый список EN
    local pureAlpha = core:lower():gsub("[%.,;:!%?]+$", "")
    if EN_WHITELIST[pureAlpha] then return false end

    local ru = convertEnToRu(core)
    local ruLow = lowerCP(ru)
    -- Если слово целиком в словаре частых русских слов (длиной >= 2)
    if #ruLow >= 2 and COMMON_RU_SET[ruLow] then
        return true
    end
    -- Короткие 1-буквенные токены не триггерят конверсию сами по себе
    if #core < 3 then return nil end

    -- Проверяем, содержит ли слово "русские" символы раскладки внутри ([ ] ; ' , .)
    local hasRuPunct = core:find("[%[%];',%.`~{}:<>\"]") ~= nil
    if hasRuPunct then
        -- Если после конверсии получилась нормальная кириллица с гласными и не начинается с ь/ъ
        local firstB = ruLow:byte(1)
        if firstB and not RU_BAD_START[firstB] then
            local rv = 0
            for i = 1, #ruLow do
                if RU_VOWEL_BYTES[ruLow:byte(i)] then rv = rv + 1 end
            end
            if rv >= 1 then return true end
        end
    end

    -- Подсчёт английских гласных (aeiou — без y, т.к. y = н!) и русских гласных в ruLow
    local enLetters = core:lower():gsub("[^a-z]", "")
    if #enLetters < 3 then return nil end

    local enVowels, maxCons, curCons = 0, 0, 0
    for i = 1, #enLetters do
        local c = enLetters:sub(i, i)
        if c:match("[aeiou]") then
            enVowels = enVowels + 1
            curCons = 0
        else
            curCons = curCons + 1
            if curCons > maxCons then maxCons = curCons end
        end
    end

    local ruVowels = 0
    for i = 1, #ruLow do
        if RU_VOWEL_BYTES[ruLow:byte(i)] then ruVowels = ruVowels + 1 end
    end

    local firstB = ruLow:byte(1)
    local ruValidStart = firstB and not RU_BAD_START[firstB]

    -- Сильные признаки английского слова
    if enVowels / #enLetters >= 0.25 and maxCons <= 3 and ruVowels <= enVowels then
        return false
    end

    -- Сильные признаки русского слова в EN-раскладке:
    -- в EN почти нет гласных (или >= 4 согласных подряд), а в RU гласные есть и нормальное начало
    if ruValidStart and ruVowels >= 1 and (ruVowels / #ruLow) >= 0.18 then
        if enVowels == 0 then return true end
        if (enVowels / #enLetters) < 0.20 and ruVowels > enVowels then return true end
        if maxCons >= 4 and ruVowels >= enVowels then return true end
    end

    return nil
end

-- Проверка всей фразы (или строки) на ошибочную EN-раскладку
local function shouldConvertText(text)
    if not text or #text < 2 or hasCyrillic(text) then return false end
    local ruScore, enScore, words = 0, 0, 0
    for tok in text:gmatch("%S+") do
        words = words + 1
        local cls = classifyWord(tok)
        if cls == true then ruScore = ruScore + 1
        elseif cls == false then enScore = enScore + 1
        end
    end
    if ruScore == 0 then return false end
    return ruScore > enScore
end

-- 1-буквенные русские слова (я, в, и, с, у, к, о, а) в EN-раскладке
local SINGLE_EN_RU_WORD = {
    z = true, d = true, b = true, c = true, e = true, r = true, j = true, f = true
}

local function isSingleEnRuWord(tok)
    local pre, ch, suf = tok:match("^([%(%\"%-]*)(%a)([%)%\"%-!%?%,%.%:%;]*)$")
    if not ch then return false end
    return SINGLE_EN_RU_WORD[ch:lower()] == true
end

local function convertSingleEnWord(tok)
    local pre, ch, suf = tok:match("^([%(%\"%-]*)(%a)([%)%\"%-!%?%,%.%:%;]*)$")
    if not ch or not SINGLE_EN_RU_WORD[ch:lower()] then return tok end
    return pre .. (EN_TO_RU[ch] or ch) .. suf
end

local function isAllCapsAcronym(tok)
    local clean = tok:gsub("[%.,;:!%?%(%)%-]+$", "")
    return #clean >= 2 and #clean <= 6 and clean:match("^[A-Z0-9]+$") ~= nil and clean:match("[A-Z]") ~= nil
end

-- Умная конверсия фразы: не портит ники (с _), @упоминания, URL, числа, аббревиатуры (RCPD) и явные EN-слова
local function smartConvertEnToRu(text)
    return (text:gsub("%S+", function(tok)
        if isUrlOrHandle(tok) or tok:match("^%d+$") or isAllCapsAcronym(tok) then
            return tok
        end
        local pure = tok:lower():gsub("[%.,;:!%?%(%)%-]+$", "")
        if EN_WHITELIST[pure] and not COMMON_RU_SET[lowerCP(convertEnToRu(pure))] then
            return tok
        end
        return convertEnToRu(tok)
    end))
end

-- Доконвертация смешанной фразы (когда часть уже на русском, а рядом застряли z/d/b или недоконверченное слово)
local function fixMixedRuEn(text)
    if not text or not hasCyrillic(text) then return text end
    return (text:gsub("%S+", function(tok)
        if hasCyrillic(tok) or isUrlOrHandle(tok) or tok:match("^%d+$") or isAllCapsAcronym(tok) then
            return tok
        end
        if isSingleEnRuWord(tok) then
            return convertSingleEnWord(tok)
        end
        if classifyWord(tok) == true then
            return convertEnToRu(tok)
        end
        return tok
    end))
end

-- =====================================================================
-- СОСТОЯНИЕ И НАСТРОЙКИ
-- =====================================================================
local settings = {
    enabled = true, digitMod = 1, maxSugg = 6, onlyTypos = false, delayMs = 0,
    alpha = 0.90, scale = 1.0, fixAfterSend = true, showDesc = true, showArgs = true,
    showNicks = true, showLayout = true, autoConvert = true, liveConvert = true,
    convertChatCmds = true
}

local commandMap, commandList = {}, {}
local aliases, binds, blacklistCmds = {}, {}, {}

local suggestions, renderSuggestions = {}, {}
local hintLines, renderHints = {}, {}
local hintKinds = {} -- "layout" | "arg"
local selectedIdx, selAnim = 1, 1.0
local lastInput, lastChangeTime, blockCharUntil, blockCharCode = "", 0, 0, nil
local primaryHintInsert = nil

local moveMode = false
local windowPosX, windowPosY = nil, nil
local overlayAlpha = 0.0
local lastFrameClock = os.clock()

local pendingLearn, pendingFix = nil, nil
local lastSentFull = nil
local menuOpen = imgui.new.bool(false)
local skipAutoConvertOnce = false

-- =====================================================================
-- СОХРАНЕНИЕ / ЗАГРУЗКА
-- =====================================================================
local function rebuildList()
    commandList = {}
    for cmd in pairs(commandMap) do commandList[#commandList + 1] = cmd end
    table.sort(commandList)
end

local function saveDatabase()
    local dir = getWorkingDirectory() .. "\\config"
    if not doesDirectoryExist(dir) then createDirectory(dir) end
    local f = io.open(CONFIG_PATH, "w")
    if not f then return end
    local ok, encoded = pcall(cjson.encode, {
        posX = windowPosX, posY = windowPosY,
        commands = commandMap, settings = settings,
        aliases = aliases, binds = binds, blacklist = blacklistCmds
    })
    if ok then f:write(encoded) end
    f:close()
end

local function loadDatabase()
    for _, cmd in ipairs(DEFAULT_COMMANDS) do commandMap[cmd] = 0 end
    local f = io.open(CONFIG_PATH, "r")
    if f then
        local content = f:read("*a"); f:close()
        local ok, data = pcall(cjson.decode, content)
        if ok and type(data) == "table" then
            local cmds = type(data.commands) == "table" and data.commands or data
            for cmd, cnt in pairs(cmds) do
                if type(cmd) == "string" and type(cnt) == "number" then
                    commandMap[cmd] = math.max(commandMap[cmd] or 0, cnt)
                end
            end
            if type(data.posX) == "number" and type(data.posY) == "number" then
                windowPosX, windowPosY = data.posX, data.posY
            end
            if type(data.settings) == "table" then
                for k, v in pairs(data.settings) do
                    if settings[k] ~= nil and type(v) == type(settings[k]) then settings[k] = v end
                end
            end
            if type(data.aliases) == "table" then aliases = data.aliases end
            if type(data.binds) == "table" then binds = data.binds end
            if type(data.blacklist) == "table" then blacklistCmds = data.blacklist end
        end
    end
    rebuildList()
end

-- =====================================================================
-- ПОИСК КОМАНД И ИГРОКОВ
-- =====================================================================
local function normalizeInput(raw)
    local out = {}
    for i = 1, #raw do
        local ch = raw:sub(i, i)
        out[#out + 1] = RU_TO_EN[ch] or ch:lower()
    end
    return table.concat(out)
end

local function damerauLevenshtein(a, b)
    local la, lb = #a, #b
    if la == 0 then return lb end
    if lb == 0 then return la end
    if math.abs(la - lb) > 3 then return 99 end
    local d = {}
    for i = 0, la do d[i] = { [0] = i } end
    for j = 0, lb do d[0][j] = j end
    for i = 1, la do
        local ai = a:byte(i)
        for j = 1, lb do
            local bj = b:byte(j)
            local cost = (ai == bj) and 0 or 1
            local best = math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost)
            if i > 1 and j > 1 and ai == b:byte(j - 1) and a:byte(i - 1) == bj then
                best = math.min(best, d[i - 2][j - 2] + 1)
            end
            d[i][j] = best
        end
    end
    return d[la][lb]
end

local function isSubsequence(needle, haystack)
    local j, nl = 1, #needle
    for i = 1, #haystack do
        if haystack:byte(i) == needle:byte(j) then
            j = j + 1
            if j > nl then return true end
        end
    end
    return false
end

local function isKnown(cmd)
    return commandMap[cmd] ~= nil or aliases[cmd] ~= nil or binds[cmd] ~= nil
end

local function findCommandMatches(query, isExactLatin, limit, allowPrefix)
    local maxDist = (#query <= 3) and 1 or ((#query <= 6) and 2 or 3)
    local scored = {}
    local function consider(cmd, desc)
        if blacklistCmds[cmd] then return end
        local score, kind, matchLen = nil, nil, 0
        if cmd == query then
            if not isExactLatin then score, kind, matchLen = 1000, "раскладка", #cmd end
        elseif cmd:sub(1, #query) == query then
            if allowPrefix then
                score, kind, matchLen = 800 - (#cmd - #query) * 5, "дополнить", #query
            end
        elseif not isExactLatin then
            local dist = damerauLevenshtein(query, cmd)
            if dist <= maxDist then
                score, kind = 600 - dist * 120 - math.abs(#cmd - #query) * 10, "опечатка"
            elseif #query >= 3 and isSubsequence(query, cmd) then
                score, kind = 300 - (#cmd - #query) * 5, "похоже"
            end
        end
        if score then
            score = score + math.min((commandMap[cmd] or 0) * 3, 60)
            scored[#scored + 1] = {
                label = "/" .. cmd, insert = "/" .. cmd .. " ", kind = kind,
                desc = desc or DESCRIPTIONS[cmd], matchLen = matchLen, score = score, cmd = cmd
            }
        end
    end
    for _, cmd in ipairs(commandList) do consider(cmd) end
    for name in pairs(binds) do if not commandMap[name] then consider(name, "бинд") end end
    table.sort(scored, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.cmd < b.cmd
    end)
    local res = {}
    for i = 1, math.min(#scored, limit) do res[i] = scored[i] end
    return res
end

local function getPlayerMatches(token)
    local res = {}
    local low = token:lower()
    for i = 0, 1003 do
        if sampIsPlayerConnected(i) then
            local nick = sampGetPlayerNickname(i)
            if nick then
                local pos = nick:lower():find(low, 1, true)
                if pos then
                    res[#res + 1] = { id = i, nick = nick, prio = (pos == 1) and 0 or 1 }
                end
            end
        end
    end
    table.sort(res, function(a, b)
        if a.prio ~= b.prio then return a.prio < b.prio end
        return a.nick < b.nick
    end)
    return res
end

-- =====================================================================
-- АНАЛИЗ ВВОДА В ЧАТЕ
-- =====================================================================
local function addHint(text, kind)
    hintLines[#hintLines + 1] = text
    hintKinds[#hintKinds + 1] = kind or "arg"
end

local function analyzeChatInput(text)
    primaryHintInsert = nil
    if not settings.showLayout or #text < 2 then return end

    if not hasCyrillic(text) then
        if shouldConvertText(text) then
            local ru = smartConvertEnToRu(text)
            if ru ~= text then
                addHint("Раскладка: " .. u8(ru), "layout")
                primaryHintInsert = ru
            end
        end
        return
    end

    -- Чистая кириллица без пробела -> проверяем, не забытая ли команда (ьуьиукы -> /members)
    if not text:find(" ", 1, true) then
        local en = convertRuToEn(text):lower()
        if en ~= text and isKnown(en) then
            addHint("Команда: /" .. en, "layout")
            primaryHintInsert = "/" .. en .. " "
        end
    end
end

local function updateSuggestions(rawInput)
    suggestions, hintLines, hintKinds = {}, {}, {}
    selectedIdx, selAnim, primaryHintInsert = 1, 1.0, nil
    if not settings.enabled or not rawInput or #rawInput < 2 then return end

    local firstChar = rawInput:sub(1, 1)

    -- Обычный чат (не команда)
    if firstChar ~= "/" and firstChar ~= "." and firstChar ~= "," then
        analyzeChatInput(rawInput)
        if #hintLines > 0 then renderHints = hintLines end
        return
    end

    local spacePos = rawInput:find(" ", 1, true)

    -- Аргументы команды (после пробела)
    if spacePos then
        local rawCmd = rawInput:sub(2, spacePos - 1)
        local cmd = normalizeInput(rawCmd)
        local rest = rawInput:sub(spacePos + 1)

        -- Если сама команда в русской раскладке (.к ghbdtn или /к ghbdtn)
        if (firstChar ~= "/" or hasCyrillic(rawCmd)) and isKnown(cmd) then
            local convRest = (settings.convertChatCmds and TEXT_CHAT_CMDS[cmd] and shouldConvertText(rest))
                and smartConvertEnToRu(rest) or rest
            addHint("Исправить: /" .. cmd .. " " .. u8(convRest), "layout")
            primaryHintInsert = "/" .. cmd .. " " .. convRest
            renderHints = hintLines
            return
        end

        if firstChar ~= "/" then return end
        local target = aliases[cmd] or cmd

        if settings.showArgs and ARGS[target] then
            addHint("/" .. target .. " " .. ARGS[target], "arg")
        end

        -- Проверка раскладки текста в чат-командах (/r ghbdtn, /vr ghbdtn, /b ghbdtn...)
        if settings.showLayout and settings.convertChatCmds and #rest >= 2 then
            if TEXT_CHAT_CMDS[target] and shouldConvertText(rest) then
                local ru = smartConvertEnToRu(rest)
                if ru ~= rest then
                    addHint("Раскладка: /" .. cmd .. " " .. u8(ru), "layout")
                    primaryHintInsert = "/" .. cmd .. " " .. ru
                end
            elseif ID_TEXT_CHAT_CMDS[target] then
                local idPart, txtPart = rest:match("^(%d+%s+)(.+)$")
                if idPart and txtPart and shouldConvertText(txtPart) then
                    local ru = smartConvertEnToRu(txtPart)
                    if ru ~= txtPart then
                        addHint("Раскладка: /" .. cmd .. " " .. idPart .. u8(ru), "layout")
                        primaryHintInsert = "/" .. cmd .. " " .. idPart .. ru
                    end
                end
            end
        end

        if settings.showNicks then
            local firstArg = rest:match("^(%d+)")
            if firstArg then
                local pid = tonumber(firstArg)
                if pid and pid <= 1003 then
                    local _, myId = sampGetPlayerIdByCharHandle(PLAYER_PED)
                    if sampIsPlayerConnected(pid) or pid == myId then
                        addHint("ID " .. pid .. " -> " .. u8(sampGetPlayerNickname(pid) or "?"), "arg")
                    else
                        addHint("ID " .. pid .. " -> не в сети", "arg")
                    end
                end
            end
            if not TEXT_CHAT_CMDS[target] then
                local before, token = rawInput:match("^(.* )([%w_%[%]%.%$@=]+)$")
                if token and #token >= 2 and not token:match("^%d+$") then
                    local players = getPlayerMatches(token)
                    for i = 1, math.min(#players, settings.maxSugg) do
                        local p = players[i]
                        suggestions[#suggestions + 1] = {
                            label = u8(p.nick) .. " [" .. p.id .. "]",
                            insert = before .. p.id .. " ",
                            kind = "игрок", matchLen = 0
                        }
                    end
                end
            end
        end
        if #suggestions > 0 then renderSuggestions = suggestions end
        if #hintLines > 0 then renderHints = hintLines end
        return
    end

    -- Ввод самой команды (до первого пробела)
    local norm = normalizeInput(rawInput)
    local query = norm:sub(2)
    if #query == 0 or query:match("^%d+$") or blacklistCmds[query] then return end

    local hadCyr = hasCyrillic(rawInput:sub(2))
    local isExactLatin = (firstChar == "/" and isKnown(query) and not hadCyr)

    if firstChar == "/" and aliases[query] then
        suggestions[1] = {
            label = "/" .. aliases[query], insert = "/" .. aliases[query] .. " ",
            kind = "алиас", desc = DESCRIPTIONS[aliases[query]], matchLen = 0
        }
    end

    if settings.onlyTypos and isExactLatin then
        if #suggestions > 0 then renderSuggestions = suggestions end
        return
    end

    local found = findCommandMatches(query, isExactLatin, settings.maxSugg, not settings.onlyTypos)
    for _, item in ipairs(found) do
        if #suggestions >= settings.maxSugg then break end
        suggestions[#suggestions + 1] = item
    end
    if #suggestions > 0 then renderSuggestions = suggestions end
end

local function applySuggestion(idx)
    local item = suggestions[idx or selectedIdx]
    if not item then return false end
    sampSetChatInputText(item.insert)
    lastInput = item.insert
    updateSuggestions(item.insert)
    lastChangeTime = os.clock()
    return true
end

local function isVisibleNow()
    if #suggestions == 0 and #hintLines == 0 then return false end
    return (os.clock() - lastChangeTime) * 1000 >= settings.delayMs
end

-- =====================================================================
-- ОТПРАВКА ЧАТА И КОМАНД (мгновенная авто-конверсия без переоткрытия чата!)
-- =====================================================================
function sampev.onSendChat(msg)
    if skipAutoConvertOnce then
        skipAutoConvertOnce = false
        return
    end
    if not settings.enabled or not settings.showLayout or not settings.autoConvert then return end
    if isKeyDown(0x10) then return end -- Shift+Enter = отправить как есть

    -- Забытая раскладка на команде (.ьуьиукы или .к ghbdtn -> /members или /r привет)
    local fc = msg:sub(1, 1)
    if (fc == "." or fc == ",") and #msg >= 2 then
        local sp = msg:find(" ", 1, true)
        local rawCmd = sp and msg:sub(2, sp - 1) or msg:sub(2)
        local rest = sp and msg:sub(sp + 1) or ""
        local enCmd = normalizeInput(rawCmd)
        if #enCmd >= 1 and isKnown(enCmd) and hasCyrillic(rawCmd) then
            local full = "/" .. enCmd
            if #rest > 0 then
                if settings.convertChatCmds and TEXT_CHAT_CMDS[enCmd] and shouldConvertText(rest) then
                    rest = smartConvertEnToRu(rest)
                end
                full = full .. " " .. rest
            end
            lua_thread.create(function()
                wait(0)
                sampProcessChatInput(full)
            end)
            return false
        end
    end

    if fc == "/" or #msg < 2 then return end

    if hasCyrillic(msg) then
        local fixed = fixMixedRuEn(msg)
        if fixed ~= msg then return { fixed } end
        return
    end

    if shouldConvertText(msg) then
        local ru = smartConvertEnToRu(msg)
        if ru ~= msg then
            return { ru }
        end
    end
end

function sampev.onSendCommand(cmd)
    if not settings.enabled then return end

    -- Проверяем, не набрана ли команда в русской раскладке (/ьуьиукы -> /members)
    local sp = cmd:find(" ", 1, true)
    local rawName = sp and cmd:sub(2, sp - 1) or cmd:sub(2)
    local rest = sp and cmd:sub(sp) or "" -- включает ведущий пробел

    if settings.showLayout and settings.autoConvert and hasCyrillic(rawName) and not isKeyDown(0x10) then
        local enCmd = normalizeInput(rawName)
        if isKnown(enCmd) then
            local newRest = rest
            if settings.convertChatCmds and #rest > 1 and TEXT_CHAT_CMDS[enCmd] then
                local body = rest:sub(2)
                if shouldConvertText(body) then newRest = " " .. smartConvertEnToRu(body) end
            end
            local fixed = "/" .. enCmd .. newRest
            lastSentFull = fixed
            return { fixed }
        end
    end

    local name = rawName:match("^([%w_]+)$")
    if not name then return end
    local lname = name:lower()

    -- Алиасы
    if aliases[lname] then
        lname = aliases[lname]
        cmd = "/" .. lname .. rest
        lastSentFull = cmd; pendingLearn = nil
        -- Продолжаем, чтобы также конвертировать раскладку текста если это чат-команда
    end

    -- Бинды
    if binds[lname] then
        local text = binds[lname]
        lua_thread.create(function()
            for line in (text .. "\n"):gmatch("(.-)\n") do
                if #line > 0 then
                    skipAutoConvertOnce = true
                    sampSendChat(u8:decode(line))
                    wait(1100)
                end
            end
        end)
        return false
    end

    -- Авто-конверсия текста внутри чат-команд (/r ghbdtn -> /r привет)
    local modified = (cmd ~= "/" .. rawName .. rest)
    if settings.showLayout and settings.autoConvert and settings.convertChatCmds and not isKeyDown(0x10) and #rest > 1 then
        local body = rest:sub(2)
        if TEXT_CHAT_CMDS[lname] then
            local ru = hasCyrillic(body) and fixMixedRuEn(body) or (shouldConvertText(body) and smartConvertEnToRu(body) or body)
            if ru ~= body then
                cmd = "/" .. lname .. " " .. ru
                modified = true
            end
        elseif ID_TEXT_CHAT_CMDS[lname] then
            local idPart, txtPart = body:match("^(%d+%s+)(.+)$")
            if idPart and txtPart then
                local ru = hasCyrillic(txtPart) and fixMixedRuEn(txtPart) or (shouldConvertText(txtPart) and smartConvertEnToRu(txtPart) or txtPart)
                if ru ~= txtPart then
                    cmd = "/" .. lname .. " " .. idPart .. ru
                    modified = true
                end
            end
        end
    end

    lastSentFull = cmd
    if #lname >= 2 and #lname <= 24 and not lname:match("^%d+$") and not blacklistCmds[lname] then
        pendingLearn = { name = lname, t = os.clock() }
    end

    if modified then return { cmd } end
end

local UNKNOWN_PATTERNS = {
    u8:decode("еизвестная команда"),
    u8:decode("акой команды не существует"),
    u8:decode("оманда не найдена")
}

function sampev.onServerMessage(color, text)
    if not lastSentFull then return end
    local isUnknown = false
    for _, p in ipairs(UNKNOWN_PATTERNS) do
        if text:find(p, 1, true) then isUnknown = true break end
    end
    if not isUnknown then return end

    local name, rest = lastSentFull:match("^/([%w_]+)(.*)$")
    lastSentFull = nil
    if not name then return end
    name = name:lower()

    if pendingLearn and pendingLearn.name == name then pendingLearn = nil end
    if commandMap[name] and not DEFAULT_SET[name] then
        commandMap[name] = nil; rebuildList(); saveDatabase()
    end

    if not settings.fixAfterSend then return end
    local found = findCommandMatches(name, false, 1, true)
    if found[1] and found[1].cmd ~= name then
        pendingFix = { text = "/" .. found[1].cmd .. rest, t = os.clock() }
        lua_thread.create(function()
            wait(0)
            chat("Может, {4DA6FF}/" .. found[1].cmd .. "{FFFFFF}? Нажми {4DA6FF}>{FFFFFF} (Ю) в течение 5 сек.")
        end)
    end
end

-- =====================================================================
-- ЖИВАЯ КОНВЕРСИЯ СЛОВА ПРИ НАЖАТИИ ПРОБЕЛА
-- =====================================================================
local function tryLiveConvertOnSpace(current)
    if not settings.enabled or not settings.showLayout or not settings.liveConvert then return false end
    if #current < 2 or isKeyDown(0x10) then return false end

    local fc = current:sub(1, 1)
    local prefix, body = "", current

    if fc == "/" then
        local sp = current:find(" ", 1, true)
        if not sp then return false end -- пока вводится сама команда, не трогаем
        local cmd = current:sub(2, sp - 1):lower()
        local target = aliases[cmd] or cmd
        if not settings.convertChatCmds then return false end
        if TEXT_CHAT_CMDS[target] then
            prefix = current:sub(1, sp)
            body = current:sub(sp + 1)
        elseif ID_TEXT_CHAT_CMDS[target] then
            local idPart, rest = current:sub(sp + 1):match("^(%d+%s+)(.+)$")
            if not idPart then return false end
            prefix = current:sub(1, sp) .. idPart
            body = rest
        else
            return false
        end
    elseif fc == "." or fc == "," then
        return false
    end

    if #body < 1 then return false end
    -- Берём последнее слово перед пробелом
    local before, lastWord = body:match("^(.*%s)(%S+)$")
    if not lastWord then before, lastWord = "", body end
    if #lastWord < 1 or hasCyrillic(lastWord) or isAllCapsAcronym(lastWord) then return false end

    -- 1) Одиночные русские слова-предлоги/местоимения (z->я, d->в, b->и, c->с, e->у, r->к, j->о, f->а)
    --    конвертируем сразу, если слева в строке уже идёт русский текст!
    if isSingleEnRuWord(lastWord) and hasCyrillic(before) then
        local ruWord = convertSingleEnWord(lastWord)
        if ruWord ~= lastWord then
            local newText = prefix .. before .. ruWord .. " "
            sampSetChatInputText(newText)
            lastInput = newText
            updateSuggestions(newText)
            return true
        end
    end

    -- 2) Обычное русское слово в EN-раскладке (+ заодно подхватываем застрявшее слева одиночное z/d/b!)
    if #lastWord >= 2 and classifyWord(lastWord) == true then
        local ruWord = convertEnToRu(lastWord)
        if ruWord ~= lastWord then
            local fixedBefore = before:gsub("(%S+)(%s+)$", function(prevTok, spc)
                if not hasCyrillic(prevTok) and isSingleEnRuWord(prevTok) then
                    return convertSingleEnWord(prevTok) .. spc
                end
                return prevTok .. spc
            end)
            local newText = prefix .. fixedBefore .. ruWord .. " "
            sampSetChatInputText(newText)
            lastInput = newText
            updateSuggestions(newText)
            return true
        end
    end
    return false
end

-- =====================================================================
-- ПЕРЕХВАТ КЛАВИШ
-- =====================================================================
local function digitIndex(wparam)
    if wparam >= 0x31 and wparam <= 0x39 then return wparam - 0x30 end
    if wparam == 0x30 then return 10 end
    return nil
end

addEventHandler("onWindowMessage", function(msg, wparam, lparam)
    if not isSampAvailable() then return end

    -- Исправление после отправки: > вне чата
    if pendingFix and msg == 0x0100 and wparam == 0xBE and not sampIsChatInputActive() and not sampIsDialogActive() then
        if os.clock() - pendingFix.t <= 5 then
            local text = pendingFix.text
            pendingFix = nil
            consumeWindowMessage(true, true)
            blockCharUntil = os.clock() + 0.15
            lua_thread.create(function()
                sampSetChatInputEnabled(true)
                wait(0)
                sampSetChatInputText(text)
            end)
            return
        else
            pendingFix = nil
        end
    end

    if not sampIsChatInputActive() then return end

    if (msg == 0x0102 or msg == 0x0106) and os.clock() < blockCharUntil then
        if blockCharCode == nil or wparam == blockCharCode then
            consumeWindowMessage(true, true)
            return
        end
    end

    -- Пробел (0x20): живая конверсия набранного EN->RU слова (ghbdtn + Space -> привет )
    if msg == 0x0100 and wparam == 0x20 then
        local cur = sampGetChatInputText() or ""
        if tryLiveConvertOnSpace(cur) then
            blockCharCode = 0x20
            blockCharUntil = os.clock() + 0.04
            consumeWindowMessage(true, true)
            return
        end
    end

    -- Tab (0x09): применить подсказку раскладки или выбранную команду
    if msg == 0x0100 and wparam == 0x09 and isVisibleNow() then
        local toInsert = primaryHintInsert
        if not toInsert and #suggestions > 0 then
            local item = suggestions[selectedIdx]
            if item then toInsert = item.insert end
        end
        if toInsert then
            sampSetChatInputText(toInsert)
            lastInput = toInsert
            blockCharCode = 0x09
            blockCharUntil = os.clock() + 0.05
            updateSuggestions(toInsert)
            lastChangeTime = os.clock()
            consumeWindowMessage(true, true)
            return
        end
    end

    if #suggestions == 0 or not isVisibleNow() then return end

    local kd  = (msg == 0x0100)
    local skd = (msg == 0x0104)

    if kd or skd then
        local di = digitIndex(wparam)
        if di and suggestions[di] then
            local ctrl = isKeyDown(0x11)
            local ok = false
            if settings.digitMod == 1 then ok = skd
            elseif settings.digitMod == 2 then ok = kd and ctrl
            else ok = kd and not ctrl end
            if ok then
                applySuggestion(di)
                blockCharCode = wparam
                blockCharUntil = os.clock() + 0.05
                consumeWindowMessage(true, true)
                return
            end
        end

        if not kd then return end

        -- < / > только для подсказок команд/игроков (не мешает вводу , и . в обычном тексте)
        if wparam == 0xBC or wparam == 0xBE then
            if applySuggestion(selectedIdx) then
                blockCharCode = nil
                blockCharUntil = os.clock() + 0.05
                consumeWindowMessage(true, true)
            end
        elseif #suggestions > 1 and wparam == 0x26 then
            selectedIdx = selectedIdx - 1
            if selectedIdx < 1 then selectedIdx = #suggestions end
            consumeWindowMessage(true, true)
        elseif #suggestions > 1 and wparam == 0x28 then
            selectedIdx = selectedIdx + 1
            if selectedIdx > #suggestions then selectedIdx = 1 end
            consumeWindowMessage(true, true)
        end
    end
end)

-- =====================================================================
-- ОТРИСОВКА ПОДСКАЗОК
-- =====================================================================
local COL_SEL   = imgui.ImVec4(0.35, 0.85, 1.00, 1.00)
local COL_TEXT  = imgui.ImVec4(0.90, 0.92, 0.96, 0.95)
local COL_DIM   = imgui.ImVec4(0.56, 0.62, 0.72, 0.90)
local COL_MATCH = imgui.ImVec4(1.00, 0.82, 0.30, 1.00)
local COL_HINT  = imgui.ImVec4(0.38, 0.90, 0.56, 0.95)
local COL_LAY   = imgui.ImVec4(1.00, 0.74, 0.28, 1.00)

imgui.OnInitialize(function()
    imgui.GetIO().IniFilename = nil
    local st = imgui.GetStyle()
    st.WindowRounding = 10
    st.FrameRounding = 6
    st.ChildRounding = 8
    st.Colors[imgui.Col.WindowBg]      = imgui.ImVec4(0.06, 0.075, 0.11, 0.96)
    st.Colors[imgui.Col.Border]        = imgui.ImVec4(0.24, 0.45, 0.80, 0.45)
    st.Colors[imgui.Col.Button]        = imgui.ImVec4(0.16, 0.34, 0.62, 0.90)
    st.Colors[imgui.Col.ButtonHovered] = imgui.ImVec4(0.22, 0.44, 0.78, 1.00)
    st.Colors[imgui.Col.FrameBg]       = imgui.ImVec4(0.12, 0.15, 0.22, 1.00)
    st.Colors[imgui.Col.CheckMark]     = COL_SEL
end)

local function drawRow(i, item)
    local keyLabel = (i == 10) and "0" or tostring(i)
    local base = (i == selectedIdx) and COL_SEL or COL_TEXT

    imgui.TextColored(COL_DIM, "[" .. keyLabel .. "]")
    imgui.SameLine()
    local label = item.label
    local ml = item.matchLen or 0
    if ml > 0 and label:sub(1, 1) == "/" then
        imgui.TextColored(COL_MATCH, label:sub(1, ml + 1))
        imgui.SameLine(0, 0)
        imgui.TextColored(base, label:sub(ml + 2))
    else
        imgui.TextColored(base, label)
    end
    imgui.SameLine()
    imgui.TextColored(COL_DIM, "[" .. item.kind .. "]")
    if settings.showDesc and item.desc then
        imgui.SameLine()
        imgui.TextColored(COL_DIM, "- " .. item.desc)
    end
end

imgui.OnFrame(
    function()
        if not isSampAvailable() then return false end
        local now = os.clock()
        local dt = math.min(math.max(now - lastFrameClock, 0.001), 0.1)
        lastFrameClock = now
        local shouldShow = moveMode or (sampIsChatInputActive() and isVisibleNow())
        local target = shouldShow and 1.0 or 0.0
        overlayAlpha = overlayAlpha + (target - overlayAlpha) * math.min(1.0, dt * (shouldShow and 12 or 16))
        selAnim = selAnim + (selectedIdx - selAnim) * math.min(1.0, dt * 18)
        if overlayAlpha < 0.01 and not shouldShow then overlayAlpha = 0.0 return false end
        return true
    end,
    function(player)
        player.HideCursor = not moveMode
        local sw, sh = getScreenResolution()
        if not windowPosX or not windowPosY then
            windowPosX, windowPosY = 35, math.floor(sh * 0.34)
        end
        imgui.SetNextWindowPos(imgui.ImVec2(windowPosX, windowPosY), moveMode and imgui.Cond.Appearing or imgui.Cond.Always)
        imgui.PushStyleVarFloat(imgui.StyleVar.Alpha, overlayAlpha)
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, 8.0)
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(11, 8))
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(0.06, 0.075, 0.11, settings.alpha))
        imgui.PushStyleColor(imgui.Col.Border, moveMode and imgui.ImVec4(0.30, 0.90, 0.45, 0.85) or imgui.ImVec4(0.28, 0.58, 0.98, 0.60))

        local flags = imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.NoResize
            + imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.AlwaysAutoResize
            + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.NoNav
        if not moveMode then flags = flags + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoInputs end

        if imgui.Begin("##CmdHelperOverlay", nil, flags) then
            imgui.SetWindowFontScale(settings.scale)
            if moveMode then
                local pos = imgui.GetWindowPos()
                windowPosX, windowPosY = math.floor(pos.x), math.floor(pos.y)
                imgui.TextColored(COL_HINT, "Перетащи окно мышкой")
                imgui.Separator()
                drawRow(1, { label="/members", kind="опечатка", desc="онлайн организации", matchLen=0 })
                drawRow(2, { label="/stats", kind="дополнить", desc="статистика", matchLen=2 })
                imgui.Separator()
                if imgui.Button("Сохранить позицию") then
                    moveMode = false; saveDatabase(); chat("Позиция сохранена!")
                end
            else
                local activeHints = (#hintLines > 0) and hintLines or ((#suggestions == 0) and renderHints or {})
                local activeList  = (#suggestions > 0) and suggestions or ((#hintLines == 0) and renderSuggestions or {})

                for i, h in ipairs(activeHints) do
                    local col = (hintKinds[i] == "layout") and COL_LAY or COL_HINT
                    imgui.TextColored(col, h)
                end

                if #activeList > 0 then
                    if #activeHints > 0 then imgui.Separator() end
                    local start = imgui.GetCursorScreenPos()
                    local lineH = imgui.GetTextLineHeightWithSpacing()
                    local wp = imgui.GetWindowPos()
                    local y = start.y + (selAnim - 1) * lineH - 1
                    imgui.GetWindowDrawList():AddRectFilled(
                        imgui.ImVec2(wp.x + 4, y),
                        imgui.ImVec2(wp.x + imgui.GetWindowWidth() - 4, y + lineH),
                        imgui.GetColorU32Vec4(imgui.ImVec4(0.25, 0.55, 0.95, 0.24 * overlayAlpha)), 4.0)
                    for i, item in ipairs(activeList) do drawRow(i, item) end
                    imgui.Separator()
                    local modName = ({ "Alt+", "Ctrl+", "" })[settings.digitMod] or ""
                    imgui.TextColored(COL_DIM, "[" .. modName .. "1-0 / Tab / < >] вставить   [Up/Down] выбор")
                elseif primaryHintInsert then
                    imgui.Separator()
                    imgui.TextColored(COL_DIM, "[Tab / Пробел] исправить   [Enter] отправить RU   [Shift+Enter] как есть")
                end
            end
        end
        imgui.End()
        imgui.PopStyleColor(2)
        imgui.PopStyleVar(3)
    end
)

-- =====================================================================
-- МЕНЮ НАСТРОЕК (/cmdhelper)
-- =====================================================================
local ui = {
    enabled=imgui.new.bool(true), onlyTypos=imgui.new.bool(false),
    fixAfterSend=imgui.new.bool(true), showDesc=imgui.new.bool(true),
    showArgs=imgui.new.bool(true), showNicks=imgui.new.bool(true),
    showLayout=imgui.new.bool(true), autoConvert=imgui.new.bool(true),
    liveConvert=imgui.new.bool(true), convertChatCmds=imgui.new.bool(true),
    digitMod=imgui.new.int(1), maxSugg=imgui.new.int(6), delayMs=imgui.new.int(0),
    alpha=imgui.new.float(0.9), scale=imgui.new.float(1.0),
    aliasFrom=imgui.new.char[32](), aliasTo=imgui.new.char[32](),
    bindName=imgui.new.char[32](), bindText=imgui.new.char[2048](),
    blInput=imgui.new.char[32]()
}

local SETTINGS_KEYS = {
    "enabled","onlyTypos","fixAfterSend","showDesc","showArgs","showNicks",
    "showLayout","autoConvert","liveConvert","convertChatCmds",
    "digitMod","maxSugg","delayMs","alpha","scale"
}

local function syncUiFromSettings()
    for _, k in ipairs(SETTINGS_KEYS) do ui[k][0] = settings[k] end
end

local function cleanName(s) return (s:gsub("^/", ""):gsub("%s", ""):lower()) end

imgui.OnFrame(
    function() return menuOpen[0] end,
    function(player)
        player.HideCursor = false
        local sw, sh = getScreenResolution()
        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh / 2), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
        imgui.SetNextWindowSize(imgui.ImVec2(580, 520), imgui.Cond.FirstUseEver)
        if imgui.Begin("CmdHelper v2.3", menuOpen) then
            local changed = false
            if imgui.BeginTabBar("##tabs") then
                if imgui.BeginTabItem("Настройки") then
                    if imgui.Checkbox("Скрипт включён", ui.enabled) then changed = true end
                    if imgui.Checkbox("Только опечатки (без автодополнения)", ui.onlyTypos) then changed = true end
                    if imgui.Checkbox("Предлагать исправление после 'неизвестной команды'", ui.fixAfterSend) then changed = true end
                    if imgui.Checkbox("Показывать описания команд", ui.showDesc) then changed = true end
                    if imgui.Checkbox("Подсказки по аргументам", ui.showArgs) then changed = true end
                    if imgui.Checkbox("Ники по ID и автодополнение ников", ui.showNicks) then changed = true end
                    imgui.Separator()
                    if imgui.Checkbox("Умная конверсия раскладки (ghbdtn -> привет)", ui.showLayout) then changed = true end
                    if imgui.Checkbox("Живая замена при нажатии Пробела", ui.liveConvert) then changed = true end
                    if imgui.Checkbox("Авто-конверсия при отправке (Enter)", ui.autoConvert) then changed = true end
                    if imgui.Checkbox("Конверсия текста в чат-командах (/r, /vr, /b, /fam...)", ui.convertChatCmds) then changed = true end
                    imgui.TextColored(COL_DIM, "Shift+Enter — отправить как есть, без автоконверсии")
                    imgui.Separator()
                    imgui.Text("Выбор варианта цифрой:")
                    if imgui.RadioButtonIntPtr("Alt + цифра", ui.digitMod, 1) then changed = true end
                    imgui.SameLine()
                    if imgui.RadioButtonIntPtr("Ctrl + цифра", ui.digitMod, 2) then changed = true end
                    imgui.SameLine()
                    if imgui.RadioButtonIntPtr("Просто цифра", ui.digitMod, 3) then changed = true end
                    imgui.Separator()
                    if imgui.SliderInt("Кол-во вариантов", ui.maxSugg, 1, 10) then changed = true end
                    if imgui.SliderInt("Задержка показа (мс)", ui.delayMs, 0, 1000) then changed = true end
                    if imgui.SliderFloat("Прозрачность фона", ui.alpha, 0.2, 1.0) then changed = true end
                    if imgui.SliderFloat("Размер шрифта", ui.scale, 0.7, 1.6) then changed = true end
                    imgui.Separator()
                    if imgui.Button("Передвинуть меню подсказок") then moveMode = true; menuOpen[0] = false end
                    imgui.EndTabItem()
                end
                if imgui.BeginTabItem("Алиасы") then
                    imgui.TextColored(COL_DIM, "Например: mb -> members. Пишешь /mb, отправляется /members")
                    imgui.PushItemWidth(120)
                    imgui.InputText("##af", ui.aliasFrom, ffi.sizeof(ui.aliasFrom))
                    imgui.SameLine() imgui.Text("->") imgui.SameLine()
                    imgui.InputText("##at", ui.aliasTo, ffi.sizeof(ui.aliasTo))
                    imgui.PopItemWidth() imgui.SameLine()
                    if imgui.Button("Добавить##alias") then
                        local a, t = cleanName(ffi.string(ui.aliasFrom)), cleanName(ffi.string(ui.aliasTo))
                        if #a > 0 and #t > 0 and a ~= t then
                            aliases[a] = t; ui.aliasFrom[0], ui.aliasTo[0] = 0, 0; saveDatabase()
                        end
                    end
                    imgui.Separator()
                    for a, t in pairs(aliases) do
                        if imgui.SmallButton("X##al_" .. a) then aliases[a] = nil saveDatabase() break end
                        imgui.SameLine() imgui.Text("/" .. a .. "  ->  /" .. t)
                    end
                    imgui.EndTabItem()
                end
                if imgui.BeginTabItem("Бинды") then
                    imgui.TextColored(COL_DIM, "Команда без / и текст (каждая строка отдельно, пауза 1.1с)")
                    imgui.PushItemWidth(150)
                    imgui.InputText("Команда##bn", ui.bindName, ffi.sizeof(ui.bindName))
                    imgui.PopItemWidth()
                    imgui.InputTextMultiline("##bt", ui.bindText, ffi.sizeof(ui.bindText), imgui.ImVec2(-1, 90))
                    if imgui.Button("Сохранить бинд") then
                        local n = cleanName(ffi.string(ui.bindName))
                        local txt = ffi.string(ui.bindText)
                        if #n > 0 and #txt > 0 then
                            binds[n] = txt; ui.bindName[0], ui.bindText[0] = 0, 0; saveDatabase()
                        end
                    end
                    imgui.Separator()
                    for n, txt in pairs(binds) do
                        if imgui.SmallButton("X##bd_" .. n) then binds[n] = nil saveDatabase() break end
                        imgui.SameLine()
                        if imgui.SmallButton("Ред.##be_" .. n) then
                            imgui.StrCopy(ui.bindName, n)
                            imgui.StrCopy(ui.bindText, txt)
                        end
                        imgui.SameLine()
                        imgui.Text("/" .. n .. ":  " .. (txt:gsub("\n", " | ")):sub(1, 60))
                    end
                    imgui.EndTabItem()
                end
                if imgui.BeginTabItem("Чёрный список") then
                    imgui.TextColored(COL_DIM, "Эти команды не будут исправляться и предлагаться")
                    imgui.PushItemWidth(150)
                    imgui.InputText("##bl", ui.blInput, ffi.sizeof(ui.blInput))
                    imgui.PopItemWidth() imgui.SameLine()
                    if imgui.Button("Добавить##bl") then
                        local n = cleanName(ffi.string(ui.blInput))
                        if #n > 0 then blacklistCmds[n] = true ui.blInput[0] = 0 saveDatabase() end
                    end
                    imgui.Separator()
                    for n in pairs(blacklistCmds) do
                        if imgui.SmallButton("X##bl_" .. n) then blacklistCmds[n] = nil saveDatabase() break end
                        imgui.SameLine() imgui.Text("/" .. n)
                    end
                    imgui.EndTabItem()
                end
                if imgui.BeginTabItem("Выученные") then
                    if imgui.Button("Сбросить все выученные") then
                        for cmd in pairs(commandMap) do
                            if DEFAULT_SET[cmd] then commandMap[cmd] = 0 else commandMap[cmd] = nil end
                        end
                        rebuildList(); saveDatabase()
                    end
                    imgui.Separator()
                    for _, cmd in ipairs(commandList) do
                        if not DEFAULT_SET[cmd] then
                            if imgui.SmallButton("X##lr_" .. cmd) then
                                commandMap[cmd] = nil; rebuildList(); saveDatabase(); break
                            end
                            imgui.SameLine() imgui.Text("/" .. cmd .. "  (" .. tostring(commandMap[cmd]) .. ")")
                        end
                    end
                    imgui.EndTabItem()
                end
                imgui.EndTabBar()
            end
            if changed then
                for _, k in ipairs(SETTINGS_KEYS) do settings[k] = ui[k][0] end
                saveDatabase()
                lastInput = ""
            end
        end
        imgui.End()
    end
)

-- =====================================================================
-- MAIN
-- =====================================================================
function main()
    while not isSampAvailable() do wait(100) end
    loadDatabase()
    syncUiFromSettings()

    sampRegisterChatCommand("cmdhelper", function()
        syncUiFromSettings()
        menuOpen[0] = not menuOpen[0]
    end)
    sampRegisterChatCommand("cmdpos", function()
        moveMode = not moveMode
        if moveMode then
            chat("Перетащи окно мышкой и нажми {4DA6FF}Сохранить позицию{FFFFFF} (или снова /cmdpos).")
        else
            saveDatabase(); chat("Позиция сохранена!")
        end
    end)
    sampRegisterChatCommand("cmdalias", function(arg)
        local a, t = arg:match("^%s*/?(%S+)%s+/?(%S+)")
        if a and t then
            aliases[a:lower()] = t:lower(); saveDatabase()
            chat("Алиас {4DA6FF}/" .. a:lower() .. "{FFFFFF} -> {4DA6FF}/" .. t:lower())
        else
            chat("Использование: /cmdalias [алиас] [команда]")
        end
    end)
    sampRegisterChatCommand("tr", function(arg)
        if not arg or #arg == 0 then
            chat("Использование: /tr <текст> — проверить конверсию раскладки")
            return
        end
        local ru = smartConvertEnToRu(arg)
        local will = shouldConvertText(arg)
        chat("Вход: " .. u8(arg) .. "  ->  RU: " .. u8(ru) .. "  | Авто-замена: " .. (will and "{55EE88}ДА" or "{EE6666}НЕТ"))
    end)
    sampRegisterChatCommand("lay", function(arg)
        if not arg or #arg == 0 then chat("Использование: /lay <текст>") return end
        skipAutoConvertOnce = true
        sampSendChat(smartConvertEnToRu(arg))
    end)
    sampRegisterChatCommand("layen", function(arg)
        if not arg or #arg == 0 then chat("Использование: /layen <текст>") return end
        skipAutoConvertOnce = true
        sampSendChat(convertRuToEn(arg))
    end)

    chat("v2.3 загружен. Настройки: {4DA6FF}/cmdhelper")

    while true do
        wait(20)

        -- Обучение на успешных командах
        if pendingLearn and os.clock() - pendingLearn.t > 1.5 then
            local n = pendingLearn.name
            pendingLearn = nil
            if commandMap[n] == nil then
                commandMap[n] = 1; rebuildList()
            else
                commandMap[n] = commandMap[n] + 1
            end
            saveDatabase()
        end
        if pendingFix and os.clock() - pendingFix.t > 5 then pendingFix = nil end

        if sampIsChatInputActive() then
            local current = sampGetChatInputText() or ""
            if current ~= lastInput then
                lastInput = current
                lastChangeTime = os.clock()
                updateSuggestions(current)
            end
        elseif #suggestions > 0 or #hintLines > 0 or lastInput ~= "" then
            suggestions, hintLines, hintKinds = {}, {}, {}
            primaryHintInsert = nil
            selectedIdx = 1
            lastInput = ""
        end
    end
end
