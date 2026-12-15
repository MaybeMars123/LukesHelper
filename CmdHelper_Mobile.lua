script_name("CmdHelper Mobile")
script_author("Antigravity")
script_version("2.3-mobile")

local imgui    = require("mimgui")
local encoding = require("encoding")
local sampev   = require("samp.events")
local ffi      = require("ffi")

local function optReq(name)
    local ok, mod = pcall(require, name)
    return ok and mod or nil
end

local jsonLib = optReq("cjson") or optReq("dkjson") or optReq("json")

encoding.default = "CP1251"
local u8 = encoding.UTF8

local ROOT = getWorkingDirectory()
local SEP  = ROOT:find("/", 1, true) and "/" or "\\"
local CONFIG_PATH = ROOT .. SEP .. "config" .. SEP .. "CmdHelper_Mobile.json"

local function chat(text)
    if sampAddChatMessage then
        pcall(sampAddChatMessage, u8:decode("{4DA6FF}[CmdHelper Mobile]{FFFFFF} " .. text), -1)
    end
end

local function mobScale(userScale)
    local base = (type(MONET_DPI_SCALE) == "number" and MONET_DPI_SCALE > 0.5) and MONET_DPI_SCALE or 1.0
    if base == 1.0 and getScreenResolution then
        local sw = select(1, getScreenResolution()) or 1280
        if sw >= 2000 then base = 1.25 elseif sw >= 1600 then base = 1.10 end
    end
    return math.max(0.75, math.min(1.80, base * (userScale or 1.0)))
end

-- =====================================================================
-- БАЗА КОМАНД ARIZONA RP + LUKE'S HELPER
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
    "find","pfind","afind","z","frisk","take","ticket","writeticket","unmask","bot","bk","taser","agenda",
    "giveplate","heal","cure","medcard","recept","givelic","lic","news","live","edit","adlist","mask",
    "armour","usedrugs","usemed","eat","drink","smoke","anim","anims","dance","sit","lay","hi","kiss",
    "hug","shake","fish","sellfish","craft","getguns","sellgun","dropgun","q","quit","rec","recon","re",
    "hud","fontsize","pagesize","timestamp","headmove","dl","fpslimit","fogdist","st","sw","weather",
    "settime","afk","sleep","vc","vicecity","style","pol","lfast","phdock","phstop","ctime","autosport",
    "delo","cmdhelper"
}

local TEXT_CHAT_CMDS = {
    r = true, rb = true, f = true, fb = true, b = true, n = true, s = true,
    m = true, megaphone = true, vr = true, fam = true, j = true, jb = true,
    al = true, gd = true, d = true, gov = true, c = true,
    me = true, ["do"] = true, try = true, todo = true,
    report = true, rep = true, ad = true
}
local ID_TEXT_CHAT_CMDS = { w = true, sms = true }

local DESCRIPTIONS = {
    members="онлайн организации", stats="статистика", mn="главное меню", mm="главное меню",
    gps="навигатор", report="репорт админу", rep="репорт админу", time="время", id="ID игрока",
    phone="телефон", sms="SMS", inv="инвентарь", pay="передать деньги", trade="обмен",
    me="действие от 1 лица", ["do"]="описание от 3 лица", try="попытка", todo="реплика + действие",
    s="крикнуть", b="OOC чат", n="OOC чат", w="шёпот", r="рация", rb="OOC рация",
    f="чат фракции", fb="OOC фракции", d="деп. рация", gov="гос. новости", vr="VIP чат",
    fam="семейный чат", m="мегафон", cars="мой транспорт", lock="закрыть т/с", key="ключи",
    engine="двигатель", lights="фары", fillcar="заправить", repcar="починить", park="припарковать",
    eject="выкинуть из т/с", pull="вытащить из т/с", lmenu="меню лидера", invite="принять",
    uninvite="уволить", giverank="ранг", fwarn="выговор", unfwarn="снять выговор",
    cuff="наручники", uncuff="снять наручники", gotome="вести за собой", ungotome="отпустить",
    incar="посадить в т/с", arrest="арест КПЗ", su="розыск", unsu="понизить розыск",
    clear="снять розыск", wanted="розыск список", pursuit="погоня", find="найти игрока",
    pfind="авто /find", frisk="обыск", take="изъять", ticket="штраф", writeticket="штраф",
    unmask="снять маску", taser="тайзер", style="режим Sport/Comfort", pol="Luke's Helper",
    lfast="Лидер Фаст-меню", phdock="тач-док", phstop="стоп RP", ctime="часы + /time",
    autosport="авто-Sport", cmdhelper="настройки CmdHelper"
}

local ARGS = {
    invite="[id]", uninvite="[id] [причина]", giverank="[id] [ранг]", fwarn="[id] [причина]",
    unfwarn="[id]", cuff="[id]", uncuff="[id]", gotome="[id]", ungotome="[id]",
    arrest="[id]", su="[id] [уровень] [причина]", clear="[id]", find="[id]", pfind="[id]",
    pursuit="[id]", z="[id]", frisk="[id]", take="[id]", ticket="[id] [сумма] [причина]",
    writeticket="[id] [сумма] [причина]", unmask="[id]", pay="[id] [сумма]", trade="[id]",
    showpass="[id]", showlic="[id]", showmc="[id]", showbadge="[id]", eject="[id]",
    pull="[id]", incar="[id] [место]", w="[id] [текст]", sms="[номер] [текст]"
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

local RU_VOWEL_BYTES = {
    [224]=true,[229]=true,[184]=true,[232]=true,[238]=true,
    [243]=true,[251]=true,[253]=true,[254]=true,[255]=true
}
local RU_BAD_START = { [252]=true, [250]=true, [251]=true }
local SINGLE_EN_RU = { z=true, d=true, b=true, c=true, e=true, r=true, j=true, f=true }

local EN_WHITELIST = {}
for _, w in ipairs({
    "ok","okay","go","gg","wp","gl","hf","afk","dm","db","mg","rp","nonrp","nrp","sk","tk","pg","rk","ck",
    "qq","bb","ku","hi","hello","hey","bye","yes","no","bro","dude","man","pls","plz","please","thx","ty",
    "thanks","sry","sorry","lol","kek","xd","omg","wtf","idk","brb","ez","vip","adm","admin","admins",
    "id","lvl","hp","ap","lv","ls","sf","vc","lspd","sfpd","lvpd","rcsd","rcpd","fbi","swat","gov","cnn",
    "lsmc","sfmc","lvmc","lsa","sfa","msp","pd","mvd","code","fps","ping","ban","warn","jail","mute",
    "kick","report","rep","trade","pay","biz","car","cars","house","vr","arizona","kingman","discord",
    "tg","vk","youtube","gps","hud","samp","fraps","obs","pvp","npc","bot","lag","bug","fix","top","pro",
    "sos","help","stop","wait","fast","full","all","min","max","buy","sell","price","spawn","tp","re",
    "rec","off","on","good","bad","nice","cool","cop","cops","police","cmd","test","check","ready",
    "the","and","you","for","are","not","with","this","that","from","have","just","like","what","when",
    "where","who","why","how","can","will","get","got","let","see","now","here","there","time","work"
}) do EN_WHITELIST[w] = true end

local COMMON_RU_SET = {}
for _, w in ipairs({
    "я","в","и","к","с","у","о","а","не","на","но","да","ну","ты","он","мы","вы","то","до","по","за",
    "из","от","об","же","ли","бы","ни","че","чо","чё","хз","спс","пж","пжл","привет","прив","здарова",
    "здоров","пока","как","что","где","кто","когда","куда","почему","зачем","так","там","тут","здесь",
    "уже","еще","ещё","есть","нет","был","была","были","буду","будет","иди","иду","стой","жди","дай",
    "давай","можно","нельзя","надо","нужно","хочу","могу","знаю","понял","понятно","ясно","спасибо",
    "извини","прости","сорян","хорошо","плохо","норм","нормально","круто","класс","супер","стоп","дела",
    "брат","друг","чел","всем","все","всё","это","мой","твой","наш","ваш","очень","просто","только",
    "даже","если","или","потому","чтобы","сейчас","щас","ща","потом","сегодня","завтра","тоже","опять",
    "всегда","ничего","никто","сколько","много","мало","больше","меньше","лучше","быстро","скоро",
    "рядом","далеко","дом","машина","авто","деньги","цена","купить","продать","обмен","торг","розыск",
    "штраф","паспорт","обыск","арест","полиция","помоги","помощь","админ","репорт","жалоба","варн",
    "бан","мут","кпз","фракция","ранг","лидер","зам","инвайт","собес","строй","патруль","рация",
    "оружие","броник","маска","аптечка","ключ","открой","закрой","сядь","выходи","поехали","гоу",
    "лагает","краш","пинг","фпс","дискорд","форум","скрипт","хелпер","команда","чат","блин","ладно",
    "точно","конечно","может","вроде","типа","короче","вообще","прям","реально","хаха","пожалуйста",
    "здравствуйте","добрый","день","вечер","утро","ночи","документы","права","сотрудник"
}) do COMMON_RU_SET[u8:decode(w)] = true end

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
        if b and ((b >= 192 and b <= 255) or b == 168 or b == 184) then return true end
    end
    return false
end

local function isUrlOrHandle(tok)
    if tok:find("_", 1, true) or tok:sub(1, 1) == "@" or tok:find("://", 1, true) then return true end
    local low = tok:lower()
    if low:find("%.gg") or low:find("%.com") or low:find("%.ru") or low:find("%.net") or low:find("www%.") then return true end
    if tok:match("%a/%a") then return true end
    return false
end

local function isAllCapsAcronym(tok)
    local clean = tok:gsub("[%.,;:!%?%(%)%-]+$", "")
    return #clean >= 2 and #clean <= 6 and clean:match("^[A-Z0-9]+$") ~= nil and clean:match("[A-Z]") ~= nil
end

local function classifyWord(token)
    if isUrlOrHandle(token) then return nil end
    local core = token:match("^[%(%\"%-!%?]*([^%(%\"%-!%?]+)[%)%\"%-!%?]*$") or token
    if #core == 0 or core:match("^[%d%p]+$") then return nil end
    local pureAlpha = core:lower():gsub("[%.,;:!%?]+$", "")
    if EN_WHITELIST[pureAlpha] then return false end

    local ru = convertEnToRu(core)
    local ruLow = lowerCP(ru)
    if #ruLow >= 2 and COMMON_RU_SET[ruLow] then return true end
    if #core < 3 then return nil end

    if core:find("[%[%];',%.`~{}:<>\"]") then
        local fb = ruLow:byte(1)
        if fb and not RU_BAD_START[fb] then
            for i = 1, #ruLow do if RU_VOWEL_BYTES[ruLow:byte(i)] then return true end end
        end
    end

    local enLetters = core:lower():gsub("[^a-z]", "")
    if #enLetters < 3 then return nil end
    local enVowels, maxCons, curCons = 0, 0, 0
    for i = 1, #enLetters do
        if enLetters:sub(i, i):match("[aeiou]") then enVowels = enVowels + 1; curCons = 0
        else curCons = curCons + 1; if curCons > maxCons then maxCons = curCons end end
    end
    local ruVowels = 0
    for i = 1, #ruLow do if RU_VOWEL_BYTES[ruLow:byte(i)] then ruVowels = ruVowels + 1 end end
    local fb = ruLow:byte(1)
    local ruValidStart = fb and not RU_BAD_START[fb]

    if enVowels / #enLetters >= 0.25 and maxCons <= 3 and ruVowels <= enVowels then return false end
    if ruValidStart and ruVowels >= 1 and (ruVowels / #ruLow) >= 0.18 then
        if enVowels == 0 then return true end
        if (enVowels / #enLetters) < 0.20 and ruVowels > enVowels then return true end
        if maxCons >= 4 and ruVowels >= enVowels then return true end
    end
    return nil
end

local function shouldConvertText(text)
    if not text or #text < 2 or hasCyrillic(text) then return false end
    local ruScore, enScore = 0, 0
    for tok in text:gmatch("%S+") do
        local cls = classifyWord(tok)
        if cls == true then ruScore = ruScore + 1 elseif cls == false then enScore = enScore + 1 end
    end
    return ruScore > 0 and ruScore > enScore
end

local function smartConvertEnToRu(text)
    return (text:gsub("%S+", function(tok)
        if isUrlOrHandle(tok) or tok:match("^%d+$") or isAllCapsAcronym(tok) then return tok end
        local pure = tok:lower():gsub("[%.,;:!%?%(%)%-]+$", "")
        if EN_WHITELIST[pure] and not COMMON_RU_SET[lowerCP(convertEnToRu(pure))] then return tok end
        return convertEnToRu(tok)
    end))
end

local function fixMixedRuEn(text)
    if not text or not hasCyrillic(text) then return text end
    return (text:gsub("%S+", function(tok)
        if hasCyrillic(tok) or isUrlOrHandle(tok) or tok:match("^%d+$") or isAllCapsAcronym(tok) then return tok end
        local pre, ch, suf = tok:match("^([%(%\"%-]*)(%a)([%)%\"%-!%?%,%.%:%;]*)$")
        if ch and SINGLE_EN_RU[ch:lower()] then return pre .. (EN_TO_RU[ch] or ch) .. suf end
        if classifyWord(tok) == true then return convertEnToRu(tok) end
        return tok
    end))
end

-- =====================================================================
-- СОСТОЯНИЕ И НАСТРОЙКИ
-- =====================================================================
local settings = {
    enabled = true,
    showTouchBar = true,
    autoFixCmdOnSend = true,
    autoConvertLayout = true,
    convertChatCmds = true,
    showDesc = true,
    showArgs = true,
    maxSugg = 5,
    scale = 1.0,
    alpha = 0.92,
    lockBar = false,
}

local commandMap, commandList = {}, {}
local aliases = {}
local suggestions, hintText, hintInsert = {}, "", nil
local lastInput = ""
local menuOpen = imgui.new.bool(false)
local ui = {
    enabled           = imgui.new.bool(true),
    showTouchBar      = imgui.new.bool(true),
    autoFixCmdOnSend  = imgui.new.bool(true),
    autoConvertLayout = imgui.new.bool(true),
    convertChatCmds   = imgui.new.bool(true),
    showDesc          = imgui.new.bool(true),
    showArgs          = imgui.new.bool(true),
    lockBar           = imgui.new.bool(false),
    maxSugg           = imgui.new.int(5),
    scale             = imgui.new.float(1.0),
    alpha             = imgui.new.float(0.92),
    addCmdBuf         = imgui.new.char[48](),
    aliasFromBuf      = imgui.new.char[32](),
    aliasToBuf        = imgui.new.char[32](),
}

local function rebuildList()
    commandList = {}
    for cmd in pairs(commandMap) do commandList[#commandList + 1] = cmd end
    table.sort(commandList)
end

local function syncUi()
    ui.enabled[0]           = settings.enabled
    ui.showTouchBar[0]      = settings.showTouchBar
    ui.autoFixCmdOnSend[0]  = settings.autoFixCmdOnSend
    ui.autoConvertLayout[0] = settings.autoConvertLayout
    ui.convertChatCmds[0]   = settings.convertChatCmds
    ui.showDesc[0]          = settings.showDesc
    ui.showArgs[0]          = settings.showArgs
    ui.lockBar[0]           = settings.lockBar
    ui.maxSugg[0]           = settings.maxSugg
    ui.scale[0]             = settings.scale
    ui.alpha[0]             = settings.alpha
end

local function saveDatabase()
    if not jsonLib then return end
    local dir = ROOT .. SEP .. "config"
    if not doesDirectoryExist(dir) then createDirectory(dir) end
    local f = io.open(CONFIG_PATH, "w")
    if not f then return end
    local ok, encoded = pcall(jsonLib.encode, { commands = commandMap, settings = settings, aliases = aliases })
    if ok and type(encoded) == "string" then f:write(encoded) end
    f:close()
end

local function loadDatabase()
    for _, cmd in ipairs(DEFAULT_COMMANDS) do commandMap[cmd] = 0 end
    local f = io.open(CONFIG_PATH, "r")
    if f and jsonLib then
        local content = f:read("*a"); f:close()
        local ok, data = pcall(jsonLib.decode, content)
        if ok and type(data) == "table" then
            if type(data.commands) == "table" then
                for cmd, cnt in pairs(data.commands) do
                    if type(cmd) == "string" and type(cnt) == "number" then
                        commandMap[cmd] = math.max(commandMap[cmd] or 0, cnt)
                    end
                end
            end
            if type(data.settings) == "table" then
                for k, v in pairs(data.settings) do
                    if settings[k] ~= nil and type(v) == type(settings[k]) then settings[k] = v end
                end
            end
            if type(data.aliases) == "table" then aliases = data.aliases end
        end
    elseif f then
        f:close()
    end
    rebuildList()
    syncUi()
end

-- =====================================================================
-- ПОИСК КОМАНД И ОПЕЧАТОК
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

local function isKnown(cmd)
    return commandMap[cmd] ~= nil or aliases[cmd] ~= nil
end

local function findCommandMatches(query, isExactLatin, limit, allowPrefix)
    local maxDist = (#query <= 3) and 1 or ((#query <= 6) and 2 or 3)
    local scored = {}
    for _, cmd in ipairs(commandList) do
        local score, kind, dist = nil, nil, 99
        if cmd == query then
            if not isExactLatin then score, kind, dist = 1000, "раскладка", 0 end
        elseif allowPrefix and cmd:sub(1, #query) == query then
            score, kind, dist = 800 - (#cmd - #query) * 5, "дополнить", 0
        elseif not isExactLatin then
            dist = damerauLevenshtein(query, cmd)
            if dist <= maxDist then
                score, kind = 600 - dist * 120 - math.abs(#cmd - #query) * 10, "опечатка"
            end
        end
        if score then
            score = score + math.min((commandMap[cmd] or 0) * 3, 60)
            scored[#scored + 1] = {
                cmd = cmd, label = "/" .. cmd, insert = "/" .. cmd .. " ",
                desc = DESCRIPTIONS[cmd], kind = kind, dist = dist, score = score
            }
        end
    end
    table.sort(scored, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.cmd < b.cmd
    end)
    local res = {}
    for i = 1, math.min(#scored, limit) do res[i] = scored[i] end
    return res
end

local function updateSuggestions(rawInput)
    suggestions, hintText, hintInsert = {}, "", nil
    if not settings.enabled or not rawInput or #rawInput < 2 then return end

    local firstChar = rawInput:sub(1, 1)
    if firstChar ~= "/" and firstChar ~= "." and firstChar ~= "," then
        if settings.autoConvertLayout then
            if not hasCyrillic(rawInput) and shouldConvertText(rawInput) then
                local ru = smartConvertEnToRu(rawInput)
                if ru ~= rawInput then hintText = "Раскладка: " .. u8(ru); hintInsert = ru end
            elseif hasCyrillic(rawInput) then
                if not rawInput:find(" ", 1, true) then
                    local en = convertRuToEn(rawInput):lower()
                    if en ~= rawInput and isKnown(en) then
                        hintText = "Команда: /" .. en; hintInsert = "/" .. en .. " "
                    end
                else
                    local fixed = fixMixedRuEn(rawInput)
                    if fixed ~= rawInput then hintText = "Исправить: " .. u8(fixed); hintInsert = fixed end
                end
            end
        end
        return
    end

    local spacePos = rawInput:find(" ", 1, true)
    if spacePos then
        local rawCmd = rawInput:sub(2, spacePos - 1)
        local cmd = normalizeInput(rawCmd)
        local rest = rawInput:sub(spacePos + 1)
        if (firstChar ~= "/" or hasCyrillic(rawCmd)) and isKnown(cmd) then
            local target = aliases[cmd] or cmd
            local convRest = (settings.convertChatCmds and TEXT_CHAT_CMDS[target] and shouldConvertText(rest))
                and smartConvertEnToRu(rest) or rest
            hintText = "Команда: /" .. target .. " " .. u8(convRest)
            hintInsert = "/" .. target .. " " .. convRest
            return
        end
        if firstChar ~= "/" then return end
        local target = aliases[cmd] or cmd
        if settings.showArgs and ARGS[target] then
            hintText = "/" .. target .. " " .. ARGS[target]
        end
        if settings.autoConvertLayout and settings.convertChatCmds and #rest >= 2 then
            if TEXT_CHAT_CMDS[target] then
                local fixed = hasCyrillic(rest) and fixMixedRuEn(rest) or (shouldConvertText(rest) and smartConvertEnToRu(rest) or rest)
                if fixed ~= rest then hintText = "Раскладка: /" .. cmd .. " " .. u8(fixed); hintInsert = "/" .. cmd .. " " .. fixed end
            elseif ID_TEXT_CHAT_CMDS[target] then
                local idPart, txtPart = rest:match("^(%d+%s+)(.+)$")
                if idPart and txtPart then
                    local fixed = hasCyrillic(txtPart) and fixMixedRuEn(txtPart) or (shouldConvertText(txtPart) and smartConvertEnToRu(txtPart) or txtPart)
                    if fixed ~= txtPart then hintText = "Раскладка: /" .. cmd .. " " .. idPart .. u8(fixed); hintInsert = "/" .. cmd .. " " .. idPart .. fixed end
                end
            end
        end
        return
    end

    local rawCmd = rawInput:sub(2)
    if #rawCmd == 0 then return end
    local norm = normalizeInput(rawCmd)
    local isExactLatin = (firstChar == "/") and (not hasCyrillic(rawCmd)) and isKnown(norm)
    suggestions = findCommandMatches(norm, isExactLatin, settings.maxSugg or 5, true)
    if #suggestions > 0 and firstChar ~= "/" and suggestions[1].cmd == norm then
        hintText = "Исправить: /" .. norm
        hintInsert = "/" .. norm .. " "
    end
end

-- =====================================================================
-- АВТОИСПРАВЛЕНИЕ ПРИ ОТПРАВКЕ (SAMPEV)
-- =====================================================================
function sampev.onSendChat(msg)
    local ok, res = pcall(function()
        if not settings.enabled or not msg or #msg < 2 then return nil end
        local first = msg:sub(1, 1)
        if (first == "." or first == ",") and #msg >= 3 then
            local rawCmd, rest = msg:match("^[%.,](%S+)%s*(.*)$")
            if rawCmd then
                local norm = normalizeInput(rawCmd)
                if isKnown(norm) then
                    local target = aliases[norm] or norm
                    local convRest = rest or ""
                    if settings.convertChatCmds and TEXT_CHAT_CMDS[target] and #convRest >= 2 then
                        convRest = hasCyrillic(convRest) and fixMixedRuEn(convRest) or (shouldConvertText(convRest) and smartConvertEnToRu(convRest) or convRest)
                    end
                    local full = "/" .. target .. (#convRest > 0 and (" " .. convRest) or "")
                    sampSendChat(full)
                    return false
                end
            end
        end
        if settings.autoConvertLayout then
            local converted = msg
            if not hasCyrillic(msg) and shouldConvertText(msg) then
                converted = smartConvertEnToRu(msg)
            elseif hasCyrillic(msg) then
                converted = fixMixedRuEn(msg)
            end
            if converted ~= msg then return { converted } end
        end
        return nil
    end)
    if ok and res ~= nil then return res end
end

function sampev.onSendCommand(cmdLine)
    local ok, res = pcall(function()
        if not settings.enabled or not cmdLine or cmdLine:sub(1, 1) ~= "/" then return nil end
        local rawCmd, rest = cmdLine:match("^/(%S+)%s*(.*)$")
        if not rawCmd or #rawCmd == 0 then return nil end
        rest = rest or ""
        local norm = normalizeInput(rawCmd)

        -- 1. Алиас
        if aliases[norm] then
            local target = aliases[norm]
            commandMap[target] = (commandMap[target] or 0) + 1
            return { "/" .. target .. (#rest > 0 and (" " .. rest) or "") }
        end

        -- 2. Команда в русской раскладке (/ьуьиукы -> /members)
        if hasCyrillic(rawCmd) and isKnown(norm) then
            commandMap[norm] = (commandMap[norm] or 0) + 1
            local convRest = rest
            if settings.convertChatCmds and TEXT_CHAT_CMDS[norm] and #convRest >= 2 then
                convRest = hasCyrillic(convRest) and fixMixedRuEn(convRest) or (shouldConvertText(convRest) and smartConvertEnToRu(convRest) or convRest)
            end
            return { "/" .. norm .. (#convRest > 0 and (" " .. convRest) or "") }
        end

        -- 3. Автоисправление явной опечатки при отправке (/mmebers -> /members)
        if settings.autoFixCmdOnSend and not isKnown(norm) and #norm >= 4 then
            local matches = findCommandMatches(norm, false, 1, false)
            if matches[1] and matches[1].dist and matches[1].dist <= 1 then
                local fixed = matches[1].cmd
                commandMap[fixed] = (commandMap[fixed] or 0) + 1
                chat("Исправлено: {8A93A5}/" .. norm .. "{FFFFFF} -> {4DA6FF}/" .. fixed)
                return { "/" .. fixed .. (#rest > 0 and (" " .. rest) or "") }
            end
        end

        -- 4. Запоминаем частоту известной команды + раскладка текста в чат-командах
        if commandMap[norm] ~= nil then
            commandMap[norm] = (commandMap[norm] or 0) + 1
        end
        if settings.autoConvertLayout and settings.convertChatCmds and #rest >= 2 then
            if TEXT_CHAT_CMDS[norm] then
                local fixed = hasCyrillic(rest) and fixMixedRuEn(rest) or (shouldConvertText(rest) and smartConvertEnToRu(rest) or rest)
                if fixed ~= rest then return { "/" .. norm .. " " .. fixed } end
            elseif ID_TEXT_CHAT_CMDS[norm] then
                local idPart, txtPart = rest:match("^(%d+%s+)(.+)$")
                if idPart and txtPart then
                    local fixed = hasCyrillic(txtPart) and fixMixedRuEn(txtPart) or (shouldConvertText(txtPart) and smartConvertEnToRu(txtPart) or txtPart)
                    if fixed ~= txtPart then return { "/" .. norm .. " " .. idPart .. fixed } end
                end
            end
        end
        return nil
    end)
    if ok and res ~= nil then return res end
end

-- =====================================================================
-- ТАЧ-ПАНЕЛЬ ПОДСКАЗОК НАД ЧАТОМ (1 ТАП = ВСТАВИТЬ КОМАНДУ)
-- =====================================================================
imgui.OnInitialize(function()
    imgui.GetIO().IniFilename = nil
    local st = imgui.GetStyle()
    st.WindowRounding = 10
    st.FrameRounding = 7
    st.ItemSpacing = imgui.ImVec2(6, 6)
    st.FramePadding = imgui.ImVec2(10, 6)
    st.TouchExtraPadding = imgui.ImVec2(4, 4)
    st.Colors[imgui.Col.WindowBg]      = imgui.ImVec4(0.072, 0.080, 0.096, 0.94)
    st.Colors[imgui.Col.Border]        = imgui.ImVec4(1.00, 1.00, 1.00, 0.10)
    st.Colors[imgui.Col.Button]        = imgui.ImVec4(0.145, 0.165, 0.205, 0.96)
    st.Colors[imgui.Col.ButtonHovered] = imgui.ImVec4(0.22, 0.44, 0.80, 0.96)
    st.Colors[imgui.Col.ButtonActive]  = imgui.ImVec4(0.24, 0.52, 0.96, 1.00)
    st.Colors[imgui.Col.Text]          = imgui.ImVec4(0.94, 0.95, 0.98, 1.00)
end)

imgui.OnFrame(
    function()
        if not isSampAvailable() or not settings.enabled or not settings.showTouchBar then return false end
        if not sampIsChatInputActive() then
            if lastInput ~= "" then lastInput = ""; suggestions = {}; hintText = ""; hintInsert = nil end
            return false
        end
        local cur = sampGetChatInputText() or ""
        if cur ~= lastInput then
            lastInput = cur
            updateSuggestions(cur)
        end
        return (#suggestions > 0) or (#hintText > 0)
    end,
    function(player)
        player.HideCursor = false
        player.LockPlayer = false
        local sw, sh = getScreenResolution()
        local S = mobScale(settings.scale)

        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, math.floor(sh * 0.26)), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.0))
        imgui.PushStyleVarFloat(imgui.StyleVar.Alpha, settings.alpha or 0.92)
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(8, 7))
        local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.AlwaysAutoResize + imgui.WindowFlags.NoFocusOnAppearing
        if settings.lockBar then flags = flags + imgui.WindowFlags.NoMove end

        if imgui.Begin("##CmdHelperMobBar", nil, flags) then
            imgui.SetWindowFontScale(S * 0.92)
            local bh = math.max(32, math.floor(32 * S))

            if #hintText > 0 then
                if hintInsert then
                    imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.16, 0.46, 0.86, 0.95))
                    if imgui.Button(hintText .. "##cm_hint", imgui.ImVec2(0, bh)) then
                        sampSetChatInputText(hintInsert)
                        lastInput = hintInsert
                        updateSuggestions(hintInsert)
                    end
                    imgui.PopStyleColor(1)
                else
                    imgui.TextColored(imgui.ImVec4(0.65, 0.72, 0.84, 1.0), hintText)
                end
            end

            for i, item in ipairs(suggestions) do
                if i > 1 then imgui.SameLine(0, 6) end
                local lbl = item.label
                if settings.showDesc and item.desc then lbl = lbl .. " (" .. item.desc .. ")" end
                local isFirst = (i == 1 and (item.kind == "опечатка" or item.kind == "раскладка"))
                if isFirst then imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.18, 0.48, 0.88, 0.95)) end
                if imgui.Button(lbl .. "##cm_s" .. i, imgui.ImVec2(0, bh)) then
                    sampSetChatInputText(item.insert)
                    lastInput = item.insert
                    updateSuggestions(item.insert)
                end
                if isFirst then imgui.PopStyleColor(1) end
            end
        end
        imgui.End()
        imgui.PopStyleVar(2)
    end
)

-- =====================================================================
-- ОКНО НАСТРОЕК (/cmdhelper)
-- =====================================================================
imgui.OnFrame(
    function() return isSampAvailable() and menuOpen[0] end,
    function(player)
        player.HideCursor = false
        local sw, sh = getScreenResolution()
        local S = mobScale(settings.scale)
        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh / 2), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
        imgui.SetNextWindowSize(imgui.ImVec2(math.min(math.floor(sw * 0.86), math.floor(460 * S)), 0), imgui.Cond.Always)

        if imgui.Begin("CmdHelper Mobile v2.3##cm_set", menuOpen, imgui.WindowFlags.NoCollapse + imgui.WindowFlags.AlwaysAutoResize) then
            imgui.SetWindowFontScale(S * 0.95)
            local ch = false
            if imgui.Checkbox("Включить CmdHelper Mobile", ui.enabled) then ch = true end
            if imgui.Checkbox("Панель тач-подсказок над чатом", ui.showTouchBar) then ch = true end
            if imgui.Checkbox("Авто-исправлять опечатки команд (/mmebers -> /members)", ui.autoFixCmdOnSend) then ch = true end
            if imgui.Checkbox("Авто-раскладка EN->RU при отправке (ghbdtn -> привет)", ui.autoConvertLayout) then ch = true end
            if imgui.Checkbox("Авто-раскладка в чат-командах (/r, /b, /vr, /me...)", ui.convertChatCmds) then ch = true end
            if imgui.Checkbox("Показывать описания команд", ui.showDesc) then ch = true end
            if imgui.Checkbox("Показывать подсказки аргументов", ui.showArgs) then ch = true end
            if imgui.Checkbox("Закрепить панель подсказок (не двигать)", ui.lockBar) then ch = true end
            if imgui.SliderInt("Макс. подсказок", ui.maxSugg, 2, 8) then ch = true end
            if imgui.SliderFloat("Масштаб", ui.scale, 0.75, 1.50) then ch = true end
            if imgui.SliderFloat("Прозрачность", ui.alpha, 0.50, 1.00) then ch = true end
            if ch then
                settings.enabled           = ui.enabled[0]
                settings.showTouchBar      = ui.showTouchBar[0]
                settings.autoFixCmdOnSend  = ui.autoFixCmdOnSend[0]
                settings.autoConvertLayout = ui.autoConvertLayout[0]
                settings.convertChatCmds   = ui.convertChatCmds[0]
                settings.showDesc          = ui.showDesc[0]
                settings.showArgs          = ui.showArgs[0]
                settings.lockBar           = ui.lockBar[0]
                settings.maxSugg           = ui.maxSugg[0]
                settings.scale             = ui.scale[0]
                settings.alpha             = ui.alpha[0]
                saveDatabase()
            end

            imgui.Separator()
            imgui.Text("Добавить свою команду в словарь:")
            imgui.PushItemWidth(-100)
            imgui.InputTextWithHint("##addcmd", "Например: mycmd (без /)", ui.addCmdBuf, ffi.sizeof(ui.addCmdBuf))
            imgui.PopItemWidth()
            imgui.SameLine(0, 6)
            if imgui.Button("Добавить##addc", imgui.ImVec2(90, 0)) then
                local c = ffi.string(ui.addCmdBuf):gsub("^/", ""):gsub("%s+", ""):lower()
                if #c >= 2 then
                    commandMap[c] = (commandMap[c] or 0) + 1
                    rebuildList(); saveDatabase()
                    ffi.copy(ui.addCmdBuf, "")
                    chat("Команда {4DA6FF}/" .. c .. "{FFFFFF} добавлена в словарь.")
                end
            end

            imgui.Separator()
            imgui.Text("Сокращение (алиас): /короткая -> /полная")
            imgui.PushItemWidth(110)
            imgui.InputTextWithHint("##alfrom", "mb", ui.aliasFromBuf, ffi.sizeof(ui.aliasFromBuf))
            imgui.PopItemWidth()
            imgui.SameLine(0, 6)
            imgui.PushItemWidth(130)
            imgui.InputTextWithHint("##alto", "members", ui.aliasToBuf, ffi.sizeof(ui.aliasToBuf))
            imgui.PopItemWidth()
            imgui.SameLine(0, 6)
            if imgui.Button("Создать##aladd", imgui.ImVec2(-1, 0)) then
                local a = ffi.string(ui.aliasFromBuf):gsub("^/", ""):gsub("%s+", ""):lower()
                local b = ffi.string(ui.aliasToBuf):gsub("^/", ""):gsub("%s+", ""):lower()
                if #a >= 1 and #b >= 1 then
                    aliases[a] = b; saveDatabase()
                    ffi.copy(ui.aliasFromBuf, ""); ffi.copy(ui.aliasToBuf, "")
                    chat("Алиас: {4DA6FF}/" .. a .. "{FFFFFF} -> {4DA6FF}/" .. b)
                end
            end
        end
        imgui.End()
    end
)

EXPORTS = {
    canToggle = function() return true end,
    getToggle = function() return menuOpen[0] end,
    toggle = function() menuOpen[0] = not menuOpen[0] end,
}

function main()
    while not isSampAvailable() do wait(100) end
    loadDatabase()
    sampRegisterChatCommand("cmdhelper", function()
        menuOpen[0] = not menuOpen[0]
    end)
    chat("v2.3-mobile загружен! {4DA6FF}/cmdhelper{FFFFFF} — настройки.")
    while true do wait(500) end
end
