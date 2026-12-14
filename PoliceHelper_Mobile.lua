script_name("Luke's Helper Mobile")
script_author("Antigravity")
script_version("4.6-mobile")

local imgui    = require("mimgui")
local encoding = require("encoding")
local sampev   = require("samp.events")
local ffi      = require("ffi")

local function optReq(name)
    local ok, mod = pcall(require, name)
    return ok and mod or nil
end
local cjson  = optReq("cjson")
local fa     = optReq("fAwesome6")
local lfs    = optReq("lfs")
local bitlib = optReq("bit")

encoding.default = "CP1251"
local u8 = encoding.UTF8

local ROOT = getWorkingDirectory()
local IS_MOBILE = (MONET_VERSION ~= nil) or (NEOM_VERSION ~= nil) or (NEO_VERSION ~= nil) or (ROOT:sub(1, 1) == "/")
local SEP = IS_MOBILE and "/" or "\\"
local CONFIG_PATH = ROOT .. SEP .. "config" .. SEP .. "PoliceHelperMobile.json"
local DATA_DIR = ROOT .. SEP .. "PoliceHelper" .. SEP .. "data" .. SEP
local BG_DIR = ROOT .. SEP .. "PoliceHelper" .. SEP .. "backgrounds" .. SEP

local function jsonEncode(tbl)
    if encodeJson then return pcall(encodeJson, tbl) end
    if cjson then return pcall(cjson.encode, tbl) end
    return false, "no json"
end

local function jsonDecode(str)
    if decodeJson then return pcall(decodeJson, str) end
    if cjson then return pcall(cjson.decode, str) end
    return false, "no json"
end

local function safeSetClipboard(cpStr)
    if setClipboardText then pcall(setClipboardText, cpStr) end
end

local function chat(text)
    sampAddChatMessage(u8:decode("{4DA6FF}[Luke's Helper Mobile]{FFFFFF} " .. text), -1)
end

local function ic(name)
    if fa and fa[name] then return fa[name] .. " " end
    return ""
end

local function icOnly(name)
    if fa and fa[name] then return fa[name] end
    return ""
end

-- =====================================================================
-- TOAST-УВЕДОМЛЕНИЯ (плавные карточки справа снизу)
-- =====================================================================
local toasts = {} -- { title, msg, kind ("info"|"ok"|"warn"|"alert"), t, dur }

local function notify(title, msg, kind, dur)
    toasts[#toasts + 1] = {
        title = title or "PoliceHelper",
        msg = msg or "",
        kind = kind or "info",
        t = os.clock(),
        dur = dur or 4.5
    }
    if #toasts > 5 then table.remove(toasts, 1) end
end

-- =====================================================================
-- СЕРВЕРА (для таблиц УК / ПДД)
-- =====================================================================
local SERVERS = {
    { "Phoenix", "01" }, { "Tucson", "02" }, { "Scottdale", "03" }, { "Chandler", "04" },
    { "Brainburg", "05" }, { "SaintRose", "06" }, { "Mesa", "07" }, { "Red Rock", "08" },
    { "Yuma", "09" }, { "Surprise", "10" }, { "Prescott", "11" }, { "Glendale", "12" },
    { "Kingman", "13" }, { "Winslow", "14" }, { "Payson", "15" }, { "Gilbert", "16" },
    { "Show Low", "17" }, { "Casa Grande", "18" }, { "Page", "19" }, { "Sun City", "20" },
    { "Queen Creek", "21" }, { "Sedona", "22" }, { "Holiday", "23" }, { "Wednesday", "24" },
    { "Yava", "25" }, { "Faraway", "26" }, { "Bumble Bee", "27" }, { "Christmas", "28" },
    { "Mirage", "29" }, { "Love", "30" }, { "Drake", "31" }, { "Space", "32" }, { "Home", "33" },
    { "Mobile III", "103" }, { "Mobile II", "102" }, { "Mobile I", "101" }, { "Vice City", "200" },
}

local function detectServer()
    local ok, name = pcall(sampGetCurrentServerName)
    if not ok or not name then return nil end
    name = name:gsub("%-", " ")
    for _, s in ipairs(SERVERS) do
        if name:find(s[1], 1, true) then return s[2], s[1] end
    end
    return nil
end

-- =====================================================================
-- НАЗВАНИЯ КЛАВИШ (для персональных хоткеев в Редакторе)
-- =====================================================================
local VK_NAMES = {
    [0x08]="Backspace", [0x09]="Tab", [0x0D]="Enter", [0x14]="Caps", [0x20]="Space",
    [0x21]="PgUp", [0x22]="PgDn", [0x23]="End", [0x24]="Home", [0x2D]="Ins", [0x2E]="Del",
    [0xBA]=";", [0xBB]="=", [0xBC]=",", [0xBD]="-", [0xBE]=".", [0xBF]="/", [0xC0]="`",
    [0xDB]="[", [0xDC]="\\", [0xDD]="]", [0xDE]="'"
}
for i = 0, 9 do VK_NAMES[0x30 + i] = tostring(i) end
for i = 0, 25 do VK_NAMES[0x41 + i] = string.char(65 + i) end
for i = 0, 9 do VK_NAMES[0x60 + i] = "Num" .. i end
for i = 1, 12 do VK_NAMES[0x6F + i] = "F" .. i end

local function formatHotkey(hk)
    if type(hk) ~= "table" or not hk.key or hk.key == 0 then return "Нет" end
    local parts = {}
    if hk.ctrl then parts[#parts + 1] = "Ctrl" end
    if hk.alt then parts[#parts + 1] = "Alt" end
    if hk.shift then parts[#parts + 1] = "Shift" end
    parts[#parts + 1] = VK_NAMES[hk.key] or ("VK" .. hk.key)
    return table.concat(parts, "+")
end

-- =====================================================================
-- КАТЕГОРИИ БИНДОВ И ОТЫГРОВКИ ПО УМОЛЧАНИЮ
-- =====================================================================
local ACTION_CATEGORIES = {
    { id = "all",     label = "Все",         icon = "BOLT" },
    { id = "arrest",  label = "Задержание",  icon = "USER_POLICE" },
    { id = "search",  label = "Обыск",       icon = "MAGNIFYING_GLASS" },
    { id = "traffic", label = "Транспорт",   icon = "CAR" },
    { id = "wanted",  label = "Розыск/База", icon = "GAVEL" },
    { id = "radio",   label = "Мегафон/РП",  icon = "BULLHORN" },
    { id = "custom",  label = "Свои",        icon = "PEN_TO_SQUARE" },
}

local function catLabel(cid)
    for _, c in ipairs(ACTION_CATEGORIES) do
        if c.id == cid then return c.label end
    end
    return "Свои"
end

local function A(cmd, desc, args, fast, cat, text)
    return { cmd = cmd, desc = desc, args = args, fast = fast, cat = cat or "custom", text = text, hotkey = nil }
end

local DEFAULT_ACTIONS = {
    A("zd", "Приветствие", "", false, "radio", [[
Здравствуйте, я {rank} {ru_name}, {tag}.
Чем могу вам помочь?]]),

    A("pas", "Запрос документов", "{id}", true, "arrest", [[
Здравствуйте, {tag}, я {rank} {ru_name}.
/do На груди жетон сотрудника, справа нашивка с фамилией.
/me достал{sex} удостоверение из кармана и раскрыл{sex} его
/showbadge {id}
Прошу предъявить документ, удостоверяющий личность.
/n @{nick}, введите /showpass {my_id}]]),

    A("fara", "Отпечаток на фаре (10-55)", "", false, "traffic", [[
/me коснул{sex}ся левой задней фары {car}
/do Отпечаток пальца оставлен на левой фаре транспортного средства.]]),

    A("t", "Достать тайзер", "", false, "arrest", [[
/me снял{sex} электрошокер с тактического пояса
/taser]]),

    A("cf", "Надеть наручники", "{id}", true, "arrest", [[
/do Наручники на тактическом поясе.
/todo Не двигайтесь, я надену наручники*снимая наручники с пояса
/cuff {id}]]),

    A("gc", "Наручники и вести за собой", "{id}", false, "arrest", [[
/do Наручники на тактическом поясе.
/todo Не двигайтесь, я надену наручники*снимая наручники с пояса
/cuff {id}
/me крепко взял{sex} задержанного за руки и повёл{sex} за собой
/gotome {id}
/do Задержанный идёт в конвое.]]),

    A("uf", "Снять наручники", "{id}", true, "arrest", [[
/do На тактическом поясе ключи от наручников.
/me взял{sex} ключи и провернул{sex} замок наручников
/uncuff {id}
/todo Ваши руки свободны*убирая ключи на пояс]]),

    A("gtm", "Вести за собой", "{id}", true, "arrest", [[
/me крепко взял{sex} задержанного за руки
/gotome {id}
/do Задержанный идёт в конвое.]]),

    A("ugtm", "Перестать вести за собой", "{id}", true, "arrest", [[
/me отпустил{sex} руки задержанного
/ungotome {id}]]),

    A("frl", "Первичный обыск", "", false, "search", [[
Сейчас я проверю наличие оружия и острых предметов, не двигайтесь.
/me прощупывает тело и карманы задержанного]]),

    A("fr", "Полный обыск", "{id}", true, "search", [[
/do Резиновые перчатки на тактическом поясе.
/todo Сейчас я обыщу вас на наличие запрещённых предметов*надевая перчатки
/me прощупывает тело и карманы задержанного
/me достаёт из карманов все вещи и внимательно их осматривает
/frisk {id}
/me снимает перчатки и убирает их на пояс]]),

    A("tk", "Изъять предметы", "{id}", true, "search", [[
/do В подсумке небольшой зип-пакет.
/me достаёт зип-пакет и кладёт в него изъятые предметы
/take {id}
/do Изъятые предметы в зип-пакете.]]),

    A("inc", "Посадить в транспорт", "{id} {arg}", false, "traffic", [[
/me открывает заднюю дверь служебного транспорта
/todo Наклоните голову, здесь дверь*сажая задержанного в транспорт
/incar {id} {arg}
/me закрывает дверь транспорта]]),

    A("ej", "Высадить из транспорта", "{id}", true, "traffic", [[
/me открывает дверь транспорта
/me помогает человеку выйти из транспорта
/eject {id}
/me закрывает дверь транспорта]]),

    A("pl", "Вытащить из его транспорта", "{id}", true, "traffic", [[
/me резким ударом дубинки разбивает стекло транспорта
/pull {id}
/me вытаскивает человека из транспорта]]),

    A("arr", "Арестовать (в участке)", "", true, "arrest", [[
/me включает бортовой компьютер и вводит код доступа
/me заполняет протокол задержания
/do Протокол задержания заполнен.
/me вызывает по рации дежурный наряд и передаёт задержанного
/arrest]]),

    A("su", "Выдать розыск", "{id} {number} {arg}", false, "wanted", [[
/me достал{sex} КПК и открыл{sex} базу данных преступников
/me вносит изменения в базу данных
/su {id} {number} {arg}
/todo Отлично, преступник в розыске*убирая КПК]]),

    A("fsu", "Запросить розыск по рации", "{id} {number} {arg}", false, "wanted", [[
/do Рация на тактическом поясе.
/me достал{sex} рацию и связался с диспетчером
/r {callsign} на CONTROL. Прошу объявить в розыск {number} степени дело N{id}. Причина: {arg}]]),

    A("unsu", "Понизить розыск", "{id} {number} {arg}", false, "wanted", [[
/me достал{sex} КПК и открыл{sex} базу данных преступников
/me найдя дело N{id}, вносит изменения
/unsu {id} {number} {arg}]]),

    A("clr", "Снять розыск", "{id}", false, "wanted", [[
/me достаёт КПК и открывает базу данных преступников
/me найдя дело N{id}, вносит изменения
/clear {id}
/do Дело N{id} больше не числится в розыске.]]),

    A("fd", "Найти игрока по базе", "{id}", false, "wanted", [[
/me достал{sex} КПК и открыл{sex} дело гражданина N{id}
/me нажал{sex} кнопку GPS-отслеживания
/find {id}]]),

    A("prs", "Погоня за преступником", "{id}", false, "wanted", [[
/me достал{sex} КПК и открыл{sex} дело преступника N{id}
/me включил{sex} GPS-отслеживание цели
/pursuit {id}]]),

    A("z", "Метка преступника (/z)", "{id}", false, "arrest", [[
/z {id}]]),

    A("ts", "Выписать штраф", "{id} {number} {arg}", false, "traffic", [[
/do Планшет в кармане формы.
/me достаёт планшет и вносит данные в базу штрафов
/writeticket {id} {number} {arg}
/todo Оплатите штраф*убирая планшет в карман]]),

    A("mr", "Права Миранды", "", false, "radio", [[
Вы имеете право хранить молчание.
Всё, что вы скажете, может быть использовано против вас в суде.
Вы имеете право на один телефонный звонок.
Ваш адвокат может присутствовать при допросе.
Если вы не можете оплатить адвоката, он будет предоставлен государством.
Вам ясны ваши права?]]),

    A("um", "Снять маску", "{id}", true, "search", [[
/do Задержанный в маске.
/me стягивает балаклаву с головы задержанного
/unmask {id}]]),

    A("bt", "Изъять скрепки у игрока (взлом наручников)", "{id}", true, "search", [[
/me заметил{sex}, что задержанный пытается взломать наручники скрепкой
/bot {id}
/todo Что вы себе позволяете?!*изымая скрепки]]),

    A("agenda", "Выдача повестки игроку", "{id}", true, "wanted", [[
/do В папке с документами ручка и пустой бланк повестки.
/me достаёт ручку и заполняет все поля бланка повестки
/me ставит на повестку штамп и печать {tag}
/todo Не забудьте явиться по указанному адресу и времени*передавая повестку
/agenda {id}]]),

    A("ss", "Кричалка", "", false, "radio", [[
/s Всем поднять руки вверх, работает {tag}!]]),

    A("55", "Остановка 10-55 (мегафон)", "", false, "traffic", [[
/r {callsign} на CONTROL. Провожу 10-55 в районе {zone}, CODE 4.
/m Водитель {car}, внимание! Говорит {tag}!
/m Снизьте скорость и прижмитесь к обочине.
/m После остановки заглушите двигатель и не выходите из транспорта.
/m В случае неподчинения вы будете объявлены в розыск!]]),

    A("66", "Остановка 10-66 (мегафон)", "", false, "traffic", [[
/r {callsign} на CONTROL. Провожу 10-66 в районе {zone}, CODE 3!
/m Водитель {car}, внимание! Говорит {tag}!
/m Немедленно прижмитесь к обочине!
/m В случае неподчинения по вам будет открыт огонь!]]),

    A("bk", "Запрос подкрепления", "", false, "radio", [[
/me достал{sex} КПК и отправил{sex} координаты в базу данных {tag}
/bk 10-20
/r {callsign} на CONTROL. Срочно нужна помощь, район {zone}, отправил{sex} координаты!]]),

    A("camon", "Включить бодикамеру", "", false, "radio", [[
/do К форме прикреплена боди-камера.
/me нажал{sex} кнопку записи на боди-камере
/do Боди-камера включена и ведёт запись.]]),

    A("camoff", "Выключить бодикамеру", "", false, "radio", [[
/me нажал{sex} кнопку остановки записи на боди-камере
/do Боди-камера выключена.]]),

    A("siren", "Мигалки вкл/выкл", "", false, "traffic", [[
{siren}]]),
}

local DEFAULT_CAT_BY_CMD = {}
for _, da in ipairs(DEFAULT_ACTIONS) do DEFAULT_CAT_BY_CMD[da.cmd] = da.cat end

local DEFAULT_RADIO = {
    "/r {callsign}: патрулирую район {zone}, обстановка спокойная.",
    "/r {callsign}: остановил подозреваемого в районе {zone}, нужна поддержка.",
    "/r {callsign}: веду погоню, район {zone}. Прошу подкрепление!",
    "/r {callsign}: задержанный доставляется в участок.",
    "/r {callsign}: 10-4, принял.",
    "/r {callsign}: 10-20, нахожусь в районе {zone}.",
    "/d [{tag}] - [ВСЕ]: прошу подкрепление в районе {zone}!",
}

local DEP_MY_TAGS  = { "[ЛСПД]", "[СФПД]", "[ЛВПД]", "[РКШД]", "[СВАТ]", "[ФБР]", "[МЮ]", "[ПД]" }
local DEP_DST_TAGS = { "[ВСЕ]", "[МЮ]", "[МО]", "[МЗ]", "[ПРАВО]", "[ЦЛ]", "[СМИ]", "[ФБР]", "[ЛСПД]", "[СФПД]", "[ЛВПД]", "[РКШД]", "[СВАТ]", "[ЛСа]", "[СФа]", "[ТСР]" }

-- Типы и статусы патрулей (LAPD / Arizona RP стандарты)
local PATROL_TYPES = {
    { code = "LINCOLN", label = "LINCOLN — Одиночный патруль" },
    { code = "ADAM",    label = "ADAM — Парный патруль (2 офицера)" },
    { code = "MARY",    label = "MARY — Мотопатруль" },
    { code = "AIR",     label = "AIR — Воздушный патруль (вертолёт)" },
    { code = "HENRY",   label = "HENRY — Скоростной перехватчик (HSU)" },
    { code = "DAVID",   label = "DAVID — Тактическая группа / SWAT" },
    { code = "KING",    label = "KING — Детективный / скрытый патруль" },
    { code = "EDWARD",  label = "EDWARD — Трафик-юнит / эвакуатор" },
    { code = "FOOT",    label = "FOOT — Пеший патруль / пост" },
}

local PATROL_STATUSES = {
    { code = "CODE 4", label = "CODE 4 (Доступен)",       col = "ok" },
    { code = "10-55",  label = "10-55 (Трафик-стоп)",     col = "gold" },
    { code = "10-66",  label = "10-66 (Повыш. риск)",     col = "warn" },
    { code = "CODE 3", label = "CODE 3 (Погоня / вызов)", col = "bad" },
    { code = "10-15",  label = "10-15 (Конвой)",          col = "acc" },
    { code = "10-6",   label = "10-6 (Занят)",            col = "dim" },
    { code = "POST",   label = "ПОСТ / КПП",              col = "acc" },
}

-- =====================================================================
-- ТЕМЫ ОФОРМЛЕНИЯ + КАСТОМНЫЙ ДИЗАЙН
-- =====================================================================
local THEMES = {
    [1] = {
        name = "Native Dark",
        accent = { 0.24, 0.52, 0.96 }, bg = { 0.072, 0.080, 0.096 }
    },
    [2] = {
        name = "Crimson",
        accent = { 0.86, 0.26, 0.32 }, bg = { 0.082, 0.068, 0.074 }
    },
    [3] = {
        name = "Emerald",
        accent = { 0.18, 0.74, 0.52 }, bg = { 0.064, 0.084, 0.078 }
    },
    [4] = {
        name = "Amber",
        accent = { 0.90, 0.66, 0.24 }, bg = { 0.084, 0.078, 0.066 }
    },
    [5] = {
        name = "Violet",
        accent = { 0.60, 0.40, 0.94 }, bg = { 0.076, 0.070, 0.098 }
    },
    [6] = {
        name = "Mono",
        accent = { 0.76, 0.80, 0.86 }, bg = { 0.070, 0.074, 0.082 }
    },
}

local GRAD_MODES = {
    [0] = "Off",
    [1] = "Custom Gradient",
    [2] = "Rainbow",
}

local GRAD_PRESETS = {
    { name = "Cyber",  c1 = { 0.16, 0.62, 1.00 }, c2 = { 0.78, 0.24, 0.98 } },
    { name = "Police", c1 = { 0.14, 0.48, 1.00 }, c2 = { 0.96, 0.20, 0.28 } },
    { name = "Sunset", c1 = { 0.98, 0.64, 0.18 }, c2 = { 0.92, 0.24, 0.58 } },
    { name = "Aqua",   c1 = { 0.12, 0.84, 0.68 }, c2 = { 0.22, 0.48, 0.98 } },
}

local BG_ANIM_MODES = {
    [0] = "None",
    [1] = "Lightbar Glow",
    [2] = "GTA City Lights",
    [3] = "Police Radar",
    [4] = "Night Highway",
    [5] = "Night Rain",
    [6] = "Custom GIF / Image",
    [7] = "Black Fire",
}

local C_BG_MAIN    = imgui.ImVec4(0.072, 0.080, 0.096, 0.96)
local C_BG_SIDEBAR = imgui.ImVec4(0.088, 0.098, 0.118, 1.00)
local C_BG_CARD    = imgui.ImVec4(0.110, 0.122, 0.148, 1.00)
local C_BG_CARD_HV = imgui.ImVec4(0.148, 0.166, 0.202, 1.00)
local C_BTN        = imgui.ImVec4(0.142, 0.158, 0.194, 0.96)
local C_BTN_HOV    = imgui.ImVec4(0.192, 0.214, 0.262, 1.00)
local C_BTN_ACT    = imgui.ImVec4(0.14, 0.30, 0.56, 1.00)
local C_BORDER     = imgui.ImVec4(1.00, 1.00, 1.00, 0.09)
local C_ACCENT     = imgui.ImVec4(0.24, 0.52, 0.96, 1.00)
local C_ACCENT_LT  = imgui.ImVec4(0.44, 0.70, 1.00, 1.00)
local C_GRAD1      = imgui.ImVec4(0.24, 0.52, 0.96, 1.00)
local C_GRAD2      = imgui.ImVec4(0.44, 0.70, 1.00, 1.00)
local C_GOLD       = imgui.ImVec4(0.920, 0.720, 0.300, 1.00)
local C_OK         = imgui.ImVec4(0.260, 0.800, 0.520, 1.00)
local C_WARN       = imgui.ImVec4(0.940, 0.640, 0.240, 1.00)
local C_BAD        = imgui.ImVec4(0.900, 0.340, 0.360, 1.00)
local C_TEXT       = imgui.ImVec4(0.935, 0.948, 0.972, 1.00)
local C_DIM        = imgui.ImVec4(0.550, 0.595, 0.675, 1.00)

-- =====================================================================
-- СОСТОЯНИЕ И НАСТРОЙКИ
-- =====================================================================
local settings = {
    rp = true, delayMs = 1000, hotkeys = false, autoNearest = true,
    server = "auto", sex = "", ruName = "", rank = "Сотрудник", tag = "ЛСПД", callsign = "Офицер",
    aimMode = false, aimHud = false, aimMarker = true, aimMaxDist = 20, aimHoldSec = 6, aimHudPos = 2,
    touchTarget = true, touchHoldSec = 0.50, targetFastPill = true, targetPillX = 0.72, targetPillY = 0.72,
    screenBtnsEnabled = true,
    patrolHud = false, patrolRemind = true, patrolRemindMin = 10,
    patrolType = "LINCOLN", patrolUnitNum = "10", patrolPartner = "", patrolStatus = "CODE 4",
    patrolAutoReport = false, patrolHudZone = true, patrolHudStats = true, patrolHudPartner = true, patrolHudTarget = true,
    rpGun = false, pieMenu = true,
    theme = 1, depMyTag = "[ЛСПД]", depDstTag = "[МЮ]", depClosed = false, depAutoTag = false, depSafe = true,
    radioIntercept = true, zTimerHud = true,
    -- Кастомизация интерфейса (спокойный нативный стиль по умолчанию)
    accentR = 0.24, accentG = 0.52, accentB = 0.96,
    bgR = 0.072, bgG = 0.080, bgB = 0.096,
    uiAlpha = 0.96, hudAlpha = 0.88, uiRounding = 10, uiScale = 1.0, uiBorder = 1.0, actionCols = 2,
    -- Градиент-перелив
    gradMode = 0, grad1R = 0.16, grad1G = 0.62, grad1B = 1.00,
    grad2R = 0.78, grad2G = 0.24, grad2B = 0.98, gradSpeed = 1.0,
    -- Живой фон / Гифка
    bgAnimMode = 0, bgAnimAlpha = 0.42, bgAnimSpeed = 1.0, bgCustomFile = "",
    -- Умный RP-чат
    rpChat = true, rpChatAutoRoute = true, rpChatAntiMg = true, rpChatStripSmiles = true,
    -- Мобильный тач-док и авто-функции
    dockEnabled = true, dockLock = false, dockVertical = false, dockWizardBtn = false, dockPieBtn = true,
    autoSport = true,
    autoFindSec = 7, autoFindPauseNear = true, autoFindHideChat = false,
    -- Размеры окон (% экрана)
    winW = 90, winH = 86, quickSize = 78,
    menuIcons = true,
    updateUrl = "https://raw.githubusercontent.com/MaybeMars123/LukesHelper/main/PoliceHelper_Mobile.lua"
}

local actions = {}
local radio = {}
local notes = {
    { title = "Ориентировки", text = "Сюда можно записывать номера авто, приметы и ID подозреваемых." },
    { title = "Памятка", text = "Не забывай /ctime при докладах и арестах для отчёта!" }
}
local SMART = {
    dossier = {},
    searchBuf = imgui.new.char[64](),
    noteBuf = imgui.new.char[256](),
    selectedNick = "",
    wizardMode = 1,
    step1055 = 0,
    step1066 = 0,
    lastSendTime = 0,
    pursuit = { active = false, targetId = -1, targetNick = "", lastZone = "", lastPing = 0 },
    autoSport = { lastCar = nil, enterCar = nil, enterAt = 0, pending = false, tries = 0, ts = 0 },
    autoFind  = { active = false, id = -1, nick = "", lastSend = 0, nextAt = 0, pausedNear = false, count = 0, suppressUntil = 0 },
    focusMenuSetTab = false,
    focusScreenBtnsTab = false,
    screenBtns = {},
    editScreenBtns = false,
    pieOpen = imgui.new.bool(false),
    pieSubGrp = 0,
    pieConfig = {},
    touchHold = { active = false, pid = -1, startX = 0, startY = 0, curX = 0, curY = 0, startT = 0, triggered = false },
    sbEditor = { cmd = "cuff", labelBuf = imgui.new.char[48](), icon = "LOCK", w = imgui.new.int(96), h = imgui.new.int(44), alpha = imgui.new.float(0.88) },
    sbNeedResetPos = {},
    pillNeedResetPos = false,
}

do
    SMART.ICON_CATALOG = {
        { "USER_POLICE",          "Офицер" },
        { "BADGE_SHERIFF",        "Жетон" },
        { "SHIELD",               "Щит / Арест" },
        { "ID_CARD",              "Документы / Паспорт" },
        { "FINGERPRINT",          "Отпечаток" },
        { "LOCK",                 "Наручники / Замок" },
        { "UNLOCK",               "Снять наручники" },
        { "USER_LOCK",            "Конвой / Наручники" },
        { "PERSON_WALKING",       "Вести за собой" },
        { "LINK_SLASH",           "Отпустить" },
        { "BOLT",                 "Тайзер / Быстро" },
        { "GUN",                  "Оружие" },
        { "CROSSHAIRS",           "Цель / Погоня" },
        { "MAGNIFYING_GLASS",     "Обыск / Поиск" },
        { "HAND",                 "Первичный обыск" },
        { "HAND_FIST",            "Изъять предметы" },
        { "MASK",                 "Снять маску" },
        { "KEY",                  "Ключи / Скрепки" },
        { "CAR",                  "Авто / Патруль" },
        { "CAR_SIDE",             "Вытащить из авто" },
        { "RIGHT_TO_BRACKET",     "Посадить в авто" },
        { "RIGHT_FROM_BRACKET",   "Высадить из авто" },
        { "SIREN_ON",             "Мигалки" },
        { "TRAFFIC_LIGHT",        "10-55 Остановка" },
        { "TRIANGLE_EXCLAMATION", "10-66 / Тревога" },
        { "BULLHORN",             "Мегафон" },
        { "VOLUME_HIGH",          "Кричалка /s" },
        { "WALKIE_TALKIE",        "Рация /r" },
        { "GAVEL",                "Розыск (УК)" },
        { "SCALE_BALANCED",       "Понизить розыск" },
        { "RECEIPT",              "Штраф (ПДД)" },
        { "FILE_LINES",           "Повестка / Бланк" },
        { "BOOK",                 "Права Миранды" },
        { "COMMENT",              "Приветствие / Чат" },
        { "HOURGLASS",            "Метка /z" },
        { "CLOCK",                "Часы /time" },
        { "LOCATION_DOT",         "Геолокация / 10-20" },
        { "BELL",                 "Подкрепление /bk" },
        { "VIDEO",                "Бодикамера ВКЛ" },
        { "CAMERA",               "Бодикамера ВЫКЛ" },
        { "CHECK",                "Принято / 10-4" },
        { "STOP",                 "Стоп отыгровки" },
        { "STAR",                 "Избранное" },
        { "FIRE",                 "Экстренно / CODE 3" },
        { "KIT_MEDICAL",          "Медпомощь" },
        { "USERS",                "Игроки / Напарник" },
        { "CLIPBOARD",            "Доклад / Протокол" },
        { "GEAR",                 "Меню / Настройки" },
    }

    SMART.DEFAULT_ICON_BY_CMD = {
        zd = "COMMENT", pas = "ID_CARD", fara = "FINGERPRINT", t = "BOLT",
        cf = "LOCK", gc = "USER_LOCK", uf = "UNLOCK", gtm = "PERSON_WALKING",
        ugtm = "LINK_SLASH", frl = "HAND", fr = "MAGNIFYING_GLASS", tk = "HAND_FIST",
        inc = "RIGHT_TO_BRACKET", ej = "RIGHT_FROM_BRACKET", pl = "CAR_SIDE",
        arr = "SHIELD", su = "GAVEL", fsu = "WALKIE_TALKIE", unsu = "SCALE_BALANCED",
        clr = "CHECK", fd = "LOCATION_DOT", prs = "CROSSHAIRS", z = "HOURGLASS",
        ts = "RECEIPT", mr = "BOOK", um = "MASK", bt = "KEY", agenda = "FILE_LINES",
        ss = "VOLUME_HIGH", ["55"] = "TRAFFIC_LIGHT", ["66"] = "TRIANGLE_EXCLAMATION",
        bk = "BELL", camon = "VIDEO", camoff = "CAMERA", siren = "SIREN_ON"
    }

    function SMART.getActionIcon(a)
        if not a then return "" end
        if a.icon ~= nil then return a.icon end
        if a.cmd and SMART.DEFAULT_ICON_BY_CMD[a.cmd] then return SMART.DEFAULT_ICON_BY_CMD[a.cmd] end
        for _, c in ipairs(ACTION_CATEGORIES) do
            if c.id == a.cat then return c.icon end
        end
        return "BOLT"
    end

    function SMART.iconPrefix(iconName)
        if settings.menuIcons == false or not iconName or iconName == "" then return "" end
        return ic(iconName)
    end

    function SMART.actIconStr(a)
        return SMART.iconPrefix(SMART.getActionIcon(a))
    end

    -- АВТООБНОВЛЕНИЕ ПО КНОПКЕ (GitHub Raw / version.json / Google Диск)
    SMART.UPD = {
        curVer = "4.6", state = "idle", remoteVer = nil, dlUrl = nil,
        defaultUrl = "https://raw.githubusercontent.com/MaybeMars123/LukesHelper/main/PoliceHelper_Mobile.lua",
        changelog = "", msg = "Нажми «Проверить обновления»", busy = false
    }

    function SMART.normalizeUpdateUrl(raw)
        local u = (raw or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if u == "" then return "" end
        local gd = u:match("drive%.google%.com/file/d/([%w_%-]+)") or u:match("drive%.google%.com/open%?id=([%w_%-]+)")
        if gd then return "https://drive.google.com/uc?export=download&id=" .. gd end
        local gu, gr, gb, gp = u:match("github%.com/([^/]+)/([^/]+)/blob/([^/]+)/(.+)$")
        if gu and gr and gb and gp then
            return string.format("https://raw.githubusercontent.com/%s/%s/%s/%s", gu, gr, gb, gp)
        end
        return u
    end

    function SMART.compareVersions(a, b)
        local function parse(v)
            local t = {}
            local s = tostring(v or "0"):gsub("^[vV]", ""):gsub("%-.*$", "")
            for n in s:gmatch("%d+") do t[#t + 1] = tonumber(n) or 0 end
            return t
        end
        local pa, pb = parse(a), parse(b)
        local mx = math.max(#pa, #pb)
        for i = 1, mx do
            local va, vb = pa[i] or 0, pb[i] or 0
            if va > vb then return 1 end
            if va < vb then return -1 end
        end
        return 0
    end

    function SMART.checkUpdate()
        local U = SMART.UPD
        if U.busy then return end
        local url = SMART.normalizeUpdateUrl(settings.updateUrl or "")
        if url == "" then
            U.state = "nourl"
            U.msg = "Сначала укажи ссылку на version.json или .lua (GitHub / Google Диск)."
            activeTab = 9; menuOpen[0] = true
            notify("Обновление", "Вставь ссылку обновления в Настройки → Профиль и Сервер", "info", 4.5)
            return
        end
        if not downloadUrlToFile then
            U.state = "error"; U.msg = "downloadUrlToFile недоступен в этой сборке NeoMLoader / MonetLoader"
            return
        end
        U.busy = true; U.state = "checking"; U.msg = "Проверяю обновления..."; U.changelog = ""
        local dir = ROOT .. SEP .. "config"
        if not doesDirectoryExist(dir) then createDirectory(dir) end
        local tmp = dir .. SEP .. "_ph_upd_check.tmp"
        pcall(os.remove, tmp)
        local handled = false
        downloadUrlToFile(url, tmp, function(id, status, p1, p2)
            if handled then return end
            if status == 6 or status == 58 then
                handled = true; U.busy = false
                local f = io.open(tmp, "rb")
                if not f then
                    U.state = "error"; U.msg = "Не удалось скачать файл проверки."
                    return
                end
                local body = f:read("*a") or ""
                f:close(); pcall(os.remove, tmp)
                local headLow = body:sub(1, 256):lower()
                if #body < 10 or headLow:find("<!doctype", 1, true) or headLow:find("<html", 1, true) then
                    U.state = "error"; U.msg = "По ссылке вернулась HTML-страница (нужен GitHub Raw или прямая ссылка)."
                    return
                end
                if body:match("^%s*{") then
                    local okJ, data = jsonDecode(body)
                    if okJ and type(data) == "table" and data.version then
                        U.remoteVer = tostring(data.version)
                        U.dlUrl = SMART.normalizeUpdateUrl(data.mobile_url or data.url or "")
                        U.changelog = tostring(data.changelog or "")
                        if SMART.compareVersions(U.remoteVer, U.curVer) > 0 then
                            U.state = "available"
                            U.msg = "Доступна новая версия v" .. U.remoteVer .. "!"
                            notify("Доступно обновление!", "PoliceHelper Mobile v" .. U.remoteVer, "ok", 6.0)
                        else
                            U.state = "uptodate"
                            U.msg = "Установлена актуальная версия (v" .. U.curVer .. ")."
                            notify("Обновление", "У тебя уже последняя версия v" .. U.curVer, "info", 3.5)
                        end
                        return
                    end
                end
                if body:find("script_name", 1, true) or body:find("script_version", 1, true) then
                    if not load(body) then
                        U.state = "error"; U.msg = "Файл .lua по ссылке повреждён."
                        return
                    end
                    local rv = body:match('script_version%s*%(%s*["\']([^"\']+)["\']%s*%)') or U.curVer
                    U.remoteVer = rv; U.dlUrl = url
                    local cmp = SMART.compareVersions(rv, U.curVer)
                    if cmp > 0 then
                        U.state = "available"; U.msg = "Доступна новая версия v" .. rv .. "!"
                    elseif cmp < 0 then
                        U.state = "newer"; U.dlUrl = nil
                        U.msg = "У тебя более свежая версия v" .. U.curVer .. " (на сервере v" .. rv .. ")."
                    else
                        U.state = "uptodate"; U.msg = "Актуально (v" .. rv .. "). Можно переустановить."
                    end
                    return
                end
                U.state = "error"; U.msg = "Нужен version.json или прямой .lua файл."
            end
        end)
    end

    function SMART.installUpdate()
        local U = SMART.UPD
        if U.busy or not U.dlUrl or U.dlUrl == "" or not downloadUrlToFile then return end
        U.busy = true; U.state = "downloading"; U.msg = "Скачиваю обновление..."
        local dir = ROOT .. SEP .. "config"
        if not doesDirectoryExist(dir) then createDirectory(dir) end
        local tmp = dir .. SEP .. "_ph_upd_new.lua"
        pcall(os.remove, tmp)
        local handled = false
        downloadUrlToFile(U.dlUrl, tmp, function(id, status, p1, p2)
            if handled then return end
            if status == 6 or status == 58 then
                handled = true; U.busy = false
                local f = io.open(tmp, "rb")
                if not f then U.state = "error"; U.msg = "Ошибка скачивания."; return end
                local code = f:read("*a") or ""
                f:close(); pcall(os.remove, tmp)
                local headLow = code:sub(1, 256):lower()
                if #code < 10000 or headLow:find("<!doctype", 1, true) or headLow:find("<html", 1, true) then
                    U.state = "error"; U.msg = "Скачался не скрипт — обновление отменено."; return
                end
                local fn, synErr = load(code)
                if not fn then U.state = "error"; U.msg = "Ошибка синтаксиса: " .. tostring(synErr):sub(1, 70); return end
                local selfPath = (thisScript and thisScript().path) or (ROOT .. SEP .. "PoliceHelper_Mobile.lua")
                local orig = io.open(selfPath, "rb")
                if orig then
                    local oldCode = orig:read("*a"); orig:close()
                    local bak = io.open(selfPath .. ".bak", "wb")
                    if bak then bak:write(oldCode); bak:close() end
                end
                local out, werr = io.open(selfPath, "wb")
                if not out then U.state = "error"; U.msg = "Ошибка записи: " .. tostring(werr); return end
                out:write(code); out:close()
                U.state = "done"; U.msg = "Обновлено! Перезагружаю..."
                notify("Обновление установлено!", "Перезагружаю PoliceHelper Mobile...", "ok", 4.0)
                if thisScript then thisScript():reload() end
            end
        end)
    end
end
local vehNames = {}

local menuOpen  = imgui.new.bool(false)
local quickOpen = imgui.new.bool(false)
local activeTab = 1
local activeActionCat = "all"

local targetId       = imgui.new.int(-1)
local targetLock     = { id = -1, nick = "", wasOnline = false, leftAlerted = false }
local numBuf         = imgui.new.int(1)
local argBuf         = imgui.new.char[160]()
local actSearchBuf   = imgui.new.char[64]()
local onlyFastFilter = imgui.new.bool(false)
local searchBuf      = imgui.new.char[64]()
local edSearchBuf    = imgui.new.char[64]()
local newRadioBuf    = imgui.new.char[256]()
local depMsgBuf      = imgui.new.char[256]()

local setBuf = {
    ruName = imgui.new.char[64](), rank = imgui.new.char[64](),
    tag = imgui.new.char[64](), callsign = imgui.new.char[64](),
    patrolUnitNum = imgui.new.char[16](), patrolPartner = imgui.new.char[96](),
    depMyTag = imgui.new.char[48](), depDstTag = imgui.new.char[48](),
    updateUrl = imgui.new.char[256]()
}
local ui = {
    rp = imgui.new.bool(true), hotkeys = imgui.new.bool(true),
    autoNearest = imgui.new.bool(true), delayMs = imgui.new.int(1000),
    aimMode = imgui.new.bool(true), aimHud = imgui.new.bool(true),
    aimMarker = imgui.new.bool(true), aimMaxDist = imgui.new.int(20), aimHoldSec = imgui.new.int(5),
    rpGun = imgui.new.bool(false), pieMenu = imgui.new.bool(true),
    patrolRemind = imgui.new.bool(true), patrolRemindMin = imgui.new.int(10),
    patrolAutoReport = imgui.new.bool(false),
    patrolHudZone = imgui.new.bool(true), patrolHudStats = imgui.new.bool(true), patrolHudPartner = imgui.new.bool(true), patrolHudTarget = imgui.new.bool(true),
    depClosed = imgui.new.bool(false), depAutoTag = imgui.new.bool(false), depSafe = imgui.new.bool(true),
    radioIntercept = imgui.new.bool(true), zTimerHud = imgui.new.bool(true),
    -- Кастомизация интерфейса
    accentCol   = imgui.new.float[3](0.24, 0.56, 0.98),
    bgCol       = imgui.new.float[3](0.055, 0.070, 0.105),
    uiAlpha     = imgui.new.float(0.96),
    hudAlpha    = imgui.new.float(0.86),
    uiRounding  = imgui.new.int(12),
    uiScale     = imgui.new.float(1.0),
    uiBorder    = imgui.new.float(1.0),
    actionCols  = imgui.new.int(2),
    -- Градиент и фон
    grad1Col    = imgui.new.float[3](0.16, 0.62, 1.00),
    grad2Col    = imgui.new.float[3](0.78, 0.24, 0.98),
    gradSpeed   = imgui.new.float(1.0),
    bgAnimAlpha = imgui.new.float(0.42),
    bgAnimSpeed = imgui.new.float(1.0),
    -- RP-чат
    rpChat            = imgui.new.bool(true),
    rpChatAutoRoute   = imgui.new.bool(true),
    rpChatAntiMg      = imgui.new.bool(true),
    rpChatStripSmiles = imgui.new.bool(true),
    -- Мобильный тач-док и экранные кнопки
    dockEnabled       = imgui.new.bool(true),
    dockLock          = imgui.new.bool(false),
    dockVertical      = imgui.new.bool(false),
    dockWizardBtn     = imgui.new.bool(false),
    dockPieBtn        = imgui.new.bool(true),
    touchTarget       = imgui.new.bool(true),
    touchHoldSec      = imgui.new.float(0.50),
    targetFastPill    = imgui.new.bool(true),
    screenBtnsEnabled = imgui.new.bool(true),
    autoSport         = imgui.new.bool(true),
    autoFindSec       = imgui.new.int(7),
    autoFindPauseNear = imgui.new.bool(true),
    autoFindHideChat  = imgui.new.bool(false),
    winW              = imgui.new.int(90),
    winH              = imgui.new.int(86),
    quickSize         = imgui.new.int(78),
    menuIcons         = imgui.new.bool(true),
}
local ed = {
    idx = 0, capturingKey = false, cat = "custom", icon = "BOLT",
    cmd = imgui.new.char[32](), desc = imgui.new.char[96](), args = imgui.new.char[48](),
    fast = imgui.new.bool(false), text = imgui.new.char[4096](), hotkey = nil
}
local noteUi = {
    idx = 1, title = imgui.new.char[64](), text = imgui.new.char[4096]()
}

-- Корзина статей (УК / ПДД)
local lawCart = { UK = {}, PDD = {} }

-- Перехваченный запрос розыска из /r
local radioReq = nil -- { id, lvl, reason, from, t }

-- Активные таймеры /z (10 минут = 600 сек)
local zTimers = {} -- { id, nick, endTime, warned }

local busy, cancelFlag = false, false
local rpStep, rpTotal = 0, 0
local dataCache = {}
local registered = {}

local aimState = {
    id = -1, active = false, lastTime = 0, alpha = 0.0,
    lastFrame = os.clock(), screenX = nil, screenY = nil, dist = 0
}

local patrol = {
    running = false, elapsed = 0, lastTick = os.clock(), lastRemindMin = 0,
    cuffs = 0, arrests = 0, tickets = 0, wanteds = 0, log = {}
}

local function addLog(msgUtf8)
    patrol.log[#patrol.log + 1] = "[" .. os.date("%H:%M:%S") .. "] " .. msgUtf8
    if #patrol.log > 60 then table.remove(patrol.log, 1) end
end

local function formatTime(sec)
    local s = math.max(0, math.floor(sec))
    local h = math.floor(s / 3600)
    local m = math.floor((s % 3600) / 60)
    local ss = s % 60
    return string.format("%02d:%02d:%02d", h, m, ss)
end

local function formatMMSS(sec)
    local s = math.max(0, math.floor(sec))
    return string.format("%02d:%02d", math.floor(s / 60), s % 60)
end

local fontBig = nil

local function mobScale()
    local _, sh = getScreenResolution()
    local base = (type(MONET_DPI_SCALE) == "number" and MONET_DPI_SCALE > 0.5)
        and MONET_DPI_SCALE
        or math.max(0.95, math.min(1.85, (sh or 720) / 580))
    return base * (settings.uiScale or 1.0)
end

local function clamp01(v) return math.max(0.0, math.min(1.0, v)) end

local function patrolUnitTag()
    local num = settings.patrolUnitNum or ""
    if #num > 0 then return (settings.patrolType or "LINCOLN") .. "-" .. num end
    return settings.patrolType or "LINCOLN"
end

local function statusColor(code)
    for _, s in ipairs(PATROL_STATUSES) do
        if s.code == code then
            if s.col == "ok" then return C_OK
            elseif s.col == "gold" then return C_GOLD
            elseif s.col == "warn" then return C_WARN
            elseif s.col == "bad" then return C_BAD
            elseif s.col == "acc" then return C_ACCENT_LT
            else return C_DIM end
        end
    end
    return C_OK
end

local function hsvToRgb(h, s, v)
    h = (h % 1.0 + 1.0) % 1.0
    local i = math.floor(h * 6)
    local f = h * 6 - i
    local p = v * (1 - s)
    local q = v * (1 - f * s)
    local t = v * (1 - (1 - f) * s)
    local m = i % 6
    if m == 0 then return v, t, p
    elseif m == 1 then return q, v, p
    elseif m == 2 then return p, v, t
    elseif m == 3 then return p, q, v
    elseif m == 4 then return t, p, v
    else return v, p, q end
end

local function lerpVal(a, b, t) return a + (b - a) * t end

local function getGradientPair(t)
    local mode = settings.gradMode or 0
    local spd = settings.gradSpeed or 1.0
    if mode == 1 then
        local w1 = 0.5 + 0.5 * math.sin(t * spd * 1.4)
        local w2 = 0.5 + 0.5 * math.sin(t * spd * 1.4 + 1.65)
        local r1 = lerpVal(settings.grad1R, settings.grad2R, w1)
        local g1 = lerpVal(settings.grad1G, settings.grad2G, w1)
        local b1 = lerpVal(settings.grad1B, settings.grad2B, w1)
        local r2 = lerpVal(settings.grad1R, settings.grad2R, w2)
        local g2 = lerpVal(settings.grad1G, settings.grad2G, w2)
        local b2 = lerpVal(settings.grad1B, settings.grad2B, w2)
        return imgui.ImVec4(r1, g1, b1, 1.0), imgui.ImVec4(r2, g2, b2, 1.0)
    elseif mode == 2 then
        local h1 = (t * spd * 0.12) % 1.0
        local h2 = (h1 + 0.22) % 1.0
        local r1, g1, b1 = hsvToRgb(h1, 0.76, 0.96)
        local r2, g2, b2 = hsvToRgb(h2, 0.76, 0.96)
        return imgui.ImVec4(r1, g1, b1, 1.0), imgui.ImVec4(r2, g2, b2, 1.0)
    end
    return C_ACCENT, C_ACCENT_LT
end

local function applyAccentColors(ar, ag, ab, g1, g2)
    ar, ag, ab = clamp01(ar), clamp01(ag), clamp01(ab)
    local br, bg, bb = clamp01(settings.bgR), clamp01(settings.bgG), clamp01(settings.bgB)
    local hasGrad = (settings.gradMode or 0) > 0
    C_ACCENT    = imgui.ImVec4(ar, ag, ab, 1.00)
    C_ACCENT_LT = imgui.ImVec4(clamp01(ar + 0.18), clamp01(ag + 0.18), clamp01(ab + 0.18), 1.00)
    -- Спокойные нативные нейтральные кнопки (акцент используется точечно, чтобы не рябило в глазах)
    C_BTN       = imgui.ImVec4(clamp01(br + 0.072), clamp01(bg + 0.082), clamp01(bb + 0.102), 0.96)
    C_BTN_HOV   = imgui.ImVec4(clamp01(br + 0.118), clamp01(bg + 0.134), clamp01(bb + 0.165), 1.00)
    C_BTN_ACT   = imgui.ImVec4(ar * 0.56, ag * 0.56, ab * 0.56, 1.00)
    C_BORDER    = hasGrad and imgui.ImVec4(ar, ag, ab, 0.34) or imgui.ImVec4(1.00, 1.00, 1.00, 0.09)
    C_GRAD1     = g1 or C_ACCENT
    C_GRAD2     = g2 or C_ACCENT_LT

    if SMART.imguiReady and (not imgui.IsInitialized or imgui.IsInitialized()) then
        if imgui.SwitchContext then pcall(imgui.SwitchContext) end
        local ok, st = pcall(imgui.GetStyle)
        if ok and st then
            st.Colors[imgui.Col.Border]               = C_BORDER
            st.Colors[imgui.Col.Button]               = C_BTN
            st.Colors[imgui.Col.ButtonHovered]        = C_BTN_HOV
            st.Colors[imgui.Col.ButtonActive]         = C_BTN_ACT
            st.Colors[imgui.Col.Header]               = imgui.ImVec4(ar * 0.42, ag * 0.42, ab * 0.42, 0.45)
            st.Colors[imgui.Col.HeaderHovered]        = imgui.ImVec4(ar * 0.58, ag * 0.58, ab * 0.58, 0.65)
            st.Colors[imgui.Col.HeaderActive]         = imgui.ImVec4(ar * 0.72, ag * 0.72, ab * 0.72, 0.85)
            st.Colors[imgui.Col.CheckMark]            = C_ACCENT_LT
            st.Colors[imgui.Col.SliderGrab]           = C_ACCENT
            st.Colors[imgui.Col.SliderGrabActive]     = C_ACCENT_LT
            st.Colors[imgui.Col.ScrollbarGrab]        = imgui.ImVec4(1.0, 1.0, 1.0, 0.18)
            st.Colors[imgui.Col.ScrollbarGrabHovered] = imgui.ImVec4(1.0, 1.0, 1.0, 0.30)
            if imgui.Col.Tab then
                st.Colors[imgui.Col.Tab]        = C_BG_CARD
                st.Colors[imgui.Col.TabHovered] = C_BTN_HOV
                st.Colors[imgui.Col.TabActive]  = imgui.ImVec4(ar * 0.54, ag * 0.54, ab * 0.54, 0.96)
            end
        end
    end
end

local function updateAnimatedAccent(t)
    if (settings.gradMode or 0) == 0 then
        C_GRAD1, C_GRAD2 = C_ACCENT, C_ACCENT_LT
        return
    end
    local c1, c2 = getGradientPair(t or os.clock())
    applyAccentColors(c1.x, c1.y, c1.z, c1, c2)
end

local function applyTheme()
    local ar, ag, ab = clamp01(settings.accentR), clamp01(settings.accentG), clamp01(settings.accentB)
    local br, bg, bb = clamp01(settings.bgR), clamp01(settings.bgG), clamp01(settings.bgB)
    local al = clamp01(settings.uiAlpha or 0.96)
    local rnd = settings.uiRounding or 10
    local hasBgAnim = (settings.bgAnimMode or 0) > 0

    C_BG_MAIN    = imgui.ImVec4(br, bg, bb, al)
    C_BG_SIDEBAR = imgui.ImVec4(clamp01(br + 0.016), clamp01(bg + 0.018), clamp01(bb + 0.022), hasBgAnim and 0.72 or 1.00)
    C_BG_CARD    = imgui.ImVec4(clamp01(br + 0.036), clamp01(bg + 0.042), clamp01(bb + 0.052), hasBgAnim and 0.76 or 1.00)
    C_BG_CARD_HV = imgui.ImVec4(clamp01(br + 0.070), clamp01(bg + 0.080), clamp01(bb + 0.098), hasBgAnim and 0.86 or 1.00)

    if SMART.imguiReady and (not imgui.IsInitialized or imgui.IsInitialized()) then
        if imgui.SwitchContext then pcall(imgui.SwitchContext) end
        local ok, st = pcall(imgui.GetStyle)
        if ok and st then
            st.WindowRounding = rnd
            st.ChildRounding  = math.max(0, math.floor(rnd * 0.80))
            st.FrameRounding  = math.max(0, math.floor(rnd * 0.65))
            st.WindowBorderSize = settings.uiBorder or 1.0
            st.ChildBorderSize  = math.min(1.2, settings.uiBorder or 1.0)
            st.Colors[imgui.Col.WindowBg] = C_BG_MAIN
            st.Colors[imgui.Col.ChildBg]  = C_BG_CARD
        end
    end

    if (settings.gradMode or 0) > 0 then
        updateAnimatedAccent(os.clock())
    else
        applyAccentColors(ar, ag, ab)
    end
end

local save
local function applyThemePreset(tid)
    local th = THEMES[tid] or THEMES[1]
    settings.theme = tid
    settings.gradMode = 0
    settings.accentR, settings.accentG, settings.accentB = th.accent[1], th.accent[2], th.accent[3]
    settings.bgR, settings.bgG, settings.bgB = th.bg[1], th.bg[2], th.bg[3]
    ui.accentCol[0], ui.accentCol[1], ui.accentCol[2] = settings.accentR, settings.accentG, settings.accentB
    ui.bgCol[0], ui.bgCol[1], ui.bgCol[2] = settings.bgR, settings.bgG, settings.bgB
    applyTheme()
    save()
end

-- =====================================================================
-- СОХРАНЕНИЕ / ЗАГРУЗКА
-- =====================================================================
local function copyDefaults()
    actions = {}
    for i, a in ipairs(DEFAULT_ACTIONS) do
        actions[i] = { cmd = a.cmd, desc = a.desc, args = a.args, fast = a.fast, cat = a.cat, icon = SMART.DEFAULT_ICON_BY_CMD[a.cmd], text = a.text, hotkey = a.hotkey }
    end
    radio = {}
    for i, r in ipairs(DEFAULT_RADIO) do radio[i] = r end
end

save = function()
    local dir = ROOT .. SEP .. "config"
    if not doesDirectoryExist(dir) then createDirectory(dir) end
    local f = io.open(CONFIG_PATH, "w")
    if not f then return end
    local ok, enc = jsonEncode({
        version = 4, settings = settings, actions = actions, radio = radio, notes = notes,
        dossier = SMART.dossier, screenBtns = SMART.screenBtns, pieConfig = SMART.pieConfig
    })
    if ok and type(enc) == "string" then f:write(enc) end
    f:close()
end

local function load()
    copyDefaults()
    local f = io.open(CONFIG_PATH, "r")
    if not f then
        if SMART.resetMobilePieDefaults then SMART.resetMobilePieDefaults() end
        save()
        return
    end
    local content = f:read("*a")
    f:close()
    local ok, data = jsonDecode(content)
    if not ok or type(data) ~= "table" then return end
    if type(data.settings) == "table" then
        for k, v in pairs(data.settings) do
            if settings[k] ~= nil and type(v) == type(settings[k]) then settings[k] = v end
        end
        if settings.updateUrl == "" or tostring(settings.updateUrl):find("drive%.google%.com") then settings.updateUrl = SMART.UPD.defaultUrl end
    end
    if (data.version == 3 or data.version == 4) and type(data.actions) == "table" and #data.actions > 0 then
        actions = data.actions
        -- При обновлении аккуратно добавляем недостающие базовые команды и проставляем категории
        local existing = {}
        for _, a in ipairs(actions) do
            if a.cmd then
                existing[a.cmd] = true
                if not a.cat or a.cat == "" then
                    a.cat = DEFAULT_CAT_BY_CMD[a.cmd] or "custom"
                end
                if a.icon == nil then
                    a.icon = SMART.DEFAULT_ICON_BY_CMD[a.cmd]
                end
            end
        end
        for _, da in ipairs(DEFAULT_ACTIONS) do
            if not existing[da.cmd] then
                actions[#actions + 1] = { cmd = da.cmd, desc = da.desc, args = da.args, fast = da.fast, cat = da.cat, icon = SMART.DEFAULT_ICON_BY_CMD[da.cmd], text = da.text }
            end
        end
    end
    if type(data.radio) == "table" then radio = data.radio end
    if type(data.notes) == "table" and #data.notes > 0 then notes = data.notes end
    if type(data.dossier) == "table" then SMART.dossier = data.dossier end
    if type(data.screenBtns) == "table" then SMART.screenBtns = data.screenBtns end
    if type(data.pieConfig) == "table" and #data.pieConfig > 0 then
        SMART.pieConfig = data.pieConfig
    elseif SMART.resetMobilePieDefaults then
        SMART.resetMobilePieDefaults()
    end
end

local function setString(buf, str)
    local size = ffi.sizeof(buf) - 1
    local s = (str or ""):sub(1, size)
    ffi.copy(buf, s)
end

local function syncUi()
    ui.rp[0], ui.hotkeys[0] = settings.rp, settings.hotkeys
    ui.autoNearest[0], ui.delayMs[0] = settings.autoNearest, settings.delayMs
    ui.aimMode[0], ui.aimHud[0] = settings.aimMode, settings.aimHud
    ui.aimMarker[0], ui.aimMaxDist[0], ui.aimHoldSec[0] = settings.aimMarker, settings.aimMaxDist, settings.aimHoldSec
    ui.rpGun[0], ui.pieMenu[0] = settings.rpGun, settings.pieMenu
    ui.patrolRemind[0], ui.patrolRemindMin[0] = settings.patrolRemind, settings.patrolRemindMin
    ui.patrolAutoReport[0] = settings.patrolAutoReport
    ui.patrolHudZone[0], ui.patrolHudStats[0], ui.patrolHudPartner[0], ui.patrolHudTarget[0] = settings.patrolHudZone, settings.patrolHudStats, settings.patrolHudPartner, settings.patrolHudTarget
    ui.depClosed[0], ui.depAutoTag[0], ui.depSafe[0] = settings.depClosed, settings.depAutoTag, settings.depSafe
    ui.radioIntercept[0], ui.zTimerHud[0] = settings.radioIntercept, settings.zTimerHud
    ui.accentCol[0], ui.accentCol[1], ui.accentCol[2] = settings.accentR, settings.accentG, settings.accentB
    ui.bgCol[0], ui.bgCol[1], ui.bgCol[2] = settings.bgR, settings.bgG, settings.bgB
    ui.uiAlpha[0], ui.hudAlpha[0] = settings.uiAlpha, settings.hudAlpha
    ui.uiRounding[0], ui.uiScale[0], ui.uiBorder[0], ui.actionCols[0] = settings.uiRounding, settings.uiScale, settings.uiBorder, settings.actionCols
    ui.grad1Col[0], ui.grad1Col[1], ui.grad1Col[2] = settings.grad1R, settings.grad1G, settings.grad1B
    ui.grad2Col[0], ui.grad2Col[1], ui.grad2Col[2] = settings.grad2R, settings.grad2G, settings.grad2B
    ui.gradSpeed[0] = settings.gradSpeed
    ui.bgAnimAlpha[0], ui.bgAnimSpeed[0] = settings.bgAnimAlpha, settings.bgAnimSpeed
    ui.rpChat[0], ui.rpChatAutoRoute[0] = settings.rpChat, settings.rpChatAutoRoute
    ui.rpChatAntiMg[0], ui.rpChatStripSmiles[0] = settings.rpChatAntiMg, settings.rpChatStripSmiles
    ui.dockEnabled[0], ui.dockLock[0] = settings.dockEnabled, settings.dockLock
    ui.dockVertical[0], ui.dockWizardBtn[0] = settings.dockVertical, settings.dockWizardBtn
    ui.dockPieBtn[0] = settings.dockPieBtn ~= false
    ui.touchTarget[0] = settings.touchTarget ~= false
    ui.touchHoldSec[0] = settings.touchHoldSec or 0.50
    ui.targetFastPill[0] = settings.targetFastPill ~= false
    ui.screenBtnsEnabled[0] = settings.screenBtnsEnabled ~= false
    ui.autoSport[0] = settings.autoSport
    ui.autoFindSec[0] = settings.autoFindSec or 7
    ui.autoFindPauseNear[0] = settings.autoFindPauseNear ~= false
    ui.autoFindHideChat[0] = settings.autoFindHideChat == true
    ui.winW[0], ui.winH[0], ui.quickSize[0] = settings.winW, settings.winH, settings.quickSize
    ui.menuIcons[0] = settings.menuIcons ~= false
    for k, buf in pairs(setBuf) do setString(buf, settings[k]) end
    if notes[noteUi.idx] then
        setString(noteUi.title, notes[noteUi.idx].title)
        setString(noteUi.text, notes[noteUi.idx].text)
    end
end

local function readJson(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local content = f:read("*a")
    f:close()
    local ok, data = jsonDecode(content)
    if ok and type(data) == "table" then return data end
    return nil
end

local function serverNumber()
    if settings.server ~= "auto" then return settings.server end
    return (detectServer()) or "01"
end

-- Резервный встроенный справочник (если на телефон скопировали только .lua без папки data/)
local function buildFallbackLaw(kind)
    local function cp(s) return u8:decode(s) end
    if kind == "UK" then
        return {
            {
                name = cp("Базовый УК (резервный — положи папку PoliceHelper/data для статей своего сервера)"),
                item = {
                    { lvl = 2, reason = cp("Неподчинение сотруднику полиции"), text = cp("Отказ выполнить законное требование сотрудника МЮ") },
                    { lvl = 2, reason = cp("Оскорбление сотрудника при исполнении"), text = cp("Публичное оскорбление или нецензурная брань") },
                    { lvl = 3, reason = cp("Попытка скрыться от полиции (уход)"), text = cp("Побег или уход от погони/ареста") },
                    { lvl = 3, reason = cp("Незаконное хранение оружия без лицензии"), text = cp("Ношение огнестрельного оружия без разрешения") },
                    { lvl = 4, reason = cp("Хранение или сбыт наркотических веществ"), text = cp("Обнаружение запрещённых веществ при обыске") },
                    { lvl = 4, reason = cp("Проникновение на охраняемую территорию"), text = cp("Незаконное нахождение в закрытой зоне") },
                    { lvl = 5, reason = cp("Вооружённое нападение на сотрудника МЮ"), text = cp("Стрельба или угроза жизни офицера") },
                    { lvl = 6, reason = cp("Особо тяжкое преступление / терроризм"), text = cp("Убийство, захват заложников, теракт") },
                }
            }
        }
    end
    return {
        {
            name = cp("Базовый ПДД (резервный — положи папку PoliceHelper/data для статей своего сервера)"),
            item = {
                { amount = "25000", reason = cp("Неправильная парковка / стоянка"), text = cp("Парковка на тротуаре, газоне или проезжей части") },
                { amount = "30000", reason = cp("Превышение скорости"), text = cp("Движение выше разрешённого скоростного лимита") },
                { amount = "40000", reason = cp("Проезд на красный сигнал светофора"), text = cp("Игнорирование запрещающего сигнала светофора") },
                { amount = "50000", reason = cp("Выезд на встречную полосу"), text = cp("Движение по полосе встречного движения") },
                { amount = "60000", reason = cp("Создание аварийной ситуации / ДТП"), text = cp("Опасное вождение или столкновение") },
                { amount = "75000", reason = cp("Вождение в состоянии опьянения"), text = cp("Управление транспортом в нетрезвом виде") },
            }
        }
    }
end

local function getTable(kind)
    local num = serverNumber()
    local key = kind .. num
    if dataCache[key] ~= nil then return dataCache[key] or nil end
    local p = DATA_DIR .. "Smart" .. kind .. SEP .. num .. SEP .. "Smart" .. kind .. ".json"
    local data = readJson(p) or buildFallbackLaw(kind)
    dataCache[key] = data
    return data
end

local function loadVehicles()
    local data = readJson(DATA_DIR .. "SmartVEH" .. SEP .. "Vehicles.json")
    if data then
        for _, v in ipairs(data) do vehNames[v.model_id] = v.name end
    end
end

-- =====================================================================
-- ИГРОКИ / КОНТЕКСТ / НАВОДКА
-- =====================================================================
local function myId()
    local _, id = sampGetPlayerIdByCharHandle(PLAYER_PED)
    return id
end

local function playerName(id)
    return sampGetPlayerNickname(id) or "?"
end

local function detectCarPartners()
    if not isCharInAnyCar(PLAYER_PED) then return "" end
    local car = storeCarCharIsInNoSave(PLAYER_PED)
    local mid = myId()
    local list = {}
    for _, ch in ipairs(getAllChars()) do
        if ch ~= PLAYER_PED and isCharInAnyCar(ch) and storeCarCharIsInNoSave(ch) == car then
            local ok, pid = sampGetPlayerIdByCharHandle(ch)
            if ok and pid ~= mid then
                local n = playerName(pid)
                local last = n:match("_(.*)$")
                list[#list + 1] = last and (n:sub(1, 1) .. "." .. last) or n
            end
        end
    end
    return table.concat(list, ", ")
end

local function playerInfo(id)
    if not id or id < 0 or not sampIsPlayerConnected(id) then return nil end
    local info = {
        id = id, nick = playerName(id),
        score = sampGetPlayerScore(id) or 0, ping = sampGetPlayerPing(id) or 0,
        inStream = false, hp = 0, ap = 0, dist = nil, inCar = false
    }
    local ok, ped = sampGetCharHandleBySampPlayerId(id)
    if ok and ped and doesCharExist(ped) then
        info.inStream = true
        info.hp = math.max(0, math.min(100, getCharHealth(ped) or 0))
        info.ap = math.max(0, math.min(100, getCharArmour(ped) or 0))
        info.inCar = isCharInAnyCar(ped)
        local px, py, pz = getCharCoordinates(PLAYER_PED)
        local tx, ty, tz = getCharCoordinates(ped)
        info.dist = getDistanceBetweenCoords3d(px, py, pz, tx, ty, tz)
    end
    return info
end

local function setTarget(id)
    id = tonumber(id) or -1
    targetId[0] = id
    if id >= 0 and sampIsPlayerConnected(id) then
        targetLock.id = id
        targetLock.nick = playerName(id)
        targetLock.wasOnline = true
        targetLock.leftAlerted = false
    else
        targetLock.id = id
        targetLock.nick = ""
        targetLock.wasOnline = false
        targetLock.leftAlerted = false
    end
end

local function getTargetStatus()
    local id = targetId[0]
    if id < 0 then
        return {
            status = "none", id = -1, nick = "", lockedNick = "", info = nil,
            canAct = false, shortBadge = "НЕТ ЦЕЛИ",
            reason = "Цель не выбрана — наведи ПКМ, введи ID или нажми «Ближайший»"
        }
    end
    local connected = sampIsPlayerConnected(id)
    local lockedNick = (targetLock.id == id and targetLock.nick ~= "") and targetLock.nick or ""
    if not connected then
        local who = (lockedNick ~= "") and (lockedNick .. " [" .. id .. "]") or ("ID [" .. id .. "]")
        return {
            status = "offline", id = id, nick = lockedNick, lockedNick = lockedNick, info = nil,
            canAct = false, shortBadge = "ВЫШЕЛ ИЗ ИГРЫ",
            reason = "Игрок " .. who .. " вышел из игры — выдача невозможна!"
        }
    end
    local curNick = playerName(id)
    if targetLock.wasOnline and targetLock.id == id and targetLock.nick ~= "" and curNick ~= targetLock.nick then
        return {
            status = "swapped", id = id, nick = curNick, lockedNick = targetLock.nick, info = playerInfo(id),
            canAct = false, shortBadge = "ID ЗАНЯЛ ДРУГОЙ!",
            reason = targetLock.nick .. " вышел, а ID [" .. id .. "] занял " .. curNick .. "!"
        }
    end
    -- Если ID только что появился в онлайне после ручного ввода, привязываем его ник
    if targetLock.id ~= id or not targetLock.wasOnline then
        targetLock.id = id
        targetLock.nick = curNick
        targetLock.wasOnline = true
        targetLock.leftAlerted = false
    end
    local info = playerInfo(id)
    if info and info.inStream then
        return {
            status = "online", id = id, nick = curNick, lockedNick = curNick, info = info,
            canAct = true, shortBadge = string.format("В ИГРЕ • %.0f м", info.dist or 0),
            reason = ""
        }
    end
    return {
        status = "online_far", id = id, nick = curNick, lockedNick = curNick, info = info,
        canAct = true, shortBadge = "В ИГРЕ • ДАЛЕКО",
        reason = ""
    }
end

local function nearbyPlayers(maxDist, checkLos)
    local res = {}
    local px, py, pz = getCharCoordinates(PLAYER_PED)
    for _, ped in ipairs(getAllChars()) do
        if ped ~= PLAYER_PED then
            local ok, id = sampGetPlayerIdByCharHandle(ped)
            if ok then
                local x, y, z = getCharCoordinates(ped)
                local d = getDistanceBetweenCoords3d(px, py, pz, x, y, z)
                if d <= maxDist then
                    local visible = true
                    if checkLos then
                        local losOk, clear = pcall(isLineOfSightClear, px, py, pz + 0.7, x, y, z + 0.7, true, false, false, true, false)
                        visible = losOk and clear
                    end
                    if visible then
                        res[#res + 1] = { id = id, dist = d, inCar = isCharInAnyCar(ped) }
                    end
                end
            end
        end
    end
    table.sort(res, function(a, b) return a.dist < b.dist end)
    return res
end

local function nearestPlayer(maxDist)
    local list = nearbyPlayers(maxDist or 15, true)
    return list[1] and list[1].id or -1, list[1] and list[1].dist or 0
end

local function detectAimedPlayer()
    local maxD = settings.aimMaxDist or 18
    if getCharPlayerIsTargeting then
        local callOk, ok, ped = pcall(getCharPlayerIsTargeting, PLAYER_HANDLE)
        if callOk and ok and ped and doesCharExist(ped) then
            local found, pid = sampGetPlayerIdByCharHandle(ped)
            if found and pid >= 0 then
                local px, py, pz = getCharCoordinates(PLAYER_PED)
                local tx, ty, tz = getCharCoordinates(ped)
                local dist = getDistanceBetweenCoords3d(px, py, pz, tx, ty, tz)
                if dist <= maxD then
                    local sx, sy = nil, nil
                    local osOk, onScr = pcall(isPointOnScreen, tx, ty, tz + 1.0, 0.5)
                    if osOk and onScr then
                        local cOk, cx0, cy0 = pcall(convert3DCoordsToScreen, tx, ty, tz + 1.0)
                        if cOk then sx, sy = cx0, cy0 end
                    end
                    return pid, dist, sx, sy
                end
            end
        end
    end

    local sw, sh = getScreenResolution()
    local cx, cy = sw * 0.5, sh * 0.45
    local camOk, camX, camY, camZ = pcall(getActiveCameraCoordinates)
    local px, py, pz = getCharCoordinates(PLAYER_PED)
    if not camOk then camX, camY, camZ = px, py, pz + 0.8 end
    -- Конус пропорционален экрану телефона (~16% от меньшей стороны)
    local bestId, bestScore, bestDist, bestSx, bestSy = -1, math.max(55, math.min(sw, sh) * 0.16), 0, nil, nil

    for _, ch in ipairs(getAllChars()) do
        if ch ~= PLAYER_PED then
            local found, pid = sampGetPlayerIdByCharHandle(ch)
            if found and pid >= 0 then
                local tx, ty, tz = getCharCoordinates(ch)
                local dist = getDistanceBetweenCoords3d(px, py, pz, tx, ty, tz)
                local osOk, onScr = pcall(isPointOnScreen, tx, ty, tz + 0.4, 0.5)
                if dist <= maxD and osOk and onScr then
                    local cOk, sx, sy = pcall(convert3DCoordsToScreen, tx, ty, tz + 0.4)
                    if cOk and sx and sy then
                        local screenDist = math.sqrt((sx - cx) ^ 2 + (sy - cy) ^ 2)
                        if screenDist < bestScore then
                            local losOk, clear = pcall(isLineOfSightClear, camX, camY, camZ, tx, ty, tz + 0.6, true, true, false, true, false)
                            if losOk and clear then
                                bestId, bestScore, bestDist = pid, screenDist, dist
                                local os2, on2 = pcall(isPointOnScreen, tx, ty, tz + 1.05, 0.5)
                                if os2 and on2 then
                                    local c2, x2, y2 = pcall(convert3DCoordsToScreen, tx, ty, tz + 1.05)
                                    if c2 then bestSx, bestSy = x2, y2 end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return bestId, bestDist, bestSx, bestSy
end

local zonesTable = nil
local function loadZones()
    if zonesTable ~= nil then return zonesTable end
    local chunk = loadfile(DATA_DIR .. "zones.lua")
    if chunk then
        local ok, data = pcall(chunk)
        if ok and type(data) == "table" then zonesTable = data return zonesTable end
    end
    zonesTable = false
    return false
end

local CITY_NAMES = { [0] = "Вне города", [1] = "Лос-Сантос", [2] = "Сан-Фиерро", [3] = "Лас-Вентурас" }

local function currentZone()
    local x, y, z = getCharCoordinates(PLAYER_PED)
    local zt = loadZones()
    if zt then
        for _, v in ipairs(zt) do
            if x >= v[2] and y >= v[3] and z >= v[4] and x <= v[5] and y <= v[6] and z <= v[7] then
                return v[1]
            end
        end
    end
    local ok, cid = pcall(getCityPlayerIsIn, PLAYER_PED)
    return (ok and CITY_NAMES[cid]) or "Сан-Андреас"
end

local function currentCity()
    local ok, cid = pcall(getCityPlayerIsIn, PLAYER_PED)
    return (ok and CITY_NAMES[cid]) or "Сан-Андреас"
end

local function nearestCarName()
    local px, py, pz = getCharCoordinates(PLAYER_PED)
    local best, bestD = nil, 60
    for _, car in ipairs(getAllVehicles()) do
        local x, y, z = getCarCoordinates(car)
        local d = getDistanceBetweenCoords3d(px, py, pz, x, y, z)
        if d < bestD and not isCharInCar(PLAYER_PED, car) then bestD, best = d, car end
    end
    if best then return vehNames[getCarModel(best)] or "транспорт" end
    return "транспорт"
end

local function myCarName()
    if isCharInAnyCar(PLAYER_PED) then
        local car = storeCarCharIsInNoSave(PLAYER_PED)
        return vehNames[getCarModel(car)] or "служебный транспорт"
    end
    return "пешком"
end

local function toggleSiren()
    if isCharInAnyCar(PLAYER_PED) then
        local car = storeCarCharIsInNoSave(PLAYER_PED)
        switchCarSiren(car, not isCarSirenOn(car))
    end
end

-- Запуск/обновление таймера /z (10 минут)
local function trackZTimer(pid)
    if not pid or pid < 0 then return end
    local nick = sampIsPlayerConnected(pid) and playerName(pid) or ("ID " .. pid)
    local endT = os.clock() + 600
    for _, z in ipairs(zTimers) do
        if z.id == pid then
            z.nick, z.endTime, z.warned = nick, endT, false
            notify("Метка /z обновлена", nick .. " [" .. pid .. "] — 10:00", "info", 3.5)
            return
        end
    end
    zTimers[#zTimers + 1] = { id = pid, nick = nick, endTime = endT, warned = false }
    addLog("Метка /z на " .. nick .. " [" .. pid .. "]")
    notify("Метка /z активна", nick .. " [" .. pid .. "] — 10:00", "ok", 3.5)
end

-- =====================================================================
-- ВЫПОЛНЕНИЕ ОТЫГРОВОК
-- =====================================================================
local function splitLines(text)
    local lines, pos = {}, 1
    while true do
        local nl = text:find("\n", pos, true)
        local line = text:sub(pos, nl and nl - 1 or #text):gsub("\r", "")
        if #line > 0 then lines[#lines + 1] = line end
        if not nl then break end
        pos = nl + 1
    end
    return lines
end

local function fillUtf8(line, p)
    local id = tonumber(p.id)
    local nick = (id and sampIsPlayerConnected(id)) and playerName(id) or "гражданин"
    local mid = myId()
    local myNick = playerName(mid)
    local vars = {
        id = p.id or "", number = p.number or "", arg = p.arg or "",
        nick = nick, ru_nick = nick:gsub("_", " "),
        my_id = tostring(mid), my_nick = myNick,
        ru_name = (settings.ruName ~= "" and settings.ruName) or myNick:gsub("_", " "),
        rank = settings.rank, tag = settings.tag, callsign = settings.callsign,
        sex = settings.sex, zone = currentZone(), city = currentCity(),
        car = nearestCarName(), my_car = myCarName(),
        hp = tostring(getCharHealth(PLAYER_PED) or 100),
        ap = tostring(getCharArmour(PLAYER_PED) or 0),
        time = os.date("%H:%M:%S"), date = os.date("%d.%m.%Y"),
        unit = patrolUnitTag(), patrol_type = settings.patrolType or "LINCOLN",
        partner = (settings.patrolPartner ~= "" and settings.patrolPartner) or "один",
        status = settings.patrolStatus or "CODE 4", patrol_time = formatTime(patrol.elapsed)
    }
    return (line:gsub("{([%w_]+)}", function(k)
        local v = vars[k]
        if v == nil then return "{" .. k .. "}" end
        return tostring(v)
    end))
end

local function fill(line, p)
    return u8:decode(fillUtf8(line, p))
end

local RP_PREFIX = { "/me ", "/do ", "/todo ", "/try " }
local function isRpLine(line)
    for _, p in ipairs(RP_PREFIX) do
        if line:sub(1, #p) == p then return true end
    end
    return false
end

local function runText(text, params)
    if busy then
        notify("Отыгровка уже идёт", "Нажми Ctrl+Alt или /phstop для отмены", "warn", 3.0)
        return
    end
    local lines = splitLines(text)
    lua_thread.create(function()
        busy, cancelFlag = true, false
        rpStep, rpTotal = 0, #lines
        for idx, line in ipairs(lines) do
            if cancelFlag then break end
            rpStep = idx
            if line == "{pause}" then
                wait(1500)
            elseif line == "{siren}" then
                toggleSiren()
            elseif settings.rp or not isRpLine(line) then
                -- Защита прямо во время отыгровки: если цель внезапно вышла или её ID занял другой игрок
                if params and params.id and tonumber(params.id) then
                    local tid = tonumber(params.id)
                    if tid >= 0 and line:find("{id}", 1, true) then
                        if not sampIsPlayerConnected(tid) then
                            notify("Цель вышла из игры!", "Отыгровка остановлена — игрок [" .. tid .. "] оффнулся", "alert", 5.0)
                            cancelFlag = true
                            break
                        elseif params._expectedNick and params._expectedNick ~= "" and playerName(tid) ~= params._expectedNick then
                            notify("Подмена ID цели!", params._expectedNick .. " вышел, ID [" .. tid .. "] занял " .. playerName(tid), "alert", 6.0)
                            cancelFlag = true
                            break
                        end
                    end
                end
                local sentU8 = fillUtf8(line, params)
                -- Анти-флуд защита (мин. 550 мс между отправками)
                local sinceLast = os.clock() - (SMART.lastSendTime or 0)
                if sinceLast < 0.55 then wait(math.floor((0.55 - sinceLast) * 1000)) end
                if cancelFlag then break end
                SMART.lastSendTime = os.clock()
                sampSendChat(u8:decode(sentU8))
                local recNick = (params and params._expectedNick and params._expectedNick ~= "") and params._expectedNick
                    or (params and params.id and tonumber(params.id) and tonumber(params.id) >= 0 and sampIsPlayerConnected(tonumber(params.id)) and playerName(tonumber(params.id)))
                    or nil
                if sentU8:match("^/cuff%s") or sentU8 == "/cuff" then
                    patrol.cuffs = patrol.cuffs + 1
                    addLog("Задержание: " .. sentU8)
                    if recNick and SMART.record then SMART.record(recNick, "Задержание", sentU8) end
                elseif sentU8:match("^/arrest") then
                    patrol.arrests = patrol.arrests + 1
                    addLog("Арест: " .. sentU8)
                    if recNick and SMART.record then SMART.record(recNick, "Арест", "Доставлен в КПЗ") end
                elseif sentU8:match("^/writeticket%s") then
                    patrol.tickets = patrol.tickets + 1
                    addLog("Штраф: " .. sentU8)
                    if recNick and SMART.record then SMART.record(recNick, "Штраф", sentU8:gsub("^/writeticket%s+%d+%s*", "")) end
                elseif sentU8:match("^/su%s") then
                    patrol.wanteds = patrol.wanteds + 1
                    addLog("Розыск: " .. sentU8)
                    if recNick and SMART.record then SMART.record(recNick, "Розыск", sentU8:gsub("^/su%s+%d+%s*", "")) end
                elseif sentU8:match("^/z%s+(%d+)") then
                    local zid = tonumber(sentU8:match("^/z%s+(%d+)"))
                    trackZTimer(zid)
                    if recNick and SMART.record then SMART.record(recNick, "Метка /z", "Активное преследование") end
                end
                wait(settings.delayMs)
            end
        end
        busy, rpStep, rpTotal = false, 0, 0
    end)
end

local function parseArgs(template, arg)
    local p, rest = {}, arg or ""
    for key in template:gmatch("{(%w+)}") do
        if key == "arg" then
            p.arg = rest:match("^%s*(.-)%s*$")
            rest = ""
            if p.arg == "" then return nil, key end
        else
            local tok, r = rest:match("^%s*(%S+)%s*(.*)$")
            if not tok then return nil, key end
            p[key], rest = tok, r
        end
    end
    return p
end

local function runAction(a, arg)
    local p, missing = parseArgs(a.args or "", arg)
    if not p and missing == "id" and (a.args or ""):find("^{id}") then
        local nid
        if settings.aimMode and aimState.id >= 0 and (os.clock() - aimState.lastTime) <= settings.aimHoldSec and sampIsPlayerConnected(aimState.id) then
            nid = aimState.id
        else
            nid = (nearestPlayer(12))
        end
        if nid >= 0 then
            p, missing = parseArgs(a.args, nid .. " " .. (arg or ""))
            chat("Цель: {4DA6FF}" .. playerName(nid) .. " [" .. nid .. "]")
        end
    end
    if not p then
        chat("Использование: {4DA6FF}/" .. a.cmd .. " " .. (a.args or ""):gsub("{", "["):gsub("}", "]"))
        return
    end
    if p.id and tonumber(p.id) then
        local tid = tonumber(p.id)
        if not sampIsPlayerConnected(tid) then
            notify("Игрок не в игре!", "ID [" .. tid .. "] вышел из игры — действие /" .. a.cmd .. " отменено", "alert", 4.5)
            return
        end
        p._expectedNick = playerName(tid)
    end
    runText(a.text, p)
end

local function findAction(cmd)
    for _, a in ipairs(actions) do
        if a.cmd == cmd then return a end
    end
end

local function runFromMenu(a)
    local need = a.args or ""
    local st = getTargetStatus()
    local p = { id = tostring(st.id), number = tostring(numBuf[0]), arg = ffi.string(argBuf), _expectedNick = st.nick }
    if need:find("{id}", 1, true) and not st.canAct then
        notify(st.shortBadge, st.reason, (st.status == "offline" or st.status == "swapped") and "alert" or "warn", 4.5)
        return
    end
    if need:find("{arg}", 1, true) and p.arg == "" then
        notify("Нужен текст", "Заполни поле «Текст / причина» для /" .. a.cmd, "warn", 3.5)
        return
    end
    runText(a.text, p)
end

local function registerCommands()
    for name in pairs(registered) do
        pcall(sampUnregisterChatCommand, name)
    end
    registered = {}
    for _, a in ipairs(actions) do
        if a.cmd and #a.cmd > 0 and not registered[a.cmd] then
            registered[a.cmd] = true
            local action = a
            sampRegisterChatCommand(a.cmd, function(arg) runAction(action, arg) end)
        end
    end
end

-- =====================================================================
-- SAMP EVENTS, УМНЫЙ RP-ЧАТ И MDT-МОДУЛИ (RPCHAT / SMART)
-- =====================================================================
local function wrapDepTag(t)
    t = (t or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if t == "" then return "[?]" end
    if t:sub(1, 1) == "[" and t:sub(-1) == "]" then return t end
    return "[" .. t .. "]"
end

local function formatDepMessage(bodyUtf8)
    local sep = settings.depClosed and " - з.к. - " or " - "
    return "/d " .. wrapDepTag(settings.depMyTag) .. sep .. wrapDepTag(settings.depDstTag) .. ": " .. bodyUtf8
end

local function stripColors(s)
    return (s:gsub("{%x%x%x%x%x%x}", ""))
end

local function lowerCP(s)
    return (s:gsub(".", function(c)
        local b = c:byte()
        if b >= 192 and b <= 223 then return string.char(b + 32) end
        if b == 168 then return "\184" end
        return c:lower()
    end))
end

local function lowerU8(s)
    return lowerCP(u8:decode(s))
end

-- Умный RP-чат (заглавная буква, точка/вопрос, /me /do /todo /s /r /d, авто-маршрутизация IC/OOC)
local RPCHAT = {}
do
    local internalSend = false

    local function trim(s) return (s:match("^%s*(.-)%s*$") or "") end

    local function upperCharCP(b)
        if b >= 224 and b <= 255 then return string.char(b - 32) end
        if b == 184 then return "\168" end
        if b >= 97 and b <= 122 then return string.char(b - 32) end
        return string.char(b)
    end

    local function lowerCharCP(b)
        if b >= 192 and b <= 223 then return string.char(b + 32) end
        if b == 168 then return "\184" end
        if b >= 65 and b <= 90 then return string.char(b + 32) end
        return string.char(b)
    end

    local function isLetterCP(b)
        return (b >= 65 and b <= 90) or (b >= 97 and b <= 122)
            or (b >= 192 and b <= 255) or b == 168 or b == 184
    end

    local function capFirstCP(s)
        for i = 1, #s do
            local b = s:byte(i)
            if isLetterCP(b) then
                return s:sub(1, i - 1) .. upperCharCP(b) .. s:sub(i + 1)
            elseif b ~= 32 and b ~= 34 and b ~= 39 and b ~= 40 and b ~= 171 then
                break
            end
        end
        return s
    end

    local function lowFirstCP(s)
        for i = 1, #s do
            local b = s:byte(i)
            if isLetterCP(b) then
                -- Не ломаем аббревиатуры вроде "КПК", "МЮ", "ПДД" (если 2-я буква тоже заглавная)
                local b2 = s:byte(i + 1)
                if b2 and ((b2 >= 192 and b2 <= 223) or b2 == 168 or (b2 >= 65 and b2 <= 90)) then
                    return s
                end
                return s:sub(1, i - 1) .. lowerCharCP(b) .. s:sub(i + 1)
            elseif b ~= 32 then
                break
            end
        end
        return s
    end

    local function endsWithPunct(s)
        local last = s:sub(-1)
        return last == "." or last == "!" or last == "?" or last == ":" or last == "\"" or last == "\187"
    end

    -- Вопросительные слова в начале фразы (CP1251)
    local Q_WORDS = {}
    for _, w in ipairs({
        "кто", "что", "че", "чё", "где", "куда", "откуда", "когда", "почему", "зачем",
        "как", "какой", "какая", "какое", "какие", "сколько", "чей", "чья", "чьи",
        "разве", "неужели", "можно", "могу", "есть", "будешь", "будете", "знаешь", "знаете"
    }) do Q_WORDS[lowerCP(u8:decode(w))] = true end
    local Q_LI  = lowerCP(u8:decode(" ли "))
    local Q_LI2 = lowerCP(u8:decode(" ли$"))

    local function isQuestionCP(s)
        local low = lowerCP(s)
        local first = low:match("^[^A-Za-z\192-\255\168\184]*([A-Za-z\192-\255\168\184]+)")
        if first and Q_WORDS[first] then return true end
        if low:find(Q_LI, 1, true) or low:find(Q_LI2) then return true end
        return false
    end

    -- Словарь явных OOC / МГ слов (точное совпадение по границам слова, чтобы не ломать "бандит"/"склад"/"багажник"!)
    local OOC_EXACT = {}
    for _, w in ipairs({
        "админ", "админы", "админу", "админа", "репорт", "фрапс", "фрапшу", "фрапсил",
        "скрин", "скрины", "скринил", "форум", "форуме", "дискорд", "дискорде", "дс",
        "варн", "варна", "бан", "бана", "мут", "мута", "кик", "кикнуло", "кикнули",
        "краш", "крашнуло", "пинг", "фпс", "лаг", "лаги", "лагает", "афк", "офф", "оффнулся",
        "релог", "релогнусь", "дм", "дб", "тк", "ск", "мг", "пг", "рк", "жб",
        "таймкод", "рванка", "чит", "читы", "читер", "софт", "баг", "баги", "обнова",
        "сервер", "сервере", "кд", "оос", "ooc", "afk", "fps", "ping", "fraps", "discord", "admin", "report"
    }) do OOC_EXACT[lowerCP(u8:decode(w))] = true end

    local function hasOocWordCP(s)
        local low = lowerCP(s)
        for word in low:gmatch("[A-Za-z\192-\255\168\184]+") do
            if OOC_EXACT[word] then return true, word end
        end
        return false
    end

    local function stripEndSmiles(s)
        if not settings.rpChatStripSmiles then return s end
        return trim(s:gsub("%s+[%)%(]+$", ""):gsub("%s+[xXхХ][dDдД]+$", ""))
    end

    local function fmtIcCP(s)
        s = stripEndSmiles(trim(s))
        if #s == 0 then return s end
        s = capFirstCP(s)
        if not endsWithPunct(s) then
            s = s .. (isQuestionCP(s) and "?" or ".")
        end
        return s
    end

    local function fmtMeCP(s)
        s = trim(s)
        if #s == 0 then return s end
        s = lowFirstCP(s)
        -- Убираем одиночную точку в конце (многоточие "..." оставляем)
        if s:sub(-1) == "." and s:sub(-2) ~= ".." then
            s = s:sub(1, -2)
        end
        return s
    end

    local function fmtDoCP(s)
        s = trim(s)
        if #s == 0 then return s end
        s = capFirstCP(s)
        if not endsWithPunct(s) then
            s = s .. (isQuestionCP(s) and "?" or ".")
        end
        return s
    end

    local function fmtShoutCP(s)
        s = stripEndSmiles(trim(s))
        if #s == 0 then return s end
        s = capFirstCP(s)
        local last = s:sub(-1)
        if last ~= "!" and last ~= "?" then
            if last == "." and s:sub(-2) ~= ".." then s = s:sub(1, -2) end
            s = s .. "!"
        end
        return s
    end

    local function fmtTodoCP(body)
        local say, act = body:match("^(.-)%*(.+)$")
        if not say or not act then return body end
        say = capFirstCP(trim(say))
        if say:sub(-1) == "." and say:sub(-2) ~= ".." then say = say:sub(1, -2) end
        act = fmtMeCP(act)
        return say .. "*" .. act
    end

    function RPCHAT.processChat(msgCP)
        if internalSend or not settings.rpChat then return "raw", msgCP end
        local s = trim(msgCP or "")
        if #s == 0 then return "raw", msgCP end
        -- Экранирование: "\" в начале отправляет без автоформатирования
        if s:sub(1, 1) == "\\" and #s > 1 then
            return "ic", s:sub(2)
        end
        -- Чистые смайлики / цифры / одиночные символы не трогаем
        if s:match("^[:;=%(%)%+%-%?!%.%d%s]+$") then return "raw", msgCP end

        if settings.rpChatAutoRoute then
            -- (( текст -> /b текст
            local ooc = s:match("^%(%(%s*(.-)%s*%)?%)?$")
            if ooc and #ooc > 0 then
                return "cmd", "/b " .. ooc
            end
            -- ** текст -> /do Текст.
            local doBody = s:match("^%*%*%s*(.-)%s*%*?%*?$")
            if doBody and #doBody > 0 then
                return "cmd", "/do " .. fmtDoCP(doBody)
            end
            -- * текст -> /me текст
            local meBody = s:match("^%*%s*(.-)%s*%*?$")
            if meBody and #meBody > 0 then
                return "cmd", "/me " .. fmtMeCP(meBody)
            end
            -- Авто-определение OOC / МГ слов -> /b
            if settings.rpChatAntiMg then
                local isOoc = hasOocWordCP(s)
                if isOoc then
                    return "cmd", "/b " .. s, "OOC -> /b"
                end
            end
        end

        local formatted = fmtIcCP(s)
        if #formatted == 0 then return "raw", msgCP end
        return "ic", formatted
    end

    function RPCHAT.processCommand(cmdCP)
        if internalSend or not settings.rpChat then return cmdCP end
        local head, rest = cmdCP:match("^(/%a+)%s+(.+)$")
        if not head or not rest then return cmdCP end
        local low = head:lower()
        -- OOC-чаты и системные команды не трогаем
        if low == "/b" or low == "/rb" or low == "/n" or low == "/vr" or low == "/fb" or low == "/jb" or low == "/fam" or low == "/al" or low == "/rep" or low == "/report" then
            return cmdCP
        end
        if low == "/me" or low == "/try" then
            return head .. " " .. fmtMeCP(rest)
        elseif low == "/do" then
            return head .. " " .. fmtDoCP(rest)
        elseif low == "/todo" then
            return head .. " " .. fmtTodoCP(rest)
        elseif low == "/s" then
            return head .. " " .. fmtShoutCP(rest)
        elseif low == "/m" then
            return head .. " " .. fmtIcCP(rest)
        elseif low == "/w" then
            local wid, wbody = rest:match("^(%d+)%s+(.+)$")
            if wid and wbody then return head .. " " .. wid .. " " .. fmtIcCP(wbody) end
        elseif low == "/r" then
            -- Сохраняем префикс [тег] или Позывной: если есть
            local pref, body = rest:match("^(%[.-%]%s*)(.+)$")
            if not pref then pref, body = rest:match("^([^:]+:%s*)(.+)$") end
            if pref and body then return head .. " " .. pref .. fmtIcCP(body) end
            return head .. " " .. fmtIcCP(rest)
        elseif low == "/d" then
            local pref, body = rest:match("^([^:]+:%s*)(.+)$")
            if pref and body then return head .. " " .. pref .. fmtIcCP(body) end
            return head .. " " .. fmtIcCP(rest)
        end
        return cmdCP
    end

    function RPCHAT.sendRedirected(cmdCP)
        internalSend = true
        pcall(sampSendChat, cmdCP)
        internalSend = false
    end
end

-- Умные модули (MDT-досье, поиск по синонимам, мастер 10-55, жалоба за офф)
do
    -- Словарь синонимов для умного поиска статей УК и ПДД
    local LAW_SYNONYMS = {}
    local rawSyn = {
        { "нарко",   { "наркот", "укроп", "веществ", "психотроп", "семен", "трав" } },
        { "укроп",   { "наркот", "укроп", "веществ", "психотроп" } },
        { "встречк", { "встречн", "полос", "разметк" } },
        { "неподч",  { "неподчин", "невыполн", "требован", "сопротивл", "игнорир", "остановк" } },
        { "уход",    { "погоня", "скрыт", "побег", "неподчин", "остановк" } },
        { "погон",   { "скрыт", "неподчин", "остановк", "преслед" } },
        { "оск",     { "оскорб", "неуваж", "нецензур", "бран", "клевет", "унижен" } },
        { "мат",     { "нецензур", "оскорб", "бран", "хулиган" } },
        { "дм",      { "нападен", "убийств", "вред", "жизн", "огнестрел", "вооруж" } },
        { "оружи",   { "оружи", "огнестрел", "лиценз", "боеприпас", "патрон", "ношен" } },
        { "стрельб", { "огнестрел", "нападен", "оружи", "выстрел" } },
        { "пьян",    { "опьянен", "алкогол", "нетрезв" } },
        { "скорост", { "скорост", "превышен", "быстр", "лимит" } },
        { "парков",  { "парков", "стоянк", "остановк", "тротуар", "газон" } },
        { "дтп",     { "дтп", "авар", "столкновен", "наезд", "скрыт" } },
        { "взятк",   { "взятк", "подкуп", "коррупц", "дач" } },
        { "маск",    { "маск", "балаклав", "скрыва", "лиц" } },
        { "брон",    { "бронежилет", "экипировк" } },
        { "угон",    { "угон", "хищен", "краж", "транспорт" } },
        { "проник",  { "проникновен", "закрыт", "охран", "территор" } },
        { "красн",   { "светофор", "сигнал", "проезд", "перекрест" } },
        { "тониров", { "тониров", "стекл", "светопропуск" } },
        { "фар",     { "фар", "свет", "освещен", "габарит" } },
        { "ремен",   { "ремен", "безопасност" } },
        { "помех",   { "помех", "препятств", "движен", "работ" } },
        { "хулиг",   { "хулиган", "порядк", "вандал", "порч" } },
    }
    for _, pair in ipairs(rawSyn) do
        local key = lowerCP(u8:decode(pair[1]))
        local list = {}
        for _, t in ipairs(pair[2]) do list[#list + 1] = lowerCP(u8:decode(t)) end
        LAW_SYNONYMS[#LAW_SYNONYMS + 1] = { key = key, terms = list }
    end

    function SMART.matchLaw(qCP, hayCP)
        if qCP == "" then return true end
        if hayCP:find(qCP, 1, true) then return true end
        for _, entry in ipairs(LAW_SYNONYMS) do
            if qCP:find(entry.key, 1, true) or entry.key:find(qCP, 1, true) then
                for _, term in ipairs(entry.terms) do
                    if hayCP:find(term, 1, true) then return true end
                end
            end
        end
        return false
    end

    function SMART.record(nick, kind, details)
        if not nick or nick == "" or nick == "?" then return end
        local d = SMART.dossier[nick]
        if not d then
            -- Ограничиваем базу MDT до 150 записей
            local cnt, oldestK, oldestTs = 0, nil, math.huge
            for k, v in pairs(SMART.dossier) do
                cnt = cnt + 1
                if (v.ts or 0) < oldestTs then oldestTs = v.ts or 0; oldestK = k end
            end
            if cnt >= 150 and oldestK then SMART.dossier[oldestK] = nil end
            d = { count = 0, lastDate = "", lastZone = "", note = "", ts = 0, events = {} }
            SMART.dossier[nick] = d
        end
        d.count = (d.count or 0) + 1
        d.lastDate = os.date("%d.%m %H:%M")
        d.lastZone = currentZone()
        d.ts = os.time()
        d.events = d.events or {}
        d.events[#d.events + 1] = string.format("[%s] %s: %s", d.lastDate, kind, (details or ""):sub(1, 80))
        if #d.events > 12 then table.remove(d.events, 1) end
        save()
    end

    function SMART.get(nick)
        if not nick or nick == "" then return nil end
        return SMART.dossier[nick]
    end

    function SMART.copyOffReport(nick, id)
        local who = (nick and nick ~= "") and (nick .. " [" .. tostring(id) .. "]") or ("ID [" .. tostring(id) .. "]")
        local txt = string.format(
            "Нарушитель: %s\nНарушение: Офф от ареста / уход от RP\nДата/время: %s\nМесто: %s\nОфицер / Юнит: %s (%s) | Состав: %s",
            who, os.date("%d.%m.%Y %H:%M:%S"), currentZone(),
            (settings.ruName ~= "" and settings.ruName) or settings.callsign, patrolUnitTag(),
            (settings.patrolPartner ~= "" and settings.patrolPartner) or "соло"
        )
        safeSetClipboard(u8:decode(txt))
        notify("Шаблон жалобы скопирован", "Данные об оффнувшейся цели в буфере", "ok", 4.0)
    end

    SMART.STEPS_1055 = {
        { title = "1. Мегафон 10-55",      desc = "Доклад + требование остановки",   cmd = "55" },
        { title = "2. Отпечаток на фаре",  desc = "Коснуться задней фары авто",      cmd = "fara" },
        { title = "3. Запрос документов",  desc = "Представиться и проверить /pas",  cmd = "pas" },
        { title = "4. Проверка / Обыск",   desc = "Первичный обыск (или ПДД)",       cmd = "frl" },
        { title = "5. Завершить 10-55",    desc = "Доклад в /r, статус CODE 4",      cmd = "_finish" },
    }

    function SMART.runStep1055(idx)
        local step = SMART.STEPS_1055[idx]
        if not step then return end
        if idx == 1 then
            settings.patrolStatus = "10-55"; save()
        end
        if step.cmd == "_finish" then
            settings.patrolStatus = "CODE 4"; save()
            runText("/r [" .. patrolUnitTag() .. "] Завершил" .. settings.sex .. " 10-55 в районе {zone}, CODE 4.", {})
            SMART.step1055 = 0
            notify("10-55 завершён", "Статус юнита переключён на CODE 4", "ok", 3.0)
            return
        end
        local a = findAction(step.cmd)
        if a then
            runFromMenu(a)
            SMART.step1055 = idx
        end
    end

    SMART.STEPS_1066 = {
        { title = "1. Мегафон 10-66",     desc = "CODE 3 + требование остановки",   cmd = "66" },
        { title = "2. Тайзер (/t)",       desc = "Подготовить электрошокер",        cmd = "t" },
        { title = "3. Наручники + конвой",desc = "Задержание и конвой (10-15)",     cmd = "gc" },
        { title = "4. Полный обыск",      desc = "Обыск на запрещёнку (/fr)",       cmd = "fr" },
        { title = "5. Права Миранды",     desc = "Зачитать права задержанному",     cmd = "mr" },
        { title = "6. Арест + CODE 4",    desc = "Арестовать и закрыть ситуацию",   cmd = "_finish66" },
    }

    function SMART.runStep1066(idx)
        local step = SMART.STEPS_1066[idx]
        if not step then return end
        if idx == 1 then
            settings.patrolStatus = "10-66"; save()
        elseif idx == 3 then
            settings.patrolStatus = "10-15"; save()
        end
        if step.cmd == "_finish66" then
            settings.patrolStatus = "CODE 4"; save()
            local a = findAction("arr")
            if a then runFromMenu(a) end
            SMART.step1066 = 0
            notify("10-66 завершён", "Статус юнита переключён на CODE 4", "ok", 3.0)
            return
        end
        local a = findAction(step.cmd)
        if a then
            runFromMenu(a)
            SMART.step1066 = idx
        end
    end

    function SMART.togglePursuit()
        local pr = SMART.pursuit
        if pr.active then
            pr.active = false
            settings.patrolStatus = "CODE 4"; save()
            runText("/r [" .. patrolUnitTag() .. "] Прекратил" .. settings.sex .. " преследование в районе {zone}, CODE 4.", {})
            notify("Погоня завершена", "Статус юнита возвращён на CODE 4", "ok", 3.0)
            return
        end
        local st = getTargetStatus()
        pr.active = true
        pr.targetId = st.canAct and st.id or -1
        pr.targetNick = st.canAct and st.nick or ""
        pr.lastZone = currentZone()
        pr.lastPing = os.clock()
        settings.patrolStatus = "CODE 3"; save()
        if st.canAct then
            runText("/pursuit {id}\n/r [" .. patrolUnitTag() .. "] Веду погоню за делом N{id} (" .. st.nick .. "), район {zone}, CODE 3!", {
                id = tostring(st.id), _expectedNick = st.nick
            })
        else
            runText("/r [" .. patrolUnitTag() .. "] Начал" .. settings.sex .. " активную погоню в районе {zone}, CODE 3!", {})
        end
        notify("Режим погони ВКЛ", "Статус CODE 3 — буду подсказывать смену района", "warn", 4.0)
    end

    function SMART.sendPursuit1020()
        local pr = SMART.pursuit
        pr.lastZone = currentZone()
        pr.lastPing = os.clock()
        runText("/r [" .. patrolUnitTag() .. "] Погоня продолжается, 10-20: район {zone}, CODE 3!", {})
    end

    function SMART.tickPursuit(now)
        local pr = SMART.pursuit
        if not pr.active then return end
        local z = currentZone()
        if z ~= pr.lastZone and (now - pr.lastPing) >= 25 then
            pr.lastZone = z
            pr.lastPing = now
            notify("Погоня: новый район!", "Сейчас: " .. z .. " — обнови 10-20 в /r", "info", 5.0)
        elseif (now - pr.lastPing) >= 50 then
            pr.lastPing = now
            notify("Погоня: напомни 10-20", "Район: " .. z .. " (CODE 3)", "info", 4.5)
        end
    end

    -- Авто-Sport режим (/style при посадке за руль с умной проверкой ответа сервера)
    local AS_SPORT   = lowerCP(u8:decode("спорт"))
    local AS_COMFORT = lowerCP(u8:decode("комфорт"))
    local AS_ERRS = {
        lowerCP(u8:decode("не установ")), lowerCP(u8:decode("нет твин")),
        lowerCP(u8:decode("недоступ")), lowerCP(u8:decode("нельзя")),
        lowerCP(u8:decode("отсутств")), lowerCP(u8:decode("тюнинг")),
    }

    local function isDriverNow()
        if not isCharInAnyCar(PLAYER_PED) then return false, nil end
        local car = storeCarCharIsInNoSave(PLAYER_PED)
        if not car then return false, nil end
        local ok, drv = pcall(getDriverOfCar, car)
        if ok and drv == PLAYER_PED then return true, car end
        return false, nil
    end

    function SMART.tickAutoSport(now)
        local as = SMART.autoSport
        local drv, car = isDriverNow()
        if not drv then
            as.lastCar, as.enterCar, as.pending = nil, nil, false
            return
        end
        if car ~= as.lastCar then
            as.lastCar = car
            as.pending = false
            as.tries = 0
            if settings.autoSport then
                as.enterCar = car
                as.enterAt = now + 0.90
            end
        end
        if as.enterCar and as.enterCar == car and now >= as.enterAt then
            if settings.autoSport and not busy and not sampIsDialogActive() and not sampIsChatInputActive() then
                as.enterCar = nil
                as.pending = true
                as.tries = 1
                as.ts = now
                SMART.lastSendTime = now
                sampSendChat("/style")
            end
        end
        if as.pending and (now - as.ts) > 3.5 then
            as.pending = false
        end
    end

    function SMART.onAutoSportMsg(lowCP)
        local as = SMART.autoSport
        if not as.pending or (os.clock() - as.ts) > 3.5 then return end
        if lowCP:find("sport", 1, true) or lowCP:find(AS_SPORT, 1, true) then
            as.pending = false
            notify("Auto-Sport", "Режим езды Sport включён", "ok", 2.5)
            return
        end
        if lowCP:find("comfort", 1, true) or lowCP:find(AS_COMFORT, 1, true) then
            if as.tries < 2 then
                as.tries = 2
                as.ts = os.clock()
                lua_thread.create(function()
                    wait(650)
                    local drv = isDriverNow()
                    if drv and as.pending and settings.autoSport then
                        SMART.lastSendTime = os.clock()
                        sampSendChat("/style")
                    end
                end)
            else
                as.pending = false
            end
            return
        end
        for _, ep in ipairs(AS_ERRS) do
            if lowCP:find(ep, 1, true) then
                as.pending = false
                return
            end
        end
    end

    -- Авто-пробив /find (живой GPS-трекинг любого игрока, не только в розыске)
    local AF_HIDE = {
        lowerCP(u8:decode("местополож")), lowerCP(u8:decode("отмечен")),
        lowerCP(u8:decode("на радаре")),  lowerCP(u8:decode("маркер")),
        lowerCP(u8:decode("найден")),     "gps",
    }
    local AF_FLOOD = { lowerCP(u8:decode("флуд")), lowerCP(u8:decode("часто")), lowerCP(u8:decode("подожд")) }
    local AF_MASK  = lowerCP(u8:decode("маск"))

    function SMART.startAutoFind(pid)
        local id = tonumber(pid)
        if not id or id < 0 then
            local st = getTargetStatus()
            if not st.canAct then
                notify("Авто /find", "Сначала выбери цель (ID или /afind [id])", "warn", 3.5)
                return false
            end
            id = st.id
        end
        if not sampIsPlayerConnected(id) then
            notify("Авто /find", "Игрок с ID [" .. id .. "] не в игре!", "alert", 3.5)
            return false
        end
        local nick = playerName(id)
        local af = SMART.autoFind
        local now = os.clock()
        af.active = true
        af.id = id
        af.nick = nick
        af.pausedNear = false
        af.count = 0
        af.lastSend = 0
        af.nextAt = now
        af.suppressUntil = 0
        if targetId[0] ~= id then setTarget(id) end
        addLog("Авто /find ВКЛ: " .. nick .. " [" .. id .. "]")
        notify("Авто /find ВКЛ", string.format("%s [%d] — каждые %d сек", nick, id, math.max(4, settings.autoFindSec or 7)), "ok", 4.0)
        return true
    end

    function SMART.stopAutoFind(reason, kind)
        local af = SMART.autoFind
        if not af.active then return end
        local who = af.nick .. " [" .. af.id .. "]"
        af.active = false
        af.pausedNear = false
        addLog("Авто /find СТОП: " .. who)
        notify("Авто /find остановлен", reason or ("Трекинг " .. who .. " выключен"), kind or "info", 3.5)
    end

    function SMART.toggleAutoFind(pid)
        local af = SMART.autoFind
        local id = tonumber(pid)
        if af.active and (not id or id == af.id) then
            SMART.stopAutoFind()
            return false
        end
        return SMART.startAutoFind(id)
    end

    function SMART.tickAutoFind(now)
        local af = SMART.autoFind
        if not af.active then return end
        if not sampIsPlayerConnected(af.id) then
            SMART.stopAutoFind(af.nick .. " [" .. af.id .. "] вышел из игры!", "alert")
            return
        end
        local curNick = playerName(af.id)
        if af.nick ~= "" and curNick ~= af.nick then
            SMART.stopAutoFind("ID [" .. af.id .. "] занял другой игрок (" .. curNick .. ")!", "alert")
            return
        end
        local info = playerInfo(af.id)
        if settings.autoFindPauseNear ~= false and info and info.inStream and (info.dist or 999) <= 35 then
            af.pausedNear = true
            return
        elseif af.pausedNear then
            af.pausedNear = false
            af.nextAt = math.min(af.nextAt, now + 1.2)
        end
        if now >= af.nextAt and not busy and not sampIsDialogActive() and not sampIsChatInputActive()
            and (now - (SMART.lastSendTime or 0)) >= 0.65 then
            af.lastSend = now
            af.count = af.count + 1
            af.suppressUntil = now + 2.5
            af.nextAt = now + math.max(4, settings.autoFindSec or 7)
            SMART.lastSendTime = now
            sampSendChat("/find " .. af.id)
        end
    end

    function SMART.onAutoFindMsg(lowCP)
        local af = SMART.autoFind
        if not af.active or os.clock() > af.suppressUntil then return nil end
        for _, fl in ipairs(AF_FLOOD) do
            if lowCP:find(fl, 1, true) then
                af.nextAt = os.clock() + math.max(8, (settings.autoFindSec or 7) + 3)
                return nil
            end
        end
        if lowCP:find(AF_MASK, 1, true) and af.count == 1 then
            notify("Авто /find: цель в маске", af.nick .. " [" .. af.id .. "] — GPS временно недоступен", "warn", 4.0)
        end
        if settings.autoFindHideChat and af.count > 1 then
            for _, hp in ipairs(AF_HIDE) do
                if lowCP:find(hp, 1, true) then return false end
            end
        end
        return nil
    end
end

function sampev.onSendChat(msg)
    local mode, out, hint = RPCHAT.processChat(msg)
    if mode == "ic" and out ~= msg then
        return { out }
    elseif mode == "cmd" then
        if hint then notify("RP-чат (" .. hint .. ")", u8(out):sub(1, 70), "info", 2.5) end
        RPCHAT.sendRedirected(out)
        return false
    end
end

function sampev.onSendCommand(cmd)
    -- Отслеживаем ручной ввод /z [id]
    local zid = cmd:match("^/[zZ]%s+(%d+)")
    if zid then
        trackZTimer(tonumber(zid))
    end

    local cur = cmd
    -- Авто-тег в рации департамента (/d текст -> /d [ЛСПД] - [МЮ]: текст)
    local dbody = cur:match("^/[dD]%s+(.+)$")
    if dbody then
        if settings.depAutoTag and not dbody:find("^%[") then
            cur = u8:decode(formatDepMessage(u8(dbody)))
            dbody = cur:match("^/[dD]%s+(.+)$") or dbody
        end
        -- Защита от случайной отправки в гос. волну /d (опечатки, отсутствие тегов, ООС, англ. раскладка)
        if settings.depSafe and not internalSend then
            local now = os.clock()
            local sameRetry = SMART.depLastBlocked and SMART.depLastBlocked.cmd == cur and (now - SMART.depLastBlocked.t) <= 6.0
            if sameRetry then
                SMART.depLastBlocked = nil
            else
                local warnReason = nil
                local trimmed = dbody:gsub("^%s+", ""):gsub("%s+$", "")
                if #trimmed < 4 then
                    warnReason = "слишком короткое сообщение (мисклик?)"
                elseif trimmed:find("((", 1, true) or trimmed:find("))", 1, true) then
                    warnReason = "похоже на ООС-скобки (( )) в гос. волне!"
                elseif not trimmed:find("^%[.-%]") then
                    warnReason = "нет тегов фракции [Тег] - [Кому]: (включи Авто-тег!)"
                else
                    local bodyOnly = trimmed:gsub("^%[.-%][^:]*:%s*", "")
                    local cleanLat = bodyOnly:gsub("%b[]", ""):gsub("[Cc][Oo][Dd][Ee]", ""):gsub("[Ff][Bb][Ii]", "")
                        :gsub("[Ss][Ww][Aa][Tt]", ""):gsub("[Ll][Ss][Pp][Dd]", ""):gsub("[Ss][Ff][Pp][Dd]", "")
                        :gsub("[Ll][Vv][Pp][Dd]", ""):gsub("[Rr][Cc][Ss][Dd]", ""):gsub("[Ii][Dd]", "")
                    local latCnt, cyrCnt = 0, 0
                    for i = 1, #cleanLat do
                        local b = cleanLat:byte(i)
                        if (b >= 65 and b <= 90) or (b >= 97 and b <= 122) then latCnt = latCnt + 1
                        elseif b >= 192 or b == 168 or b == 184 then cyrCnt = cyrCnt + 1 end
                    end
                    if latCnt >= 4 and cyrCnt == 0 then
                        warnReason = "похоже на английскую раскладку!"
                    end
                end
                if warnReason then
                    SMART.depLastBlocked = { cmd = cur, t = now }
                    notify("Защита /d сработала!", warnReason .. "\nПовтори /d ещё раз за 6 сек, если точно нужно отправить.", "alert", 6.0)
                    addLog("Защита /d: заблокировано (" .. warnReason .. ")")
                    return false
                end
            end
        end
    end

    -- Умное RP-форматирование команд (/me, /do, /todo, /try, /s, /m, /r, /d, /w)
    cur = RPCHAT.processCommand(cur)
    if cur ~= cmd then
        return { cur }
    end
end

local PAT = {
    rozysk  = u8:decode("розыск"),
    proshu  = u8:decode("прошу"),
    vydayte = u8:decode("выдайте"),
    obyav1  = u8:decode("объявить"),
    obyav2  = u8:decode("обьявить"),
    stepen  = u8:decode("(%d)%s*степени[^%d]*(%d+)%.?%s*.-ричина:%s*(.+)$"),
    code0   = u8:decode("код 0"),
    help    = u8:decode("срочно нужна помощь"),
}

function sampev.onServerMessage(color, text)
    local cleanCP = stripColors(text)
    local low = lowerCP(cleanCP)
    SMART.onAutoSportMsg(low)
    if SMART.onAutoFindMsg(low) == false then return false end
    if not settings.radioIntercept then return end

    -- 1. Перехват запроса на выдачу розыска в /r
    if low:find(PAT.rozysk, 1, true) and (low:find(PAT.proshu, 1, true) or low:find(PAT.vydayte, 1, true) or low:find(PAT.obyav1, 1, true) or low:find(PAT.obyav2, 1, true)) then
        local lvl, pid, reason = low:match(PAT.stepen)
        if reason then
            -- Берём оригинальный регистр причины из cleanCP
            local origReason = cleanCP:match(".-" .. u8:decode("ричина:%s*(.+)$"))
            if origReason then reason = origReason end
        end
        if not pid then
            pid, lvl, reason = cleanCP:match("[Ii][Dd]%s*(%d+)%s+(%d)%s+(.+)$")
        end
        if pid and lvl and reason then
            reason = u8(reason:gsub("%s+$", ""))
            radioReq = { id = tonumber(pid), lvl = tonumber(lvl), reason = reason, t = os.clock() }
            notify("Запрос розыска в /r", string.format("ID %d (%d*) %s\nТапни «+SU» на тач-панели", radioReq.id, radioReq.lvl, reason), "warn", 10.0)
            return
        end
    end

    -- 2. Тревога / запрос подкрепления (CODE 0 / срочно нужна помощь)
    if low:find("code 0", 1, true) or low:find(PAT.code0, 1, true) or low:find(PAT.help, 1, true) then
        notify("ТРЕВОГА В РАЦИИ!", u8(cleanCP):sub(1, 90), "alert", 6.5)
    end
end

-- =====================================================================
-- ИНИЦИАЛИЗАЦИЯ MIMGUI
-- =====================================================================
imgui.OnInitialize(function()
    imgui.GetIO().IniFilename = nil

    -- Android / MonetLoader safe font setup (без Windows системной папки шрифтов)
    local fonts = imgui.GetIO().Fonts
    local cyrRanges = fonts:GetGlyphRangesCyrillic()
    local mobFont = ROOT .. SEP .. "resource" .. SEP .. "fonts" .. SEP .. "trebucbd.ttf"
    if not doesFileExist(mobFont) then mobFont = ROOT .. SEP .. "lib" .. SEP .. "Trebucbd.ttf" end

    if fa then
        local cfg = imgui.ImFontConfig()
        cfg.MergeMode = true
        cfg.PixelSnapH = true
        cfg.GlyphMinAdvanceX = 14.0
        local iconRanges = imgui.new.ImWchar[3](0xe005, 0xf8ff, 0)
        pcall(function()
            fonts:AddFontFromMemoryCompressedBase85TTF(fa.get_font_data_base85("solid"), 14.0, cfg, iconRanges)
        end)
        if doesFileExist(mobFont) then
            fontBig = fonts:AddFontFromFileTTF(mobFont, 19.0, nil, cyrRanges)
            local cfg2 = imgui.ImFontConfig()
            cfg2.MergeMode = true
            cfg2.PixelSnapH = true
            cfg2.GlyphMinAdvanceX = 16.0
            pcall(function()
                fonts:AddFontFromMemoryCompressedBase85TTF(fa.get_font_data_base85("solid"), 17.0, cfg2, iconRanges)
            end)
        end
    elseif doesFileExist(mobFont) then
        fontBig = fonts:AddFontFromFileTTF(mobFont, 19.0, nil, cyrRanges)
    end

    local st = imgui.GetStyle()
    st.WindowRounding = 12
    st.ChildRounding = 9
    st.FrameRounding = 8
    st.GrabRounding = 7
    st.ScrollbarRounding = 8
    st.ScrollbarSize = 18
    st.ItemSpacing = imgui.ImVec2(8, 8)
    st.FramePadding = imgui.ImVec2(10, 7)
    st.TouchExtraPadding = imgui.ImVec2(4, 4)
    st.WindowBorderSize = 1
    st.ChildBorderSize = 1

    st.Colors[imgui.Col.Text]           = C_TEXT
    st.Colors[imgui.Col.TextDisabled]   = C_DIM
    st.Colors[imgui.Col.WindowBg]       = C_BG_MAIN
    st.Colors[imgui.Col.ChildBg]        = C_BG_CARD
    st.Colors[imgui.Col.PopupBg]        = imgui.ImVec4(0.085, 0.095, 0.115, 0.98)
    st.Colors[imgui.Col.FrameBg]        = imgui.ImVec4(0.125, 0.140, 0.172, 1.0)
    st.Colors[imgui.Col.FrameBgHovered] = imgui.ImVec4(0.165, 0.185, 0.228, 1.0)
    st.Colors[imgui.Col.FrameBgActive]  = imgui.ImVec4(0.200, 0.235, 0.300, 1.0)
    st.Colors[imgui.Col.Separator]      = imgui.ImVec4(1.00, 1.00, 1.00, 0.08)
    st.Colors[imgui.Col.ScrollbarBg]    = imgui.ImVec4(0.05, 0.06, 0.08, 0.45)
    SMART.imguiReady = true
    applyTheme()
end)

-- =====================================================================
-- АНИМИРОВАННЫЕ ФОНЫ (ECLIPSE-ПРЕСЕТЫ) + ДЕКОДЕР СВОИХ GIF / PNG / JPG
-- =====================================================================
local function colU32(r, g, b, a)
    return imgui.GetColorU32Vec4(imgui.ImVec4(clamp01(r), clamp01(g), clamp01(b), clamp01(a)))
end

local function drawGradientRect(dl, pMin, pMax, vertical, alpha)
    local a = alpha or 1.0
    local c1 = colU32(C_GRAD1.x, C_GRAD1.y, C_GRAD1.z, a)
    local c2 = colU32(C_GRAD2.x, C_GRAD2.y, C_GRAD2.z, a)
    if vertical then
        dl:AddRectFilledMultiColor(pMin, pMax, c1, c1, c2, c2)
    else
        dl:AddRectFilledMultiColor(pMin, pMax, c1, c2, c2, c1)
    end
end

local BG = {}
do
    local function b_band(a, b)
        if bitlib then return bitlib.band(a, b) end
        local res, p = 0, 1
        while a > 0 and b > 0 do
            if (a % 2 == 1) and (b % 2 == 1) then res = res + p end
            a = math.floor(a / 2); b = math.floor(b / 2); p = p * 2
        end
        return res
    end
    local function b_rshift(a, n)
        if bitlib then return bitlib.rshift(a, n) end
        return math.floor(a / (2 ^ n))
    end
    local function b_lshift(a, n)
        if bitlib then return bitlib.lshift(a, n) end
        return a * (2 ^ n)
    end

    local bgFiles = {}
    local customBg = {
        loadedName = nil, frames = {}, delays = {}, w = 16, h = 9,
        curIdx = 1, lastSwitch = 0, err = nil, info = ""
    }
    BG.files = bgFiles
    BG.custom = customBg

    local function ensureBgDir()
        local pdir = ROOT .. SEP .. "PoliceHelper"
        if not doesDirectoryExist(pdir) then createDirectory(pdir) end
        if not doesDirectoryExist(BG_DIR) then createDirectory(BG_DIR) end
    end

local function isImageExt(name)
    local low = name:lower()
    return low:match("%.gif$") or low:match("%.png$") or low:match("%.jpg$") or low:match("%.jpeg$") or low:match("%.bmp$")
end

local function scanBackgroundFiles()
    for i = #bgFiles, 1, -1 do bgFiles[i] = nil end
    ensureBgDir()
    if lfs then
        local ok, iter, dirObj = pcall(lfs.dir, BG_DIR)
        if ok then
            for entry in iter, dirObj do
                if entry ~= "." and entry ~= ".." and entry:lower() ~= "readme.txt" then
                    local full = BG_DIR .. entry
                    local attr = lfs.attributes(full)
                    if attr then
                        if attr.mode == "file" and isImageExt(entry) then
                            bgFiles[#bgFiles + 1] = { name = entry, isDir = false }
                        elseif attr.mode == "directory" then
                            bgFiles[#bgFiles + 1] = { name = entry, isDir = true }
                        end
                    end
                end
            end
        end
    elseif findFirstFile then
        local h, fname = findFirstFile(BG_DIR .. "*")
        while fname do
            if fname ~= "." and fname ~= ".." and fname:lower() ~= "readme.txt" then
                if isImageExt(fname) then
                    bgFiles[#bgFiles + 1] = { name = fname, isDir = false }
                elseif doesDirectoryExist(BG_DIR .. fname) then
                    bgFiles[#bgFiles + 1] = { name = fname, isDir = true }
                end
            end
            fname = findNextFile(h)
        end
        if h and findClose then pcall(findClose, h) end
    end
    table.sort(bgFiles, function(a, b) return a.name:lower() < b.name:lower() end)
end

local function releaseCustomBg()
    for _, tex in ipairs(customBg.frames) do
        if tex then pcall(imgui.ReleaseTexture, tex) end
    end
    customBg.frames = {}
    customBg.delays = {}
    customBg.curIdx = 1
    customBg.err = nil
    customBg.info = ""
end

local function u16le(s, p)
    local b1, b2 = s:byte(p, p + 1)
    return (b1 or 0) + (b2 or 0) * 256
end

local function packU16le(v)
    v = math.floor(v) % 65536
    return string.char(v % 256, math.floor(v / 256) % 256)
end

local function packU32le(v)
    v = math.floor(v)
    local b0 = v % 256; v = math.floor(v / 256)
    local b1 = v % 256; v = math.floor(v / 256)
    local b2 = v % 256; v = math.floor(v / 256)
    local b3 = v % 256
    return string.char(b0, b1, b2, b3)
end

local function readImageDims(path)
    local f = io.open(path, "rb")
    if not f then return 16, 9 end
    local head = f:read(32) or ""
    f:close()
    -- PNG header
    if head:sub(1, 8) == "\137PNG\r\n\26\n" and #head >= 24 then
        local b1, b2, b3, b4 = head:byte(17, 20)
        local c1, c2, c3, c4 = head:byte(21, 24)
        local w = ((b1 * 256 + b2) * 256 + b3) * 256 + b4
        local h = ((c1 * 256 + c2) * 256 + c3) * 256 + c4
        if w > 0 and h > 0 then return w, h end
    end
    -- BMP header
    if head:sub(1, 2) == "BM" and #head >= 26 then
        local w = u16le(head, 19) + u16le(head, 21) * 65536
        local h = u16le(head, 23) + u16le(head, 25) * 65536
        if w > 0 and h > 0 then return w, h end
    end
    return 16, 9
end

-- Чистый декодер GIF87a / GIF89a -> список 32-bit BGRA BMP-буферов + задержки
local function decodeGifToBmpBuffers(path, maxFrames, maxDim)
    maxFrames = maxFrames or 90
    maxDim = maxDim or 480
    local f = io.open(path, "rb")
    if not f then return nil, "Не удалось открыть файл" end
    local data = f:read("*a")
    f:close()
    if not data or #data < 14 then return nil, "Файл слишком короткий" end
    local sig = data:sub(1, 6)
    if sig ~= "GIF87a" and sig ~= "GIF89a" then return nil, "Неверный заголовок GIF" end

    local sw = u16le(data, 7)
    local sh = u16le(data, 9)
    if sw <= 0 or sh <= 0 or sw > 4096 or sh > 4096 then return nil, "Некорректный размер GIF" end
    local packed = data:byte(11) or 0
    local bgIdx  = data:byte(12) or 0
    local pos = 14

    local gct = {}
    if b_band(packed, 0x80) ~= 0 then
        local gctSz = b_lshift(1, b_band(packed, 0x07) + 1)
        for i = 0, gctSz - 1 do
            local r, g, b = data:byte(pos, pos + 2)
            gct[i] = (r or 0) * 65536 + (g or 0) * 256 + (b or 0)
            pos = pos + 3
        end
    end

    local totalPx = sw * sh
    local bgCol = gct[bgIdx] or 0
    local canvas = {}
    for i = 1, totalPx do canvas[i] = bgCol end

    local step = math.max(1, math.ceil(math.max(sw, sh) / maxDim))
    local ow = math.max(1, math.floor((sw + step - 1) / step))
    local oh = math.max(1, math.floor((sh + step - 1) / step))
    local bmpHeader = "BM" .. packU32le(54 + ow * oh * 4) .. "\0\0\0\0" .. packU32le(54)
        .. packU32le(40) .. packU32le(ow) .. packU32le(oh)
        .. packU16le(1) .. packU16le(32) .. packU32le(0) .. packU32le(ow * oh * 4)
        .. string.rep("\0", 16)

    local function snapshotBmp()
        local rows = { bmpHeader }
        local rc = 1
        local rowChars = {}
        for oy = oh - 1, 0, -1 do
            local sy = math.min(sh - 1, oy * step)
            local base = sy * sw
            local k = 0
            for ox = 0, ow - 1 do
                local sx = math.min(sw - 1, ox * step)
                local rgb = canvas[base + sx + 1] or 0
                local r = math.floor(rgb / 65536) % 256
                local g = math.floor(rgb / 256) % 256
                local b = rgb % 256
                k = k + 1
                rowChars[k] = string.char(b, g, r, 255)
            end
            rc = rc + 1
            rows[rc] = table.concat(rowChars, "", 1, k)
        end
        return table.concat(rows)
    end

    local buffers, delays = {}, {}
    local gceDelay, gceDisposal, gceTransFlag, gceTransIdx = 8, 0, false, -1
    local dlen = #data

    while pos <= dlen do
        local intro = data:byte(pos)
        pos = pos + 1
        if intro == 0x3B then -- Trailer
            break
        elseif intro == 0x21 then -- Extension
            local label = data:byte(pos) or 0
            pos = pos + 1
            if label == 0xF9 then -- Graphic Control Extension
                local sz = data:byte(pos) or 0
                pos = pos + 1
                if sz >= 4 then
                    local pf = data:byte(pos) or 0
                    gceDisposal  = b_band(b_rshift(pf, 2), 0x07)
                    gceTransFlag = b_band(pf, 0x01) ~= 0
                    gceDelay     = u16le(data, pos + 1)
                    gceTransIdx  = data:byte(pos + 3) or -1
                end
                pos = pos + sz
                while pos <= dlen do
                    local bl = data:byte(pos) or 0
                    pos = pos + 1
                    if bl == 0 then break end
                    pos = pos + bl
                end
            else
                while pos <= dlen do
                    local bl = data:byte(pos) or 0
                    pos = pos + 1
                    if bl == 0 then break end
                    pos = pos + bl
                end
            end
        elseif intro == 0x2C then -- Image Descriptor
            local ix = u16le(data, pos)
            local iy = u16le(data, pos + 2)
            local iw = u16le(data, pos + 4)
            local ih = u16le(data, pos + 6)
            local iflags = data:byte(pos + 8) or 0
            pos = pos + 9

            local ct = gct
            if b_band(iflags, 0x80) ~= 0 then
                ct = {}
                local lctSz = b_lshift(1, b_band(iflags, 0x07) + 1)
                for i = 0, lctSz - 1 do
                    local r, g, b = data:byte(pos, pos + 2)
                    ct[i] = (r or 0) * 65536 + (g or 0) * 256 + (b or 0)
                    pos = pos + 3
                end
            end
            local interlaced = b_band(iflags, 0x40) ~= 0
            local minCode = data:byte(pos) or 8
            pos = pos + 1

            -- Собираем все LZW подблоки
            local chunks = {}
            while pos <= dlen do
                local bl = data:byte(pos) or 0
                pos = pos + 1
                if bl == 0 then break end
                chunks[#chunks + 1] = data:sub(pos, pos + bl - 1)
                pos = pos + bl
            end

            if #buffers < maxFrames and iw > 0 and ih > 0 and minCode >= 2 and minCode <= 11 then
                local prevCanvas = nil
                if gceDisposal == 3 then
                    prevCanvas = {}
                    for i = 1, totalPx do prevCanvas[i] = canvas[i] end
                end

                local lzw = table.concat(chunks)
                local lzwLen = #lzw
                local clearCode = b_lshift(1, minCode)
                local eoiCode = clearCode + 1
                local codeSize = minCode + 1
                local codeMask = b_lshift(1, codeSize) - 1
                local nextCode = eoiCode + 1
                local prefix, suffix, stk = {}, {}, {}

                local bitBuf, bitCnt, bytePos = 0, 0, 1
                local oldCode, firstChar = -1, 0
                local pxOut, maxOut = 0, iw * ih

                -- Маппинг строки при interlace
                local rowMap = nil
                if interlaced then
                    rowMap = {}
                    local dst = 0
                    local passes = { { 0, 8 }, { 4, 8 }, { 2, 4 }, { 1, 2 } }
                    for _, ps in ipairs(passes) do
                        for y = ps[1], ih - 1, ps[2] do
                            rowMap[dst] = y
                            dst = dst + 1
                        end
                    end
                end

                local function emitPixel(cIdx)
                    if pxOut >= maxOut then return end
                    local lx = pxOut % iw
                    local ly = math.floor(pxOut / iw)
                    if rowMap then ly = rowMap[ly] or ly end
                    pxOut = pxOut + 1
                    if gceTransFlag and cIdx == gceTransIdx then return end
                    local gx, gy = ix + lx, iy + ly
                    if gx >= 0 and gx < sw and gy >= 0 and gy < sh then
                        canvas[gy * sw + gx + 1] = ct[cIdx] or 0
                    end
                end

                while pxOut < maxOut do
                    while bitCnt < codeSize and bytePos <= lzwLen do
                        bitBuf = bitBuf + b_lshift(lzw:byte(bytePos), bitCnt)
                        bitCnt = bitCnt + 8
                        bytePos = bytePos + 1
                    end
                    if bitCnt < codeSize then break end
                    local code = b_band(bitBuf, codeMask)
                    bitBuf = b_rshift(bitBuf, codeSize)
                    bitCnt = bitCnt - codeSize

                    if code == clearCode then
                        codeSize = minCode + 1
                        codeMask = b_lshift(1, codeSize) - 1
                        nextCode = eoiCode + 1
                        oldCode = -1
                    elseif code == eoiCode then
                        break
                    else
                        local top = 0
                        local inCode = code
                        if code >= nextCode then
                            if oldCode < 0 then break end
                            top = top + 1
                            stk[top] = firstChar
                            code = oldCode
                        end
                        while code >= clearCode do
                            top = top + 1
                            stk[top] = suffix[code] or 0
                            local p = prefix[code]
                            if not p or top > 4096 then break end
                            code = p
                        end
                        firstChar = code
                        top = top + 1
                        stk[top] = firstChar
                        for s = top, 1, -1 do emitPixel(stk[s]) end

                        if oldCode >= 0 and nextCode < 4096 then
                            prefix[nextCode] = oldCode
                            suffix[nextCode] = firstChar
                            nextCode = nextCode + 1
                            if nextCode == (codeMask + 1) and codeSize < 12 then
                                codeSize = codeSize + 1
                                codeMask = b_lshift(1, codeSize) - 1
                            end
                        end
                        oldCode = inCode
                    end
                end

                buffers[#buffers + 1] = snapshotBmp()
                local dSec = (gceDelay or 0) * 0.01
                delays[#delays + 1] = (dSec < 0.02) and 0.08 or dSec

                if gceDisposal == 2 then
                    for dy = 0, ih - 1 do
                        local gy = iy + dy
                        if gy >= 0 and gy < sh then
                            local base = gy * sw
                            for dx = 0, iw - 1 do
                                local gx = ix + dx
                                if gx >= 0 and gx < sw then canvas[base + gx + 1] = bgCol end
                            end
                        end
                    end
                elseif gceDisposal == 3 and prevCanvas then
                    canvas = prevCanvas
                end
            end

            gceDelay, gceDisposal, gceTransFlag, gceTransIdx = 8, 0, false, -1
        else
            break
        end
    end

    if #buffers == 0 then return nil, "В GIF не найдено кадров" end
    return buffers, delays, ow, oh
end

local function ensureCustomBgLoaded()
    local fname = settings.bgCustomFile or ""
    if fname == "" then
        if customBg.loadedName then releaseCustomBg(); customBg.loadedName = nil end
        return
    end
    if customBg.loadedName == fname then return end
    releaseCustomBg()
    customBg.loadedName = fname
    local full = BG_DIR .. fname

    if doesDirectoryExist(full) then
        -- Папка с последовательностью кадров (.png / .jpg / .bmp)
        local list = {}
        if lfs then
            local ok, iter, dobj = pcall(lfs.dir, full)
            if ok then
                for en in iter, dobj do
                    if isImageExt(en) and not en:lower():match("%.gif$") then list[#list + 1] = en end
                end
            end
        elseif findFirstFile then
            local h, en = findFirstFile(full .. SEP .. "*")
            while en do
                if isImageExt(en) and not en:lower():match("%.gif$") then list[#list + 1] = en end
                en = findNextFile(h)
            end
            if h and findClose then pcall(findClose, h) end
        end
        table.sort(list)
        if #list == 0 then
            customBg.err = "В папке нет PNG/JPG кадров"
            return
        end
        customBg.w, customBg.h = readImageDims(full .. SEP .. list[1])
        local lim = math.min(#list, 55)
        for i = 1, lim do
            local ok, tex = pcall(imgui.CreateTextureFromFile, full .. SEP .. list[i])
            if ok and tex then
                customBg.frames[#customBg.frames + 1] = tex
                customBg.delays[#customBg.delays + 1] = 0.05
            end
        end
        customBg.info = string.format("%d кадров (папка)", #customBg.frames)
        if #customBg.frames == 0 then customBg.err = "Не удалось загрузить кадры" end
    elseif doesFileExist(full) then
        if fname:lower():match("%.gif$") then
            local okDec, bufs, dels, ow, oh = pcall(decodeGifToBmpBuffers, full, 55, 280)
            if not okDec or not bufs then
                customBg.err = tostring(dels or bufs or "Ошибка GIF")
                return
            end
            customBg.w, customBg.h = ow or 16, oh or 9
            for i, bmp in ipairs(bufs) do
                local okT, tex = pcall(imgui.CreateTextureFromFileInMemory, bmp, #bmp)
                if okT and tex then
                    customBg.frames[#customBg.frames + 1] = tex
                    customBg.delays[#customBg.delays + 1] = dels[i] or 0.08
                end
            end
            customBg.info = string.format("GIF: %d кадров (%dx%d)", #customBg.frames, customBg.w, customBg.h)
            if #customBg.frames == 0 then customBg.err = "DX9 не смог создать текстуры GIF" end
        else
            customBg.w, customBg.h = readImageDims(full)
            local okT, tex = pcall(imgui.CreateTextureFromFile, full)
            if okT and tex then
                customBg.frames[1] = tex
                customBg.delays[1] = 1.0
                customBg.info = string.format("Картинка (%dx%d)", customBg.w, customBg.h)
            else
                customBg.err = "Не удалось открыть картинку"
            end
        end
    else
        customBg.err = "Файл не найден"
    end
    customBg.curIdx = 1
    customBg.lastSwitch = os.clock()
end

-- Прегенерированные детерминированные сцены для 6 серьёзных 60 FPS фонов
local BG_BOKEH, BG_BUILDINGS, BG_TRAFFIC, BG_RADAR_BLIPS, BG_RAIN, BG_FLAMES, BG_EMBERS = {}, {}, {}, {}, {}, {}, {}
do
    local seed = 771055
    local function rnd()
        seed = (seed * 1103515245 + 12345) % 2147483648
        return seed / 2147483648
    end
    for i = 1, 18 do
        BG_BOKEH[i] = {
            x = rnd(), y = 0.08 + rnd() * 0.84,
            r = 16 + rnd() * 44, vx = (rnd() - 0.5) * 0.025,
            ph = rnd() * 6.28, sp = 0.6 + rnd() * 1.4, side = (i % 2)
        }
    end
    local bx = 0.0
    for i = 1, 22 do
        local bw = 0.032 + rnd() * 0.044
        local bh = 0.14 + rnd() * 0.34
        BG_BUILDINGS[i] = {
            x = bx, w = bw, h = bh,
            antenna = (bh > 0.32 and i % 2 == 0),
            winCols = math.max(2, math.floor(bw * 70)),
            winRows = math.max(3, math.floor(bh * 22)),
            seed = math.floor(rnd() * 999)
        }
        bx = bx + bw * 0.92
    end
    for i = 1, 14 do
        BG_TRAFFIC[i] = {
            x0 = rnd(), y = 0.80 + rnd() * 0.16,
            sp = 0.07 + rnd() * 0.14, dir = (i % 2 == 0) and 1 or -1,
            r = 2.0 + rnd() * 2.2
        }
    end
    for i = 1, 7 do
        BG_RADAR_BLIPS[i] = {
            ang = rnd() * 6.283, dist = 0.22 + rnd() * 0.68,
            kind = (i <= 2) and "hostile" or "unit"
        }
    end
    for i = 1, 64 do
        BG_RAIN[i] = { x = rnd(), y0 = rnd(), len = 14 + rnd() * 26, sp = 0.48 + rnd() * 0.58, thick = (i % 3 == 0) and 1.6 or 1.0 }
    end
    for i = 1, 20 do
        BG_FLAMES[i] = {
            x = (i - 0.5) / 20 + (rnd() - 0.5) * 0.03,
            w = 0.048 + rnd() * 0.050,
            h = 0.17 + rnd() * 0.22,
            sp = 1.6 + rnd() * 1.9,
            ph = rnd() * 6.283,
            curl = (rnd() - 0.5) * 0.055,
            tall = (i % 3 == 0)
        }
    end
    for i = 1, 44 do
        BG_EMBERS[i] = {
            x = rnd(), y0 = rnd(),
            sp = 0.08 + rnd() * 0.18,
            sway = 0.8 + rnd() * 1.8,
            ph = rnd() * 6.283,
            r = 1.2 + rnd() * 2.2,
            streak = (i % 2 == 0)
        }
    end
end

local function getLightPair()
    if (settings.gradMode or 0) > 0 then
        return C_GRAD1, C_GRAD2
    end
    return imgui.ImVec4(0.12, 0.48, 1.00, 1.0), imgui.ImVec4(0.98, 0.16, 0.26, 1.0)
end

-- 1. Lightbar Glow: переливание полицейских или кастомных огней + объёмный боке
local function drawBgLightbar(dl, wp, ws, t, alpha)
    local c1, c2 = getLightPair()
    local cyc = (t * 1.45) % 2.0
    local p1, p2 = 0.22, 0.22
    if cyc < 1.0 then
        local f = cyc
        p1 = ((f < 0.22) or (f > 0.36 and f < 0.58)) and 1.0 or 0.28
        p2 = 0.22 + 0.14 * math.sin(t * 2.0)
    else
        local f = cyc - 1.0
        p2 = ((f < 0.22) or (f > 0.36 and f < 0.58)) and 1.0 or 0.28
        p1 = 0.22 + 0.14 * math.cos(t * 2.0)
    end
    dl:AddRectFilledMultiColor(wp, imgui.ImVec2(wp.x + ws.x, wp.y + ws.y),
        colU32(c1.x, c1.y, c1.z, alpha * 0.42 * p1), colU32(c2.x, c2.y, c2.z, alpha * 0.42 * p2),
        colU32(c2.x, c2.y, c2.z, alpha * 0.22 * p2), colU32(c1.x, c1.y, c1.z, alpha * 0.22 * p1))

    local lx1 = wp.x + ws.x * (0.20 + 0.05 * math.sin(t * 0.6))
    local ly1 = wp.y + ws.y * 0.24
    local lx2 = wp.x + ws.x * (0.80 - 0.05 * math.cos(t * 0.6))
    local ly2 = wp.y + ws.y * 0.24
    for k = 4, 1, -1 do
        local rad = 36 * k
        dl:AddCircleFilled(imgui.ImVec2(lx1, ly1), rad, colU32(c1.x, c1.y, c1.z, alpha * 0.10 * p1), 24)
        dl:AddCircleFilled(imgui.ImVec2(lx2, ly2), rad, colU32(c2.x, c2.y, c2.z, alpha * 0.10 * p2), 24)
    end

    for _, b in ipairs(BG_BOKEH) do
        local bx = wp.x + ((b.x + t * b.vx) % 1.0) * ws.x
        local by = wp.y + (b.y + 0.025 * math.sin(t * b.sp + b.ph)) * ws.y
        local mix = 0.5 + 0.5 * math.sin(t * b.sp + b.ph)
        local cr = c1.x + (c2.x - c1.x) * (b.side == 0 and mix or (1 - mix))
        local cg = c1.y + (c2.y - c1.y) * (b.side == 0 and mix or (1 - mix))
        local cb = c1.z + (c2.z - c1.z) * (b.side == 0 and mix or (1 - mix))
        local pulse = 0.45 + 0.55 * mix
        dl:AddCircleFilled(imgui.ImVec2(bx, by), b.r, colU32(cr, cg, cb, alpha * 0.14 * pulse), 20)
        dl:AddCircleFilled(imgui.ImVec2(bx, by), b.r * 0.45, colU32(cr, cg, cb, alpha * 0.22 * pulse), 16)
    end
end

-- 2. GTA City Lights: ночной скайлайн, перелив неба, вертолёт с прожектором и фары
local function drawBgGtaCity(dl, wp, ws, t, alpha)
    local c1, c2 = getLightPair()
    local horizY = wp.y + ws.y * 0.78
    local wave = 0.5 + 0.5 * math.sin(t * 0.9)
    dl:AddRectFilledMultiColor(wp, imgui.ImVec2(wp.x + ws.x, horizY),
        colU32(0.02, 0.03, 0.08, alpha * 0.85), colU32(0.03, 0.03, 0.09, alpha * 0.85),
        colU32(c2.x * 0.7, c2.y * 0.7, c2.z * 0.7, alpha * (0.28 + 0.18 * (1 - wave))),
        colU32(c1.x * 0.7, c1.y * 0.7, c1.z * 0.7, alpha * (0.28 + 0.18 * wave)))
    dl:AddRectFilledMultiColor(imgui.ImVec2(wp.x, horizY), imgui.ImVec2(wp.x + ws.x, wp.y + ws.y),
        colU32(0.02, 0.03, 0.06, alpha * 0.92), colU32(0.02, 0.03, 0.06, alpha * 0.92),
        colU32(0.01, 0.015, 0.03, alpha * 0.95), colU32(0.01, 0.015, 0.03, alpha * 0.95))

    local hx = wp.x + ((t * 0.055) % 1.25 - 0.12) * ws.x
    local hy = wp.y + ws.y * (0.16 + 0.03 * math.sin(t * 1.1))
    local beamShift = math.sin(t * 1.7) * ws.x * 0.09
    dl:AddTriangleFilled(
        imgui.ImVec2(hx, hy + 2),
        imgui.ImVec2(hx + beamShift - 55, horizY),
        imgui.ImVec2(hx + beamShift + 55, horizY),
        colU32(0.85, 0.94, 1.0, alpha * 0.14)
    )
    dl:AddLine(imgui.ImVec2(hx - 12, hy - 3), imgui.ImVec2(hx + 12, hy - 3), colU32(0.85, 0.92, 1.0, alpha * 0.7), 1.2)
    dl:AddCircleFilled(imgui.ImVec2(hx, hy), 3.0, colU32(0.12, 0.15, 0.22, alpha * 0.95), 8)
    if ((t * 3.0) % 1.0) < 0.22 then
        dl:AddCircleFilled(imgui.ImVec2(hx + 5, hy), 2.8, colU32(1.0, 0.22, 0.28, alpha * 0.95), 8)
    end

    local bldCol = colU32(0.03, 0.04, 0.075, alpha * 0.92)
    local bldEdge = colU32(c1.x, c1.y, c1.z, alpha * 0.22)
    for _, b in ipairs(BG_BUILDINGS) do
        local x1 = wp.x + b.x * ws.x
        local x2 = x1 + b.w * ws.x
        local y1 = horizY - b.h * ws.y
        dl:AddRectFilled(imgui.ImVec2(x1, y1), imgui.ImVec2(x2, horizY), bldCol, 0)
        dl:AddLine(imgui.ImVec2(x1, y1), imgui.ImVec2(x2, y1), bldEdge, 1.0)
        if b.antenna then
            local ax = (x1 + x2) * 0.5
            dl:AddLine(imgui.ImVec2(ax, y1), imgui.ImVec2(ax, y1 - 18), bldEdge, 1.0)
            local blink = (math.sin(t * 3.2 + b.seed) > 0.25) and 0.95 or 0.20
            dl:AddCircleFilled(imgui.ImVec2(ax, y1 - 18), 2.2, colU32(1.0, 0.20, 0.26, alpha * blink), 8)
        end
        local padX = (x2 - x1) / (b.winCols + 1)
        local padY = (horizY - y1) / (b.winRows + 1)
        for r = 1, b.winRows, 2 do
            for c = 1, b.winCols do
                local hsh = (b.seed + r * 31 + c * 17) % 11
                if hsh < 4 then
                    local wx = x1 + c * padX
                    local wy = y1 + r * padY
                    local wc = (hsh == 0) and colU32(1.0, 0.86, 0.54, alpha * 0.45) or colU32(c1.x * 0.7 + 0.3, c1.y * 0.7 + 0.3, c1.z * 0.7 + 0.3, alpha * 0.38)
                    dl:AddRectFilled(imgui.ImVec2(wx - 1.5, wy - 1.5), imgui.ImVec2(wx + 1.5, wy + 1.5), wc, 0)
                end
            end
        end
    end

    for _, tr in ipairs(BG_TRAFFIC) do
        local px = (tr.x0 + t * tr.sp * tr.dir) % 1.0
        local tx = wp.x + px * ws.x
        local ty = wp.y + tr.y * ws.y
        if tr.dir > 0 then
            dl:AddCircleFilled(imgui.ImVec2(tx, ty), tr.r * 2.6, colU32(0.88, 0.94, 1.0, alpha * 0.16), 10)
            dl:AddCircleFilled(imgui.ImVec2(tx, ty), tr.r, colU32(0.95, 0.98, 1.0, alpha * 0.75), 8)
        else
            dl:AddCircleFilled(imgui.ImVec2(tx, ty), tr.r * 2.6, colU32(1.0, 0.18, 0.22, alpha * 0.18), 10)
            dl:AddCircleFilled(imgui.ImVec2(tx, ty), tr.r, colU32(1.0, 0.28, 0.30, alpha * 0.78), 8)
        end
    end
end

-- 3. Police Radar: тактический радар MDT с вращающимся лучом и целями
local function drawBgRadar(dl, wp, ws, t, alpha)
    local c1, c2 = getLightPair()
    local rc = (settings.gradMode or 0) > 0 and c1 or C_ACCENT_LT
    local cx = wp.x + ws.x * 0.62
    local cy = wp.y + ws.y * 0.52
    local maxR = math.min(ws.x, ws.y) * 0.44

    local gridCol = colU32(rc.x, rc.y, rc.z, alpha * 0.13)
    local step = 48
    for x = wp.x, wp.x + ws.x, step do
        dl:AddLine(imgui.ImVec2(x, wp.y), imgui.ImVec2(x, wp.y + ws.y), gridCol, 1.0)
    end
    for y = wp.y, wp.y + ws.y, step do
        dl:AddLine(imgui.ImVec2(wp.x, y), imgui.ImVec2(wp.x + ws.x, y), gridCol, 1.0)
    end

    for ring = 1, 4 do
        dl:AddCircle(imgui.ImVec2(cx, cy), maxR * (ring / 4), colU32(rc.x, rc.y, rc.z, alpha * 0.30), 48, 1.1)
    end
    dl:AddLine(imgui.ImVec2(cx - maxR, cy), imgui.ImVec2(cx + maxR, cy), colU32(rc.x, rc.y, rc.z, alpha * 0.25), 1.0)
    dl:AddLine(imgui.ImVec2(cx, cy - maxR), imgui.ImVec2(cx, cy + maxR), colU32(rc.x, rc.y, rc.z, alpha * 0.25), 1.0)

    local sweep = (t * 1.15) % 6.28318
    for s = 0, 9 do
        local a0 = sweep - s * 0.085
        local a1 = a0 - 0.09
        local fade = (1.0 - s / 10)
        dl:AddTriangleFilled(
            imgui.ImVec2(cx, cy),
            imgui.ImVec2(cx + math.cos(a0) * maxR, cy + math.sin(a0) * maxR),
            imgui.ImVec2(cx + math.cos(a1) * maxR, cy + math.sin(a1) * maxR),
            colU32(rc.x, rc.y, rc.z, alpha * 0.22 * fade * fade)
        )
    end
    dl:AddLine(imgui.ImVec2(cx, cy), imgui.ImVec2(cx + math.cos(sweep) * maxR, cy + math.sin(sweep) * maxR),
        colU32(rc.x, rc.y, rc.z, alpha * 0.85), 1.8)

    for _, bp in ipairs(BG_RADAR_BLIPS) do
        local diff = (sweep - bp.ang) % 6.28318
        local glow = math.max(0.18, 1.0 - diff / 3.2)
        local bx = cx + math.cos(bp.ang) * (maxR * bp.dist)
        local by = cy + math.sin(bp.ang) * (maxR * bp.dist)
        local bc = (bp.kind == "hostile") and imgui.ImVec4(1.0, 0.24, 0.28, 1.0) or c2
        dl:AddCircle(imgui.ImVec2(bx, by), 4 + (1.0 - glow) * 10, colU32(bc.x, bc.y, bc.z, alpha * glow * 0.55), 16, 1.1)
        dl:AddCircleFilled(imgui.ImVec2(bx, by), 3.2, colU32(bc.x, bc.y, bc.z, alpha * glow * 0.95), 10)
    end
    dl:AddCircleFilled(imgui.ImVec2(cx, cy), 3.5, colU32(1.0, 1.0, 1.0, alpha * 0.85), 10)
end

-- 4. Night Highway: ночная автострада, бегущая перспектива и перелив огней
local function drawBgHighway(dl, wp, ws, t, alpha)
    local horizY = wp.y + ws.y * 0.46
    local gL, gR = getLightPair()
    local pulseL = 0.52 + 0.48 * math.sin(t * 2.2)
    local pulseR = 0.52 + 0.48 * math.cos(t * 2.2)
    dl:AddRectFilledMultiColor(wp, imgui.ImVec2(wp.x + ws.x, horizY),
        colU32(0.02, 0.03, 0.07, alpha * 0.55), colU32(0.02, 0.03, 0.07, alpha * 0.55),
        colU32(gR.x, gR.y, gR.z, alpha * 0.40 * pulseR), colU32(gL.x, gL.y, gL.z, alpha * 0.40 * pulseL))
    dl:AddLine(imgui.ImVec2(wp.x, horizY), imgui.ImVec2(wp.x + ws.x, horizY), colU32(gL.x, gL.y, gL.z, alpha * 0.72), 1.5)

    local cx = wp.x + ws.x * 0.5
    local botY = wp.y + ws.y
    local roadCol = colU32(gL.x, gL.y, gL.z, alpha * 0.48)
    for _, lane in ipairs({ -3.2, -1.6, 1.6, 3.2 }) do
        dl:AddLine(imgui.ImVec2(cx + lane * ws.x * 0.025, horizY), imgui.ImVec2(cx + lane * ws.x * 0.16, botY), roadCol, (math.abs(lane) > 2) and 1.6 or 1.0)
    end
    for i = 0, 8 do
        local f0 = ((i + (t * 1.4 % 1.0)) / 9)
        local f1 = math.min(1.0, f0 + 0.055)
        local y0 = horizY + (f0 * f0) * (botY - horizY)
        local y1 = horizY + (f1 * f1) * (botY - horizY)
        dl:AddLine(imgui.ImVec2(cx, y0), imgui.ImVec2(cx, y1), colU32(1.0, 0.86, 0.42, alpha * (0.25 + 0.70 * f0)), 1.5 + f0 * 2.5)
    end
    for i = 0, 8 do
        local f = ((i + (t * 0.9 % 1.0)) / 9)
        local y = horizY + (f * f) * (botY - horizY)
        dl:AddLine(imgui.ImVec2(wp.x, y), imgui.ImVec2(wp.x + ws.x, y), colU32(gR.x, gR.y, gR.z, alpha * (0.12 + 0.32 * f)), 1.0)
    end
end

-- 5. Night Rain: ночной ливень с мягкими бликами огней на стекле
local function drawBgRain(dl, wp, ws, t, alpha)
    local c1, c2 = getLightPair()
    local p = 0.5 + 0.5 * math.sin(t * 2.0)
    dl:AddRectFilledMultiColor(wp, imgui.ImVec2(wp.x + ws.x, wp.y + ws.y),
        colU32(c1.x, c1.y, c1.z, alpha * 0.22 * p), colU32(c2.x, c2.y, c2.z, alpha * 0.22 * (1 - p)),
        colU32(0.02, 0.03, 0.06, alpha * 0.30), colU32(0.02, 0.03, 0.06, alpha * 0.30))
    for _, r in ipairs(BG_RAIN) do
        local py = (r.y0 + t * r.sp) % 1.0
        local px = (r.x - py * 0.14) % 1.0
        local sx, sy = wp.x + px * ws.x, wp.y + py * ws.y
        local rc = (r.thick > 1.2) and c1 or c2
        dl:AddLine(
            imgui.ImVec2(sx, sy),
            imgui.ImVec2(sx - r.len * 0.24, sy + r.len),
            colU32(rc.x * 0.55 + 0.45, rc.y * 0.55 + 0.45, rc.z * 0.55 + 0.45, alpha * (r.thick > 1.2 and 0.68 or 0.40)),
            r.thick
        )
    end
end

-- 6. Black Fire: глубокий чёрный фон, живые языки пламени снизу и взлетающие искры
local function drawBgFire(dl, wp, ws, t, alpha)
    local useGrad = (settings.gradMode or 0) > 0
    local cOut = useGrad and C_GRAD1 or imgui.ImVec4(0.95, 0.16, 0.02, 1.0)
    local cMid = useGrad and imgui.ImVec4((C_GRAD1.x + C_GRAD2.x) * 0.5, (C_GRAD1.y + C_GRAD2.y) * 0.5, (C_GRAD1.z + C_GRAD2.z) * 0.5, 1.0) or imgui.ImVec4(1.00, 0.46, 0.04, 1.0)
    local cCor = useGrad and C_GRAD2 or imgui.ImVec4(1.00, 0.86, 0.22, 1.0)

    local botY = wp.y + ws.y
    local midY = wp.y + ws.y * 0.44
    local glowPulse = 0.85 + 0.15 * math.sin(t * 2.4)

    dl:AddRectFilledMultiColor(wp, imgui.ImVec2(wp.x + ws.x, midY),
        colU32(0.01, 0.005, 0.005, alpha * 0.96), colU32(0.01, 0.005, 0.005, alpha * 0.96),
        colU32(cOut.x * 0.22, cOut.y * 0.14, cOut.z * 0.12, alpha * 0.92),
        colU32(cOut.x * 0.22, cOut.y * 0.14, cOut.z * 0.12, alpha * 0.92))
    dl:AddRectFilledMultiColor(imgui.ImVec2(wp.x, midY), imgui.ImVec2(wp.x + ws.x, botY),
        colU32(cOut.x * 0.22, cOut.y * 0.14, cOut.z * 0.12, alpha * 0.92),
        colU32(cOut.x * 0.22, cOut.y * 0.14, cOut.z * 0.12, alpha * 0.92),
        colU32(cMid.x * 0.72, cMid.y * 0.45, cMid.z * 0.18, alpha * 0.88 * glowPulse),
        colU32(cMid.x * 0.72, cMid.y * 0.45, cMid.z * 0.18, alpha * 0.88 * glowPulse))

    for i = 0, 5 do
        local gx = wp.x + ws.x * (i / 5)
        dl:AddCircleFilled(imgui.ImVec2(gx, botY + 12), ws.y * 0.28, colU32(cOut.x, cOut.y, cOut.z, alpha * 0.16 * glowPulse), 20)
    end

    for _, em in ipairs(BG_EMBERS) do
        local prog = (em.y0 + t * em.sp) % 1.0
        local ey = botY - prog * ws.y * 0.94
        local ex = wp.x + ((em.x + 0.032 * math.sin(t * em.sway + em.ph + prog * 4.5)) % 1.0) * ws.x
        local fade = (prog < 0.12) and (prog / 0.12) or (1.0 - prog)
        local a = alpha * fade * 0.90
        if a > 0.03 then
            if em.streak then
                local dx = 4.5 * math.cos(t * em.sway + em.ph)
                local dy = 7.0 + em.r * 3.0
                dl:AddLine(imgui.ImVec2(ex, ey), imgui.ImVec2(ex - dx, ey + dy), colU32(cMid.x, cMid.y, cMid.z, a * 0.65), em.r * 1.1)
                dl:AddCircleFilled(imgui.ImVec2(ex, ey), em.r * 0.9, colU32(cCor.x, cCor.y, cCor.z, a), 8)
            else
                dl:AddCircleFilled(imgui.ImVec2(ex, ey), em.r * 2.4, colU32(cMid.x, cMid.y, cMid.z, a * 0.22), 10)
                dl:AddCircleFilled(imgui.ImVec2(ex, ey), em.r, colU32(cCor.x, cCor.y, cCor.z, a * 0.95), 8)
            end
        end
    end

    local function drawFlameTongue(cx, halfW, height, swayAmt, col)
        local segs = 5
        local prevL = imgui.ImVec2(cx - halfW, botY + 4)
        local prevR = imgui.ImVec2(cx + halfW, botY + 4)
        for s = 1, segs do
            local f = s / segs
            local ny = botY - height * f
            local bend = swayAmt * (f * f) * math.sin(t * 3.2 + f * 3.0 + cx * 0.02)
            local nw = halfW * ((1.0 - f) ^ 1.35)
            local ncx = cx + bend
            if s < segs then
                local curL = imgui.ImVec2(ncx - nw, ny)
                local curR = imgui.ImVec2(ncx + nw, ny)
                dl:AddQuadFilled(prevL, prevR, curR, curL, col)
                prevL, prevR = curL, curR
            else
                dl:AddTriangleFilled(prevL, prevR, imgui.ImVec2(ncx, ny), col)
            end
        end
    end

    for _, fl in ipairs(BG_FLAMES) do
        local flick = 0.76 + 0.24 * math.sin(t * fl.sp + fl.ph) + 0.10 * math.cos(t * fl.sp * 1.9 + fl.ph)
        local fx = wp.x + fl.x * ws.x
        local fw = fl.w * ws.x * (0.92 + 0.12 * math.sin(t * fl.sp * 0.7 + fl.ph))
        local fh = fl.h * ws.y * flick * (fl.tall and 1.28 or 0.95)
        local swa = (18 + fw * 0.75) * (fl.curl >= 0 and 1 or -1)
        drawFlameTongue(fx, fw * 1.15, fh * 1.08, swa * 1.15, colU32(cOut.x, cOut.y, cOut.z, alpha * 0.44))
        drawFlameTongue(fx + swa * 0.08, fw * 0.78, fh * 0.80, swa * 0.90, colU32(cMid.x, cMid.y, cMid.z, alpha * 0.62))
        drawFlameTongue(fx, fw * 0.44, fh * 0.46, swa * 0.55, colU32(cCor.x, cCor.y, cCor.z, alpha * 0.78))
    end
end

local function drawBgCustom(dl, wp, ws, alpha)
    ensureCustomBgLoaded()
    local n = #customBg.frames
    if n == 0 then return end
    local now = os.clock()
    if n > 1 then
        local spd = math.max(0.2, settings.bgAnimSpeed or 1.0)
        local d = (customBg.delays[customBg.curIdx] or 0.08) / spd
        if (now - customBg.lastSwitch) >= d then
            customBg.curIdx = (customBg.curIdx % n) + 1
            customBg.lastSwitch = now
        end
    end
    local tex = customBg.frames[customBg.curIdx]
    if not tex then return end
    -- Aspect-ratio cover (без сплющивания картинки/гифки)
    local iw, ih = math.max(1, customBg.w), math.max(1, customBg.h)
    local winRatio = ws.x / math.max(1, ws.y)
    local imgRatio = iw / ih
    local u0, v0, u1, v1 = 0.0, 0.0, 1.0, 1.0
    if imgRatio > winRatio then
        local keep = winRatio / imgRatio
        u0 = (1.0 - keep) * 0.5
        u1 = 1.0 - u0
    else
        local keep = imgRatio / winRatio
        v0 = (1.0 - keep) * 0.5
        v1 = 1.0 - v0
    end
    dl:AddImage(tex, wp, imgui.ImVec2(wp.x + ws.x, wp.y + ws.y),
        imgui.ImVec2(u0, v0), imgui.ImVec2(u1, v1), colU32(1.0, 1.0, 1.0, alpha))
end

    local function drawWindowBackground(dl, wp, ws)
        local mode = settings.bgAnimMode or 0
        if mode == 0 then return end
        local alpha = clamp01(settings.bgAnimAlpha or 0.42)
        local t = os.clock() * (settings.bgAnimSpeed or 1.0)
        dl:PushClipRect(wp, imgui.ImVec2(wp.x + ws.x, wp.y + ws.y), true)
        if mode == 1 then drawBgLightbar(dl, wp, ws, t, alpha)
        elseif mode == 2 then drawBgGtaCity(dl, wp, ws, t, alpha)
        elseif mode == 3 then drawBgRadar(dl, wp, ws, t, alpha)
        elseif mode == 4 then drawBgHighway(dl, wp, ws, t, alpha)
        elseif mode == 5 then drawBgRain(dl, wp, ws, t, alpha)
        elseif mode == 6 then drawBgCustom(dl, wp, ws, alpha)
        elseif mode == 7 then drawBgFire(dl, wp, ws, t, alpha)
        end
        dl:PopClipRect()
    end

    BG.ensureDir = ensureBgDir
    BG.scan      = scanBackgroundFiles
    BG.release   = releaseCustomBg
    BG.decodeGif = decodeGifToBmpBuffers
    BG.draw      = drawWindowBackground
end

-- =====================================================================
-- КОМПОНЕНТЫ ИНТЕРФЕЙСА
-- =====================================================================
local function pushFontBig() if fontBig then imgui.PushFont(fontBig) end end
local function popFontBig() if fontBig then imgui.PopFont() end end

local function drawProgressBar(dl, pMin, pMax, frac, fillCol, bgCol)
    dl:AddRectFilled(pMin, pMax, imgui.GetColorU32Vec4(bgCol), 4)
    local f = math.max(0, math.min(1, frac))
    if f > 0.01 then
        dl:AddRectFilled(pMin, imgui.ImVec2(pMin.x + (pMax.x - pMin.x) * f, pMax.y), imgui.GetColorU32Vec4(fillCol), 4)
    end
end

local function drawTopTargetBar()
    local st = getTargetStatus()
    local S = mobScale()
    local barCol = (st.status == "online" and C_OK)
        or (st.status == "online_far" and C_GOLD)
        or ((st.status == "offline" or st.status == "swapped") and C_BAD)
        or C_DIM
    local cardBg = (st.status == "offline" or st.status == "swapped")
        and imgui.ImVec4(0.22, 0.08, 0.10, 0.90) or C_BG_CARD
    local barH = math.max(54, math.floor(56 * S))

    imgui.PushStyleColor(imgui.Col.ChildBg, cardBg)
    imgui.PushStyleColor(imgui.Col.Border, (st.status == "offline" or st.status == "swapped") and C_BAD or C_BORDER)
    imgui.BeginChild("##ph_topbar", imgui.ImVec2(0, barH), true, imgui.WindowFlags.NoScrollbar)

    local dl = imgui.GetWindowDrawList()
    local wp = imgui.GetWindowPos()
    local wh = imgui.GetWindowHeight()
    local w  = imgui.GetWindowWidth()
    dl:AddRectFilled(imgui.ImVec2(wp.x + 2, wp.y + 8), imgui.ImVec2(wp.x + 5, wp.y + wh - 8), imgui.GetColorU32Vec4(barCol), 2)

    local idW  = math.max(46, math.floor(52 * S))
    local gpsW = math.max(54, math.floor(62 * S))
    local nrW  = math.max(66, math.floor(76 * S))
    local rstW = math.max(28, math.floor(30 * S))
    local btnH = math.max(28, math.floor(30 * S))
    local rightW = idW + gpsW + nrW + rstW + 24
    local leftMaxX = math.max(80, w - rightW - 8)

    dl:PushClipRect(imgui.ImVec2(wp.x + 10, wp.y), imgui.ImVec2(wp.x + leftMaxX, wp.y + wh), true)
    imgui.SetCursorPos(imgui.ImVec2(14, 7))
    if st.status == "online" or st.status == "online_far" then
        local info = st.info
        imgui.TextColored(C_TEXT, ic("CROSSHAIRS") .. st.nick .. " [" .. st.id .. "]")
        imgui.SameLine(0, 6)
        imgui.TextColored(barCol, "● " .. st.shortBadge)
        local dos = SMART.get(st.nick)
        if dos and (dos.count or 0) > 0 then
            imgui.SameLine(0, 6)
            imgui.TextColored(C_WARN, string.format("[MDT:%d]", dos.count))
        end

        imgui.SetCursorPos(imgui.ImVec2(14, math.floor(barH * 0.54)))
        if info and info.inStream then
            local place = info.inCar and "Авто" or "Пешком"
            imgui.TextColored(C_DIM, string.format("LVL %d • HP %d • AP %d • %s", info.score, info.hp, info.ap, place))
        else
            imgui.TextColored(C_DIM, "В игре (вне стрима)")
        end
    elseif st.status == "offline" then
        imgui.TextColored(C_BAD, "✕ Вышел: " .. (st.lockedNick ~= "" and (st.lockedNick .. " ") or "") .. "[" .. st.id .. "]")
        imgui.SetCursorPos(imgui.ImVec2(14, math.floor(barH * 0.54)))
        if imgui.SmallButton(ic("COPY") .. "Жалоба (Офф)##offrep") then
            SMART.copyOffReport(st.lockedNick, st.id)
        end
    elseif st.status == "swapped" then
        imgui.TextColored(C_BAD, "⚠ Подмена ID [" .. st.id .. "]: " .. st.nick)
        imgui.SetCursorPos(imgui.ImVec2(14, math.floor(barH * 0.54)))
        if imgui.SmallButton("Принять##acptswap") then setTarget(st.id) end
    else
        imgui.TextColored(C_TEXT, ic("CROSSHAIRS") .. "Цель не выбрана")
        imgui.SetCursorPos(imgui.ImVec2(14, math.floor(barH * 0.54)))
        imgui.TextColored(C_DIM, "Зажми игрока пальцем (0.5с) или нажми «Ближ.»")
    end
    dl:PopClipRect()

    imgui.SetCursorPos(imgui.ImVec2(math.max(12, w - rightW), math.floor((barH - btnH) / 2)))
    imgui.PushItemWidth(idW)
    if imgui.InputInt("##tgtid", targetId, 0, 0) then
        setTarget(targetId[0])
    end
    imgui.PopItemWidth()
    imgui.SameLine(0, 4)
    local afAct = SMART.autoFind.active
    imgui.PushStyleColor(imgui.Col.Button, afAct and imgui.ImVec4(0.68, 0.24, 0.16, 0.94) or C_BTN)
    if imgui.Button(ic("LOCATION_DOT") .. (afAct and "Стоп" or "GPS") .. "##tbaf", imgui.ImVec2(gpsW, btnH)) then
        SMART.toggleAutoFind()
    end
    imgui.PopStyleColor(1)
    imgui.SameLine(0, 4)
    if imgui.Button(ic("CROSSHAIRS") .. "Ближ.", imgui.ImVec2(nrW, btnH)) then
        setTarget(nearestPlayer(15))
    end
    imgui.SameLine(0, 4)
    if imgui.Button((icOnly("ROTATE_LEFT") ~= "" and icOnly("ROTATE_LEFT") or "C") .. "##clrtgt", imgui.ImVec2(rstW, btnH)) then
        setTarget(-1)
    end

    imgui.EndChild()
    imgui.PopStyleColor(2)
end

local function actionCard(idx, a, width, height)
    local dl = imgui.GetWindowDrawList()
    local pos = imgui.GetCursorScreenPos()
    local clicked = imgui.InvisibleButton("##acard_" .. idx, imgui.ImVec2(width, height))
    local hovered = imgui.IsItemHovered()

    local pMax = imgui.ImVec2(pos.x + width, pos.y + height)
    local bg = hovered and C_BG_CARD_HV or C_BG_CARD
    local brd = hovered and C_ACCENT or C_BORDER
    local rnd = math.min(10, settings.uiRounding or 10)

    dl:AddRectFilled(pos, pMax, imgui.GetColorU32Vec4(bg), rnd)
    dl:AddRect(pos, pMax, imgui.GetColorU32Vec4(brd), rnd, 15, hovered and 1.2 or 1.0)
    if a.fast then
        dl:AddRectFilled(imgui.ImVec2(pos.x + 1, pos.y + 10), imgui.ImVec2(pos.x + 3.5, pMax.y - 10), imgui.GetColorU32Vec4(C_ACCENT), 2)
    end

    dl:PushClipRect(imgui.ImVec2(pos.x + 8, pos.y + 2), imgui.ImVec2(pMax.x - 8, pMax.y - 2), true)
    dl:AddText(imgui.ImVec2(pos.x + 12, pos.y + 8), imgui.GetColorU32Vec4(C_TEXT), SMART.actIconStr(a) .. a.desc)
    local sub = "/" .. a.cmd .. ((a.args and #a.args > 0) and (" " .. a.args) or "")
    dl:AddText(imgui.ImVec2(pos.x + 12, pos.y + 29), imgui.GetColorU32Vec4(C_DIM), sub)

    local rightBadge = ""
    if a.fast then
        rightBadge = "●"
    elseif activeActionCat == "all" then
        rightBadge = catLabel(a.cat)
    end
    if #rightBadge > 0 then
        local bw = imgui.CalcTextSize(rightBadge).x
        dl:AddText(imgui.ImVec2(pMax.x - bw - 10, pos.y + 29), imgui.GetColorU32Vec4(a.fast and C_ACCENT_LT or C_DIM), rightBadge)
    end
    dl:PopClipRect()
    return clicked
end

local function drawActions()
    imgui.PushStyleColor(imgui.Col.ChildBg, C_BG_CARD)
    imgui.BeginChild("##actparams", imgui.ImVec2(0, 74), true, imgui.WindowFlags.NoScrollbar)
    imgui.PushItemWidth(76)
    imgui.InputInt("Число##num", numBuf, 0, 0)
    imgui.PopItemWidth()
    imgui.SameLine()
    imgui.PushItemWidth(-1)
    imgui.InputTextWithHint("##arg", "Текст / причина (для /su, /ts, /inc ...)", argBuf, ffi.sizeof(argBuf))
    imgui.PopItemWidth()

    imgui.PushItemWidth(-165)
    imgui.InputTextWithHint("##actsearch", ic("MAGNIFYING_GLASS") .. "Поиск по названию или команде...", actSearchBuf, ffi.sizeof(actSearchBuf))
    imgui.PopItemWidth()
    imgui.SameLine()
    imgui.Checkbox("Только быстрые", onlyFastFilter)
    imgui.EndChild()
    imgui.PopStyleColor(1)

    -- Полоса категорий биндов с подсчётом
    local counts = { all = 0 }
    for _, a in ipairs(actions) do
        local c = a.cat or "custom"
        counts.all = counts.all + 1
        counts[c] = (counts[c] or 0) + 1
    end
    local rowW, curW = imgui.GetContentRegionAvail().x, 0
    for ci, cat in ipairs(ACTION_CATEGORIES) do
        local label = ic(cat.icon) .. cat.label .. " (" .. (counts[cat.id] or 0) .. ")"
        local bw = imgui.CalcTextSize(label).x + 18
        if curW > 0 and (curW + bw) > rowW then curW = 0
        elseif curW > 0 then imgui.SameLine(0, 5) end
        curW = curW + bw + 5
        local isSel = (activeActionCat == cat.id)
        imgui.PushStyleColor(imgui.Col.Button, isSel and C_BTN_HOV or C_BG_CARD)
        imgui.PushStyleColor(imgui.Col.ButtonHovered, isSel and C_ACCENT or C_BG_CARD_HV)
        if imgui.Button(label .. "##acat" .. ci, imgui.ImVec2(bw, 25)) then
            activeActionCat = cat.id
        end
        imgui.PopStyleColor(2)
    end

    local q = lowerU8(ffi.string(actSearchBuf))
    local filtered = {}
    for _, a in ipairs(actions) do
        local aCat = a.cat or "custom"
        if (activeActionCat == "all" or aCat == activeActionCat) and (not onlyFastFilter[0] or a.fast) then
            if q == "" or lowerU8(a.desc):find(q, 1, true) or lowerU8(a.cmd):find(q, 1, true) then
                filtered[#filtered + 1] = a
            end
        end
    end

    imgui.PushStyleColor(imgui.Col.ChildBg, imgui.ImVec4(0, 0, 0, 0))
    imgui.BeginChild("##actgrid", imgui.ImVec2(0, 0), false)
    local avail = imgui.GetContentRegionAvail().x
    local cols = math.max(1, math.min(3, settings.actionCols or 2))
    local cardW = math.floor((avail - 8 * (cols - 1) - 12) / cols)
    for i, a in ipairs(filtered) do
        if actionCard(i, a, cardW, 52) then runFromMenu(a) end
        if i % cols ~= 0 and i < #filtered then imgui.SameLine() end
    end
    if #filtered == 0 then imgui.TextColored(C_DIM, "В этой категории ничего не найдено.") end
    imgui.EndChild()
    imgui.PopStyleColor(1)
end

-- =====================================================================
-- ВКЛАДКИ УК / ПДД С КОРЗИНОЙ СТАТЕЙ И ПРОВЕРКОЙ СТАТУСА ЦЕЛИ
-- =====================================================================
local function issueLaw(kind, numVal, reasonU8)
    local a = findAction(kind == "UK" and "su" or "ts")
    if not a then
        notify("Нет действия", "В Редакторе не найдена команда " .. (kind == "UK" and "/su" or "/ts"), "warn")
        return false
    end
    local st = getTargetStatus()
    if not st.canAct then
        notify(st.shortBadge, st.reason, (st.status == "offline" or st.status == "swapped") and "alert" or "warn", 4.5)
        return false
    end
    runText(a.text, { id = tostring(st.id), number = tostring(numVal), arg = reasonU8, _expectedNick = st.nick })
    return true
end

local function drawLaw(kind)
    local cart = lawCart[kind]
    local st = getTargetStatus()
    local actTitle = (kind == "UK") and "розыска" or "штрафа"

    -- Заметный баннер статуса цели прямо во вкладке УК / ПДД
    local banBg = st.canAct
        and imgui.ImVec4(0.08, 0.22, 0.16, 0.78)
        or imgui.ImVec4(0.28, 0.08, 0.10, 0.88)
    local banBrd = st.canAct and (st.status == "online" and C_OK or C_GOLD) or C_BAD
    imgui.PushStyleColor(imgui.Col.ChildBg, banBg)
    imgui.PushStyleColor(imgui.Col.Border, banBrd)
    imgui.BeginChild("##lawtgt_" .. kind, imgui.ImVec2(0, 34), true, imgui.WindowFlags.NoScrollbar)
    if st.canAct then
        imgui.TextColored(banBrd, "● Цель для " .. actTitle .. ": ")
        imgui.SameLine(0, 2)
        imgui.TextColored(C_TEXT, st.nick .. " [" .. st.id .. "]")
        imgui.SameLine()
        imgui.TextColored(banBrd, "(" .. st.shortBadge .. ")")
    else
        imgui.TextColored(C_BAD, "✕ Выдача " .. actTitle .. " невозможна: " .. st.reason)
    end
    imgui.EndChild()
    imgui.PopStyleColor(2)

    imgui.PushStyleColor(imgui.Col.ChildBg, C_BG_CARD)
    imgui.BeginChild("##lawtop_" .. kind, imgui.ImVec2(0, 44), true, imgui.WindowFlags.NoScrollbar)
    imgui.PushItemWidth(-170)
    imgui.InputTextWithHint("##search" .. kind, ic("MAGNIFYING_GLASS") .. "Умный поиск: статья, нарко, встречка, оск, уход...", searchBuf, ffi.sizeof(searchBuf))
    imgui.PopItemWidth()
    imgui.SameLine()
    imgui.SetCursorPosY(11)
    imgui.TextColored(C_DIM, "Сервер: " .. serverNumber() .. "  |  2x клик")
    imgui.EndChild()
    imgui.PopStyleColor(1)

    -- Панель корзины (если добавлены статьи через [+])
    if #cart > 0 then
        local totalNum, reasons = 0, {}
        for _, c in ipairs(cart) do
            totalNum = totalNum + (tonumber(c.val) or 0)
            reasons[#reasons + 1] = c.reason
        end
        if kind == "UK" and totalNum > 6 then totalNum = 6 end
        local combined = table.concat(reasons, ", ")

        imgui.PushStyleColor(imgui.Col.ChildBg, C_BG_CARD_HV)
        imgui.BeginChild("##cart_" .. kind, imgui.ImVec2(0, 56), true, imgui.WindowFlags.NoScrollbar)
        local sumLabel = (kind == "UK") and (totalNum .. " зв.") or (totalNum .. "$")
        imgui.TextColored(C_GOLD, ic("CART_PLUS") .. "Корзина (" .. #cart .. "): " .. sumLabel)
        imgui.SameLine(imgui.GetWindowWidth() - 185)
        imgui.PushStyleColor(imgui.Col.Button, st.canAct and C_BTN or imgui.ImVec4(0.24, 0.25, 0.28, 0.55))
        if imgui.SmallButton(ic("CHECK") .. (st.canAct and "Выдать всё" or "Недоступно") .. "##cartgo" .. kind) then
            if issueLaw(kind, totalNum, combined) then
                lawCart[kind] = {}
            end
        end
        imgui.PopStyleColor(1)
        imgui.SameLine()
        if imgui.SmallButton(icOnly("XMARK") .. " Очистить##cartclr" .. kind) then
            lawCart[kind] = {}
        end
        imgui.TextColored(C_DIM, combined:sub(1, 95))
        imgui.EndChild()
        imgui.PopStyleColor(1)
    end

    local data = getTable(kind)
    if not data then
        imgui.TextColored(C_BAD, "Нет таблицы для сервера " .. serverNumber() .. ". Выбери сервер во вкладке «Настройки».")
        return
    end

    local q = lowerU8(ffi.string(searchBuf))
    imgui.BeginChild("##law" .. kind, imgui.ImVec2(0, 0), true)
    for ci, chapter in ipairs(data) do
        local shown = {}
        for _, it in ipairs(chapter.item or {}) do
            local hay = lowerCP((it.reason or "") .. " " .. (it.text or ""))
            if SMART.matchLaw(q, hay) then shown[#shown + 1] = it end
        end
        if #shown > 0 then
            local headerFlags = (q ~= "") and imgui.TreeNodeFlags.DefaultOpen or 0
            if imgui.CollapsingHeader(u8(chapter.name or "") .. "##ch" .. kind .. ci, headerFlags) then
                for ii, it in ipairs(shown) do
                    local colBadge = C_OK
                    local val = (kind == "UK") and (tonumber(it.lvl) or 1) or (tonumber(it.amount) or 0)
                    local mark
                    if kind == "UK" then
                        colBadge = (val >= 5) and C_BAD or ((val >= 3) and C_WARN or C_GOLD)
                        mark = string.format("[%d*] ", val)
                    else
                        mark = string.format("[%s$] ", tostring(it.amount or "0"))
                    end
                    imgui.TextColored(colBadge, mark)
                    imgui.SameLine()
                    local reasonU8 = u8(it.reason or "")
                    if imgui.Selectable(reasonU8 .. "##" .. kind .. ci .. "_" .. ii, false, imgui.SelectableFlags.AllowDoubleClick, imgui.ImVec2(imgui.GetContentRegionAvail().x - 115, 0)) and imgui.IsMouseDoubleClicked(0) then
                        issueLaw(kind, val, reasonU8)
                    end
                    if imgui.IsItemHovered() and it.text then imgui.SetTooltip(u8(it.text)) end
                    imgui.SameLine()
                    if imgui.SmallButton("+##add" .. kind .. ci .. "_" .. ii) then
                        cart[#cart + 1] = { val = val, reason = reasonU8 }
                    end
                    if imgui.IsItemHovered() then imgui.SetTooltip("Добавить в корзину (суммировать статьи)") end
                    imgui.SameLine()
                    imgui.PushStyleColor(imgui.Col.Button, st.canAct and C_BTN or imgui.ImVec4(0.24, 0.25, 0.28, 0.55))
                    if imgui.SmallButton((st.canAct and "Выдать" or "Оффлайн") .. "##btn" .. kind .. ci .. "_" .. ii) then
                        issueLaw(kind, val, reasonU8)
                    end
                    imgui.PopStyleColor(1)
                end
            end
        end
    end
    imgui.EndChild()
end

-- =====================================================================
-- ИГРОКИ РЯДОМ (честные 20 м + прямая видимость)
-- =====================================================================
local function drawNearby()
    imgui.TextColored(C_DIM, "Игроки в прямой видимости (до 20 м). Клик выбирает цель.")
    imgui.BeginChild("##nearbylist", imgui.ImVec2(0, 0), true)
    local list = nearbyPlayers(20, true)
    if #list == 0 then imgui.TextColored(C_DIM, "Поблизости никого нет.") end
    for _, e in ipairs(list) do
        local isSel = (targetId[0] == e.id)
        local nick = playerName(e.id)
        local tag = e.inCar and " [Авто]" or ""
        local mark = isSel and "● [ЦЕЛЬ] " or ""
        local label = string.format("%s%s [%d]   •   %.0f м%s##nb%d", mark, nick, e.id, e.dist, tag, e.id)
        if imgui.Selectable(label, isSel, 0, imgui.ImVec2(imgui.GetContentRegionAvail().x - 105, 0)) then
            setTarget(e.id)
        end
        imgui.SameLine()
        if imgui.SmallButton(ic("BOLT") .. "Быстрое##nq" .. e.id) then
            setTarget(e.id)
            quickOpen[0] = true
        end
    end
    imgui.EndChild()
end

-- =====================================================================
-- ПАТРУЛЬ (Adam / Lincoln / Mary / Air ...), /z ТАЙМЕРЫ И ЖУРНАЛ СМЕНЫ
-- =====================================================================
local function buildPatrolSquad()
    local me = (settings.ruName ~= "" and settings.ruName) or settings.callsign
    if settings.patrolPartner and #settings.patrolPartner > 0 then
        return me .. ", " .. settings.patrolPartner
    end
    return me
end

local function drawPatrol()
    local half = (imgui.GetContentRegionAvail().x - 8) / 2

    -- Левая карточка: маркировка юнита, таймер и доклады
    imgui.BeginChild("##patleft", imgui.ImVec2(half, 0), true)
    imgui.TextColored(C_ACCENT_LT, ic("BADGE_SHERIFF") .. "Юнит: " .. patrolUnitTag())
    imgui.SameLine(imgui.GetContentRegionAvail().x - 75)
    imgui.TextColored(statusColor(settings.patrolStatus), settings.patrolStatus)
    imgui.Separator()

    -- Тип патруля + Номер юнита
    imgui.TextColored(C_DIM, "Тип патруля (маркировка):")
    imgui.PushItemWidth(imgui.GetContentRegionAvail().x - 82)
    if imgui.BeginCombo("##ptype", settings.patrolType) then
        for _, pt in ipairs(PATROL_TYPES) do
            if imgui.Selectable(pt.label, settings.patrolType == pt.code) then
                settings.patrolType = pt.code
                save()
            end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui.SameLine()
    imgui.PushItemWidth(74)
    if imgui.InputTextWithHint("##pnum", "№", setBuf.patrolUnitNum, ffi.sizeof(setBuf.patrolUnitNum)) then
        settings.patrolUnitNum = ffi.string(setBuf.patrolUnitNum); save()
    end
    imgui.PopItemWidth()

    -- Напарник + кнопка «Из авто»
    imgui.TextColored(C_DIM, "Напарник(и):")
    imgui.PushItemWidth(imgui.GetContentRegionAvail().x - 86)
    if imgui.InputTextWithHint("##ppart", "Пусто = один", setBuf.patrolPartner, ffi.sizeof(setBuf.patrolPartner)) then
        settings.patrolPartner = ffi.string(setBuf.patrolPartner); save()
    end
    imgui.PopItemWidth()
    imgui.SameLine()
    if imgui.Button(ic("CAR") .. "Из авто", imgui.ImVec2(78, 0)) then
        local found = detectCarPartners()
        if #found > 0 then
            settings.patrolPartner = found
            setString(setBuf.patrolPartner, found)
            if settings.patrolType == "LINCOLN" then settings.patrolType = "ADAM" end
            save()
            notify("Напарник найден", found .. " (юнит: " .. patrolUnitTag() .. ")", "ok", 3.0)
        else
            notify("Никого нет", "Сядь в авто вместе с напарником", "warn", 2.5)
        end
    end

    -- Статус патруля
    imgui.TextColored(C_DIM, "Статус юнита:")
    imgui.PushItemWidth(-1)
    if imgui.BeginCombo("##pstat", settings.patrolStatus) then
        for _, st in ipairs(PATROL_STATUSES) do
            if imgui.Selectable(st.label, settings.patrolStatus == st.code) then
                settings.patrolStatus = st.code; save()
            end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()

    imgui.Separator()
    pushFontBig()
    imgui.TextColored(patrol.running and C_OK or C_GOLD, formatTime(patrol.elapsed))
    popFontBig()
    imgui.SameLine()
    if imgui.Button((patrol.running and (ic("PAUSE") .. "Пауза") or (ic("PLAY") .. "Старт")) .. "##ptog", imgui.ImVec2(92, 26)) then
        local starting = not patrol.running
        patrol.running = starting
        patrol.lastTick = os.clock()
        if starting and settings.patrolAutoReport and patrol.elapsed < 5 then
            runText("/r [" .. patrolUnitTag() .. "] Заступил" .. settings.sex .. " на патруль. Состав: " .. buildPatrolSquad() .. ". Район: {zone}, " .. settings.patrolStatus .. ".", {})
        end
    end
    imgui.SameLine()
    if imgui.Button(ic("ROTATE_LEFT") .. "Сброс##prst", imgui.ImVec2(74, 26)) then
        if patrol.running and settings.patrolAutoReport and patrol.elapsed > 30 then
            runText("/r [" .. patrolUnitTag() .. "] Завершил" .. settings.sex .. " патруль (" .. formatTime(patrol.elapsed) .. "). Район: {zone}, 10-99.", {})
        end
        patrol.running = false
        patrol.elapsed, patrol.lastRemindMin = 0, 0
        patrol.cuffs, patrol.arrests, patrol.tickets, patrol.wanteds = 0, 0, 0, 0
        patrol.log = {}
        patrol.lastTick = os.clock()
    end

    local bw2 = (imgui.GetContentRegionAvail().x - 8) / 2
    if imgui.Button(ic("WALKIE_TALKIE") .. "Доклад /r", imgui.ImVec2(bw2, 27)) then
        runText("/r [" .. patrolUnitTag() .. "] Патруль (" .. formatTime(patrol.elapsed) .. "). Состав: " .. buildPatrolSquad() .. ". Район: {zone}, " .. settings.patrolStatus .. ".", {})
    end
    imgui.SameLine()
    if imgui.Button(ic("CLOCK") .. "Часы + /time", imgui.ImVec2(bw2, 27)) then
        runText("/me взглянул{sex} на наручные часы с гравировкой {tag}\n/time", {})
    end

    -- Режим погони (CODE 3 + авто-подсказка смены района)
    local pAct = SMART.pursuit.active
    imgui.PushStyleColor(imgui.Col.Button, pAct and imgui.ImVec4(0.62, 0.16, 0.22, 0.94) or C_BTN)
    if imgui.Button(ic("CAR") .. (pAct and "Стоп погоня" or "Начать погоню"), imgui.ImVec2(pAct and bw2 or -1, 26)) then
        SMART.togglePursuit()
    end
    imgui.PopStyleColor(1)
    if pAct then
        imgui.SameLine()
        if imgui.Button(ic("BULLHORN") .. "10-20 в /r", imgui.ImVec2(bw2, 26)) then
            SMART.sendPursuit1020()
        end
    end

    imgui.Separator()
    local hudCol = settings.patrolHud and imgui.ImVec4(0.14, 0.44, 0.34, 0.90) or imgui.ImVec4(0.18, 0.22, 0.30, 0.90)
    imgui.PushStyleColor(imgui.Col.Button, hudCol)
    if imgui.Button(ic("LIST_CHECK") .. (settings.patrolHud and "Мини-HUD патруля: ВКЛ" or "Мини-HUD патруля: ВЫКЛ"), imgui.ImVec2(-1, 26)) then
        settings.patrolHud = not settings.patrolHud; save()
    end
    imgui.PopStyleColor(1)

    if imgui.Checkbox("Авто-доклад при старте / сбросе", ui.patrolAutoReport) then
        settings.patrolAutoReport = ui.patrolAutoReport[0]; save()
    end
    if imgui.Checkbox("Напоминание о докладе", ui.patrolRemind) then
        settings.patrolRemind = ui.patrolRemind[0]; save()
    end
    if settings.patrolRemind then
        imgui.SameLine()
        imgui.PushItemWidth(100)
        if imgui.SliderInt("мин##prm", ui.patrolRemindMin, 5, 30) then
            settings.patrolRemindMin = ui.patrolRemindMin[0]; save()
        end
        imgui.PopItemWidth()
    end

    imgui.TextColored(C_DIM, "На мини-HUD:")
    if imgui.Checkbox("Район##phz", ui.patrolHudZone) then settings.patrolHudZone = ui.patrolHudZone[0]; save() end
    imgui.SameLine()
    if imgui.Checkbox("Напарник##php", ui.patrolHudPartner) then settings.patrolHudPartner = ui.patrolHudPartner[0]; save() end
    imgui.SameLine()
    if imgui.Checkbox("Стат.##phs", ui.patrolHudStats) then settings.patrolHudStats = ui.patrolHudStats[0]; save() end
    if imgui.Checkbox("Цель (ID + статы)##pht", ui.patrolHudTarget) then settings.patrolHudTarget = ui.patrolHudTarget[0]; save() end
    imgui.EndChild()

    imgui.SameLine()

    -- Правая карточка: статистика, /z таймеры и журнал
    imgui.BeginChild("##patright", imgui.ImVec2(0, 0), true)
    imgui.TextColored(C_ACCENT_LT, ic("CLIPBOARD") .. "Статистика смены (" .. patrolUnitTag() .. ")")
    imgui.Separator()

    local function statRow(label, val, col)
        imgui.TextColored(C_DIM, label)
        imgui.SameLine(imgui.GetContentRegionAvail().x - 35)
        imgui.TextColored(col, tostring(val))
    end
    statRow("Задержания (/cuff):", patrol.cuffs, C_ACCENT_LT)
    statRow("Аресты (/arrest):", patrol.arrests, C_OK)
    statRow("Выписано штрафов (/writeticket):", patrol.tickets, C_GOLD)
    statRow("Выдано розысков (/su):", patrol.wanteds, C_WARN)

    -- Умный пошаговый мастер трафик-стопа (10-55 и 10-66)
    imgui.Separator()
    local is66 = (SMART.wizardMode == 2)
    local stepsTbl = is66 and SMART.STEPS_1066 or SMART.STEPS_1055
    local curStp   = is66 and (SMART.step1066 or 0) or (SMART.step1055 or 0)
    local nextIdx  = math.min(#stepsTbl, curStp + 1)
    local nextStep = stepsTbl[nextIdx]

    imgui.PushStyleColor(imgui.Col.Button, (not is66) and C_BTN_HOV or C_BG_CARD)
    if imgui.SmallButton("10-55##wm1") then SMART.wizardMode = 1 end
    imgui.PopStyleColor(1)
    imgui.SameLine(0, 4)
    imgui.PushStyleColor(imgui.Col.Button, is66 and imgui.ImVec4(0.62, 0.22, 0.22, 0.94) or C_BG_CARD)
    if imgui.SmallButton("10-66##wm2") then SMART.wizardMode = 2 end
    imgui.PopStyleColor(1)
    imgui.SameLine()
    imgui.TextColored(C_ACCENT_LT, string.format("(%d/%d)", curStp, #stepsTbl))
    imgui.SameLine(imgui.GetContentRegionAvail().x - 52)
    if imgui.SmallButton("Сброс##r1055") then
        if is66 then SMART.step1066 = 0 else SMART.step1055 = 0 end
    end

    local p1055 = imgui.GetCursorScreenPos()
    local w1055 = imgui.GetContentRegionAvail().x
    local dl1055 = imgui.GetWindowDrawList()
    dl1055:AddRectFilled(p1055, imgui.ImVec2(p1055.x + w1055, p1055.y + 5), colU32(0.18, 0.22, 0.30, 0.8), 3)
    if curStp > 0 then
        drawGradientRect(dl1055, p1055, imgui.ImVec2(p1055.x + w1055 * (curStp / #stepsTbl), p1055.y + 5), false, 1.0)
    end
    imgui.Dummy(imgui.ImVec2(0, 7))
    if imgui.Button(ic("PLAY") .. nextStep.title .. "##go1055", imgui.ImVec2(-1, 26)) then
        if is66 then SMART.runStep1066(nextIdx) else SMART.runStep1055(nextIdx) end
    end
    if imgui.IsItemHovered() then imgui.SetTooltip(nextStep.desc) end
    for si, stp in ipairs(stepsTbl) do
        local done = si <= curStp
        imgui.PushStyleColor(imgui.Col.Button, done and imgui.ImVec4(0.14, 0.44, 0.32, 0.90) or C_BG_CARD)
        if imgui.SmallButton((done and "✓" or tostring(si)) .. "##s55_" .. si) then
            if is66 then SMART.runStep1066(si) else SMART.runStep1055(si) end
        end
        imgui.PopStyleColor(1)
        if imgui.IsItemHovered() then imgui.SetTooltip(stp.title .. "\n" .. stp.desc) end
        if si < #stepsTbl then imgui.SameLine(0, 4) end
    end

    imgui.Separator()
    imgui.TextColored(C_ACCENT_LT, ic("HOURGLASS") .. "Активные метки /z (" .. #zTimers .. ")")
    if #zTimers == 0 then
        imgui.TextColored(C_DIM, "Нет активных меток /z.")
    else
        local now = os.clock()
        for i, z in ipairs(zTimers) do
            local rem = math.max(0, z.endTime - now)
            imgui.TextColored(rem < 60 and C_BAD or C_OK, string.format("%s [%d] — %s", z.nick, z.id, formatMMSS(rem)))
            imgui.SameLine(imgui.GetContentRegionAvail().x - 26)
            if imgui.SmallButton("X##zrm" .. i) then table.remove(zTimers, i) break end
        end
    end

    imgui.Separator()
    if imgui.Button(ic("COPY") .. "Скопировать отчёт для форума", imgui.ImVec2(-1, 28)) then
        local nameDisplay = (settings.ruName ~= "" and settings.ruName) or settings.callsign
        local report = string.format(
            "Сотрудник: %s (%s, %s)\nМаркировка: %s | Состав: %s\nВремя патруля: %s\nЗадержаний: %d | Арестов: %d | Штрафов: %d | Розысков: %d",
            nameDisplay, settings.rank, settings.tag, patrolUnitTag(), buildPatrolSquad(),
            formatTime(patrol.elapsed), patrol.cuffs, patrol.arrests, patrol.tickets, patrol.wanteds
        )
        safeSetClipboard(u8:decode(report))
        notify("Отчёт скопирован", "Вставь на форум или в Discord", "ok", 3.5)
    end
    imgui.TextColored(C_DIM, "Журнал событий смены:")
    imgui.BeginChild("##patlog", imgui.ImVec2(0, 0), true)
    if #patrol.log == 0 then
        imgui.TextColored(C_DIM, "Пока пусто.")
    else
        for i = #patrol.log, 1, -1 do
            imgui.TextColored(C_TEXT, patrol.log[i])
        end
    end
    imgui.EndChild()
    imgui.EndChild()
end

-- =====================================================================
-- РАЦИЯ /r И КОНСТРУКТОР ДЕПАРТАМЕНТА /d
-- =====================================================================
local function drawRadio()
    -- Конструктор департамента /d (с предпросмотром и защитой от случайной отправки)
    local depBoxH = SMART.depPending and 176 or 146
    imgui.PushStyleColor(imgui.Col.ChildBg, C_BG_CARD)
    imgui.BeginChild("##depbox", imgui.ImVec2(0, depBoxH), true, imgui.WindowFlags.NoScrollbar)
    imgui.TextColored(C_ACCENT_LT, ic("BULLHORN") .. "Рация Департамента (/d)")
    imgui.SameLine(imgui.GetWindowWidth() - 345)
    if imgui.Checkbox("Защита /d##dsf", ui.depSafe) then
        settings.depSafe = ui.depSafe[0]; SMART.depPending = nil; save()
    end
    imgui.SameLine()
    if imgui.Checkbox("Авто-тег /d##dat", ui.depAutoTag) then
        settings.depAutoTag = ui.depAutoTag[0]; save()
    end

    imgui.PushItemWidth(92)
    if imgui.InputTextWithHint("##depmy", "[ЛСПД]", setBuf.depMyTag, ffi.sizeof(setBuf.depMyTag)) then
        settings.depMyTag = ffi.string(setBuf.depMyTag); save()
    end
    imgui.PopItemWidth()
    imgui.SameLine(0, 2)
    if imgui.Button("v##depmyp", imgui.ImVec2(24, 0)) then imgui.OpenPopup("##depmy_pop") end
    if imgui.BeginPopup("##depmy_pop") then
        for _, t in ipairs(DEP_MY_TAGS) do
            if imgui.Selectable(t, settings.depMyTag == t) then
                settings.depMyTag = t; setString(setBuf.depMyTag, t); save()
            end
        end
        imgui.Separator()
        for _, t in ipairs({ "[LSPD]", "[SFPD]", "[LVPD]", "[RCSD]", "[FBI]", "[SWAT]" }) do
            if imgui.Selectable(t, settings.depMyTag == t) then
                settings.depMyTag = t; setString(setBuf.depMyTag, t); save()
            end
        end
        imgui.EndPopup()
    end
    imgui.SameLine()
    if imgui.Checkbox("з.к.", ui.depClosed) then
        settings.depClosed = ui.depClosed[0]; save()
    end
    if imgui.IsItemHovered() then imgui.SetTooltip("Закрытый канал (- з.к. -)") end
    imgui.SameLine()
    imgui.TextColored(C_DIM, "->")
    imgui.SameLine()
    imgui.PushItemWidth(92)
    if imgui.InputTextWithHint("##depdst", "[МЮ]", setBuf.depDstTag, ffi.sizeof(setBuf.depDstTag)) then
        settings.depDstTag = ffi.string(setBuf.depDstTag); save()
    end
    imgui.PopItemWidth()
    imgui.SameLine(0, 2)
    if imgui.Button("v##depdstp", imgui.ImVec2(24, 0)) then imgui.OpenPopup("##depdst_pop") end
    if imgui.BeginPopup("##depdst_pop") then
        for _, t in ipairs(DEP_DST_TAGS) do
            if imgui.Selectable(t, settings.depDstTag == t) then
                settings.depDstTag = t; setString(setBuf.depDstTag, t); save()
            end
        end
        imgui.Separator()
        for _, t in ipairs({ "[LSPD]", "[SFPD]", "[LVPD]", "[RCSD]", "[FBI]", "[SWAT]", "[Террористы]", "[Похитители]" }) do
            if imgui.Selectable(t, settings.depDstTag == t) then
                settings.depDstTag = t; setString(setBuf.depDstTag, t); save()
            end
        end
        imgui.EndPopup()
    end
    imgui.SameLine()
    imgui.PushItemWidth(-95)
    imgui.InputTextWithHint("##depmsg", "Сообщение в /d...", depMsgBuf, ffi.sizeof(depMsgBuf))
    imgui.PopItemWidth()
    imgui.SameLine()
    local function queueDepSend(bodyTxt)
        local fullLine = formatDepMessage(bodyTxt)
        if settings.depSafe then
            SMART.depPending = fullLine
        else
            runText(fullLine, { id = tostring(targetId[0]) })
        end
    end
    if imgui.Button("Отправить##depsend", imgui.ImVec2(87, 0)) then
        local txt = ffi.string(depMsgBuf)
        if #txt > 0 then
            queueDepSend(txt)
            if not settings.depSafe then depMsgBuf[0] = 0 end
        end
    end

    local curDepTxt = ffi.string(depMsgBuf)
    local prevLine = SMART.depPending or formatDepMessage(#curDepTxt > 0 and curDepTxt or "...")
    imgui.TextColored(SMART.depPending and C_GOLD or C_DIM, "Итог: " .. prevLine)

    if SMART.depPending then
        imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.14, 0.56, 0.34, 0.95))
        if imgui.Button(ic("CHECK") .. "Подтвердить отправку в /d##depok", imgui.ImVec2(230, 26)) then
            local toSend = SMART.depPending
            SMART.depPending = nil
            depMsgBuf[0] = 0
            runText(toSend, { id = tostring(targetId[0]) })
        end
        imgui.PopStyleColor(1)
        imgui.SameLine()
        imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.62, 0.16, 0.22, 0.95))
        if imgui.Button(ic("XMARK") .. "Отмена##depno", imgui.ImVec2(95, 26)) then
            SMART.depPending = nil
        end
        imgui.PopStyleColor(1)
    end

    local depQuick = {
        { "На связь!", "На связь!" },
        { "Волна свободна?", "Свободна ли волна департамента?" },
        { "На связи", "На связи, слушаю вас." },
        { "Конец связи", "Принято, конец связи." },
        { "Подкрепление", "Прошу подкрепление в районе {zone}!" },
        { "Помехи (откат)", "Технические неполадки, помехи..." },
    }
    for di, dq in ipairs(depQuick) do
        if di == #depQuick then
            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.54, 0.34, 0.12, 0.92))
        end
        if imgui.SmallButton(dq[1] .. "##dq" .. di) then
            setString(depMsgBuf, dq[2])
            queueDepSend(dq[2])
        end
        if di == #depQuick then imgui.PopStyleColor(1) end
        if di < #depQuick then imgui.SameLine() end
    end
    imgui.EndChild()
    imgui.PopStyleColor(1)

    -- Перехваченный запрос розыска из /r (если актуален)
    if radioReq and (os.clock() - radioReq.t) <= 30 then
        imgui.PushStyleColor(imgui.Col.ChildBg, imgui.ImVec4(0.28, 0.18, 0.10, 0.95))
        imgui.BeginChild("##rreq", imgui.ImVec2(0, 36), true, imgui.WindowFlags.NoScrollbar)
        imgui.TextColored(C_GOLD, string.format("Запрос в /r: ID %d (%d*) %s", radioReq.id, radioReq.lvl, radioReq.reason))
        imgui.SameLine(imgui.GetWindowWidth() - 180)
        if imgui.SmallButton("Выдать##rreqgo") then
            local req = radioReq
            if not sampIsPlayerConnected(req.id) then
                notify("Цель вышла из игры!", "ID [" .. req.id .. "] уже оффнулся — розыск не выдан", "alert", 4.5)
            else
                radioReq = nil
                local a = findAction("su")
                if a then
                    runText("/r 10-4, объявляю в розыск по запросу!\n" .. a.text, {
                        id = tostring(req.id), number = tostring(req.lvl), arg = req.reason, _expectedNick = playerName(req.id)
                    })
                end
            end
        end
        imgui.SameLine()
        if imgui.SmallButton("X##rreqno") then radioReq = nil end
        imgui.EndChild()
        imgui.PopStyleColor(1)
    end

    -- Быстрые тен-коды в /r
    imgui.TextColored(C_ACCENT_LT, ic("BOLT") .. "Быстрые тен-коды (1 клик в /r):")
    local codes = {
        { "10-4 (Принял)",   "/r {callsign}: 10-4, принял.",                              imgui.ImVec4(0.16, 0.36, 0.58, 0.90) },
        { "10-20 (Район)",   "/r {callsign}: 10-20, нахожусь в районе {zone}.",           imgui.ImVec4(0.16, 0.36, 0.58, 0.90) },
        { "CODE 4 (Норм)",   "/r {callsign}: район {zone}, обстановка спокойная, CODE 4.", imgui.ImVec4(0.14, 0.44, 0.32, 0.90) },
        { "CODE 3 (Срочно)", "/r {callsign}: CODE 3! Требуется поддержка в районе {zone}!", imgui.ImVec4(0.58, 0.18, 0.22, 0.90) },
        { "10-55",           "/r {callsign}: провожу 10-55 в районе {zone}, CODE 4.",      imgui.ImVec4(0.24, 0.34, 0.56, 0.90) },
        { "10-66",           "/r {callsign}: провожу 10-66 в районе {zone}, CODE 3!",      imgui.ImVec4(0.52, 0.28, 0.16, 0.90) },
    }
    for ci, c in ipairs(codes) do
        imgui.PushStyleColor(imgui.Col.Button, c[3])
        if imgui.SmallButton(c[1] .. "##tcode" .. ci) then
            runText(c[2], { id = tostring(targetId[0]) })
        end
        imgui.PopStyleColor(1)
        if ci < #codes then imgui.SameLine() end
    end

    imgui.BeginChild("##radiochild", imgui.ImVec2(0, -36), true)
    for i, line in ipairs(radio) do
        imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.45, 0.16, 0.18, 0.80))
        if imgui.SmallButton((icOnly("TRASH") ~= "" and icOnly("TRASH") or "X") .. "##rd" .. i) then
            imgui.PopStyleColor(1)
            table.remove(radio, i); save(); break
        end
        imgui.PopStyleColor(1)
        imgui.SameLine()
        if imgui.Selectable(line .. "##rs" .. i) then
            runText(line, { id = tostring(targetId[0]) })
        end
    end
    imgui.EndChild()
    imgui.PushItemWidth(-115)
    imgui.InputTextWithHint("##newradio", "Новый шаблон для /r или /d...", newRadioBuf, ffi.sizeof(newRadioBuf))
    imgui.PopItemWidth()
    imgui.SameLine()
    if imgui.Button(ic("PLUS") .. "Добавить", imgui.ImVec2(107, 0)) then
        local t = ffi.string(newRadioBuf)
        if #t > 0 then radio[#radio + 1] = t; newRadioBuf[0] = 0; save() end
    end
end

-- =====================================================================
-- ШПАРГАЛКА И БЛОКНОТ ОФИЦЕРА
-- =====================================================================
local function drawCheatsheetAndNotes()
    if imgui.BeginTabBar("##refnotes_tabs") then
        if imgui.BeginTabItem(ic("CLIPBOARD") .. "Законодалка и коды") then
            imgui.BeginChild("##cheatscroll", imgui.ImVec2(0, 0), true)

            if imgui.CollapsingHeader("Тен-коды (10-XX)", imgui.TreeNodeFlags.DefaultOpen) then
                local tcodes = {
                    { "10-4",  "Принято / понял" },
                    { "10-6",  "Занят, не могу ответить" },
                    { "10-15", "Провожу задержание подозреваемого" },
                    { "10-20", "Моё текущее местоположение" },
                    { "10-55", "Обычный трафик-стоп (остановка авто)" },
                    { "10-66", "Трафик-стоп повышенного риска (опасный преступник)" },
                    { "10-70", "Запрос поддержки / подкрепления" },
                    { "10-99", "Ситуация урегулирована / задание выполнено" },
                }
                for _, tc in ipairs(tcodes) do
                    imgui.TextColored(C_ACCENT_LT, tc[1])
                    imgui.SameLine(85)
                    imgui.TextColored(C_TEXT, "— " .. tc[2])
                end
            end

            if imgui.CollapsingHeader("Коды ситуации (CODE)", imgui.TreeNodeFlags.DefaultOpen) then
                local codes = {
                    { "CODE 0", "Офицер ранен / срочная тревога, всем юнитам!", C_BAD },
                    { "CODE 1", "Офицер в опасности, требуется немедленная помощь", C_BAD },
                    { "CODE 2", "Вызов без сирены и мигалок (обычный приоритет)", C_GOLD },
                    { "CODE 3", "Срочный вызов с сиреной и мигалками", C_WARN },
                    { "CODE 4", "Всё спокойно, помощь не требуется", C_OK },
                }
                for _, c in ipairs(codes) do
                    imgui.TextColored(c[3], c[1])
                    imgui.SameLine(85)
                    imgui.TextColored(C_TEXT, "— " .. c[2])
                end
            end

            if imgui.CollapsingHeader("Основания для проверки документов и обыска") then
                imgui.TextColored(C_ACCENT_LT, "Проверка документов:")
                imgui.TextWrapped("• Нарушение ПДД, УК или КоАП.\n• Сходство по ориентировке / нахождение в розыске.\n• Ношение маски или оружия в общественном месте.\n• Прохождение КПП, блокпоста или спец. операции.")
                imgui.Dummy(imgui.ImVec2(0, 3))
                imgui.TextColored(C_ACCENT_LT, "Личный обыск:")
                imgui.TextWrapped("• При задержании / аресте подозреваемого.\n• При наличии ордера или явных признаков преступления (оружие, наркотики).\n• Добровольное согласие гражданина.")
            end

            if imgui.CollapsingHeader("Основания для задержания и ареста") then
                imgui.TextWrapped("• Гражданин застигнут при совершении преступления или сразу после него.\n• Наличие активного розыска (/wanted) или ордера на арест.\n• Нарушение законного требования сотрудника полиции (неподчинение).\n• Покушение на жизнь сотрудника или гражданских.")
            end

            if imgui.CollapsingHeader("Порядок 10-55 и 10-66 (Трафик-стоп)") then
                imgui.TextWrapped("10-55 (обычный): доклад в /r -> требование в /m прижаться к обочине и заглушить двигатель -> коснуться фары (/fara) -> представиться (/pas) -> проверить документы -> выписать штраф (/ts) или отпустить.\n10-66 (повышенный риск): доклад CODE 3 в /r -> требование заглушить мотор и выйти с поднятыми руками -> задержание (/cf) и обыск (/fr).")
            end

            if imgui.CollapsingHeader("Стадии применения силы") then
                for _, s in ipairs({
                    "1. Присутствие офицера (визуальный контроль).",
                    "2. Устные требования и приказы.",
                    "3. Физическое воздействие (заломы, наручники).",
                    "4. Спецсредства (дубинка, тайзер, перцовый баллончик).",
                    "5. Огнестрельное оружие (только при угрозе жизни).",
                }) do imgui.TextColored(C_TEXT, s) end
            end

            if imgui.CollapsingHeader("Правило Миранды") then
                imgui.TextWrapped("Вы имеете право хранить молчание. Всё, что вы скажете, может быть использовано против вас в суде. Вы имеете право на один телефонный звонок. Ваш адвокат может присутствовать при допросе. Если вы не можете оплатить адвоката, он будет предоставлен государством.")
                if imgui.Button(ic("BULLHORN") .. "Зачитать Миранду в чат") then
                    local a = findAction("mr")
                    if a then runText(a.text, {}) end
                end
            end

            imgui.EndChild()
            imgui.EndTabItem()
        end

        if imgui.BeginTabItem(ic("NOTE_STICKY") .. "Блокнот офицера") then
            imgui.BeginChild("##nlist", imgui.ImVec2(180, 0), true)
            if imgui.Button(ic("PLUS") .. "Новая заметка", imgui.ImVec2(-1, 28)) then
                notes[#notes + 1] = { title = "Заметка " .. (#notes + 1), text = "" }
                noteUi.idx = #notes
                setString(noteUi.title, notes[noteUi.idx].title)
                setString(noteUi.text, "")
                save()
            end
            imgui.Separator()
            for i, n in ipairs(notes) do
                if imgui.Selectable(n.title .. "##nt" .. i, noteUi.idx == i) then
                    noteUi.idx = i
                    setString(noteUi.title, n.title)
                    setString(noteUi.text, n.text)
                end
            end
            imgui.EndChild()

            imgui.SameLine()
            imgui.BeginChild("##nedit", imgui.ImVec2(0, 0), true)
            if notes[noteUi.idx] then
                imgui.PushItemWidth(-1)
                imgui.TextColored(C_DIM, "Название:")
                if imgui.InputText("##ntitle", noteUi.title, ffi.sizeof(noteUi.title)) then
                    notes[noteUi.idx].title = ffi.string(noteUi.title)
                end
                imgui.TextColored(C_DIM, "Текст заметки:")
                if imgui.InputTextMultiline("##ntext", noteUi.text, ffi.sizeof(noteUi.text), imgui.ImVec2(-1, -40)) then
                    notes[noteUi.idx].text = ffi.string(noteUi.text)
                end
                imgui.PopItemWidth()
                if imgui.Button(ic("FLOPPY_DISK") .. "Сохранить##nsave") then
                    save()
                    notify("Блокнот", "Заметка сохранена", "ok", 2.5)
                end
                imgui.SameLine()
                if #notes > 1 and imgui.Button(ic("TRASH") .. "Удалить##ndel") then
                    table.remove(notes, noteUi.idx)
                    noteUi.idx = math.max(1, noteUi.idx - 1)
                    setString(noteUi.title, notes[noteUi.idx].title)
                    setString(noteUi.text, notes[noteUi.idx].text)
                    save()
                end
            end
            imgui.EndChild()
            imgui.EndTabItem()
        end

        -- ---------- 3. MDT ДОСЬЕ НАРУШИТЕЛЕЙ ----------
        if imgui.BeginTabItem(ic("USERS") .. "Досье (MDT)") then
            local qd = lowerU8(ffi.string(SMART.searchBuf))
            local nicks = {}
            for nk, d in pairs(SMART.dossier) do
                if qd == "" or lowerU8(nk):find(qd, 1, true) or lowerU8(d.note or ""):find(qd, 1, true) then
                    nicks[#nicks + 1] = { nick = nk, ts = d.ts or 0, count = d.count or 0 }
                end
            end
            table.sort(nicks, function(a, b) return a.ts > b.ts end)

            imgui.BeginChild("##mdtlist", imgui.ImVec2(220, 0), true)
            imgui.PushItemWidth(-1)
            imgui.InputTextWithHint("##mdtsearch", ic("MAGNIFYING_GLASS") .. "Поиск по нику...", SMART.searchBuf, ffi.sizeof(SMART.searchBuf))
            imgui.PopItemWidth()
            imgui.TextColored(C_DIM, "Записей в базе: " .. #nicks)
            imgui.Separator()
            for _, item in ipairs(nicks) do
                local lbl = string.format("%s (%d)##mdt_%s", item.nick, item.count, item.nick)
                if imgui.Selectable(lbl, SMART.selectedNick == item.nick) then
                    SMART.selectedNick = item.nick
                    local d = SMART.dossier[item.nick]
                    setString(SMART.noteBuf, (d and d.note) or "")
                end
            end
            if #nicks == 0 then
                imgui.TextColored(C_DIM, "База MDT пока пуста.\nЗаписи добавляются сами\nпри /su, /cuff, штрафах.")
            end
            imgui.EndChild()

            imgui.SameLine()
            imgui.BeginChild("##mdtdetail", imgui.ImVec2(0, 0), true)
            local d = SMART.dossier[SMART.selectedNick]
            if d then
                pushFontBig()
                imgui.TextColored(C_ACCENT_LT, ic("USER_POLICE") .. SMART.selectedNick)
                popFontBig()
                imgui.SameLine()
                imgui.TextColored(C_WARN, string.format("Нарушений: %d", d.count or 0))
                imgui.TextColored(C_DIM, string.format("Последний раз: %s  •  Район: %s", d.lastDate or "?", d.lastZone or "?"))
                imgui.Separator()
                imgui.TextColored(C_DIM, "Заметка офицера по подозреваемому:")
                imgui.PushItemWidth(-90)
                if imgui.InputTextWithHint("##mdtnote", "Приметы, авто, особенности...", SMART.noteBuf, ffi.sizeof(SMART.noteBuf)) then
                    d.note = ffi.string(SMART.noteBuf)
                end
                imgui.PopItemWidth()
                imgui.SameLine()
                if imgui.Button(ic("FLOPPY_DISK") .. "Сохр.##mdtsv", imgui.ImVec2(82, 0)) then
                    save(); notify("MDT", "Заметка сохранена", "ok", 2.0)
                end
                imgui.Separator()
                imgui.TextColored(C_ACCENT_LT, "История инцидентов:")
                imgui.BeginChild("##mdtev", imgui.ImVec2(0, -34), true)
                local evs = d.events or {}
                for i = #evs, 1, -1 do
                    imgui.TextWrapped(evs[i])
                end
                imgui.EndChild()
                if imgui.Button(ic("TRASH") .. "Удалить досье##mdtdel") then
                    SMART.dossier[SMART.selectedNick] = nil
                    SMART.selectedNick = ""
                    save()
                end
            else
                imgui.TextColored(C_DIM, "Выбери игрока слева, чтобы посмотреть его историю нарушений.\n\nMDT автоматически фиксирует всех, кому ты выдавал розыск, штраф, наручники, арест или /z, и предупредит тебя при повторной встрече!")
            end
            imgui.EndChild()
            imgui.EndTabItem()
        end
        imgui.EndTabBar()
    end
end

-- =====================================================================
-- ПИКЕР ИКОНОК + НАСТРОЙКА БЫСТРОГО ТАЧ-МЕНЮ (ВНУТРИ SMART)
-- =====================================================================
do
    function SMART.drawIconBtn(popupId, curIcon, onPick, btnW)
        local glyph = (curIcon and curIcon ~= "") and icOnly(curIcon) or ""
        local lbl = (glyph ~= "" and glyph or "·") .. "##btn_" .. popupId
        if imgui.Button(lbl, imgui.ImVec2(btnW or 30, 0)) then
            imgui.OpenPopup(popupId)
        end
        if imgui.BeginPopup(popupId) then
            imgui.TextColored(C_ACCENT_LT, "Выбор иконки:")
            imgui.SameLine()
            if imgui.SmallButton("Без иконки##noic_" .. popupId) then
                onPick("")
                imgui.CloseCurrentPopup()
            end
            imgui.Separator()
            local col = 0
            for idx, entry in ipairs(SMART.ICON_CATALOG) do
                local g = icOnly(entry[1])
                local bLbl = (g ~= "" and g or entry[1]:sub(1, 2)) .. "##icp_" .. popupId .. "_" .. idx
                local isSel = (curIcon == entry[1])
                if isSel then imgui.PushStyleColor(imgui.Col.Button, C_ACCENT) end
                if imgui.Button(bLbl, imgui.ImVec2(34, 30)) then
                    onPick(entry[1])
                    imgui.CloseCurrentPopup()
                end
                if isSel then imgui.PopStyleColor(1) end
                col = col + 1
                if col % 8 ~= 0 and idx < #SMART.ICON_CATALOG then imgui.SameLine(0, 4) end
            end
            imgui.EndPopup()
        end
    end

    function SMART.drawMenuSettings()
        local half = (imgui.GetContentRegionAvail().x - 8) / 2
        imgui.BeginChild("##setfastcfg", imgui.ImVec2(half, 0), true)
        imgui.TextColored(C_ACCENT_LT, ic("BOLT") .. "Активные кнопки быстрого меню")
        imgui.Separator()

        local fastIdx = {}
        for i, a in ipairs(actions) do
            if a.fast then fastIdx[#fastIdx + 1] = i end
        end
        imgui.TextColored(C_DIM, string.format("Кнопок: %d (нажми иконку для смены)", #fastIdx))

        imgui.BeginChild("##fastlistcfg", imgui.ImVec2(0, -34), true)
        for pos, ai in ipairs(fastIdx) do
            local a = actions[ai]
            SMART.drawIconBtn("fic_" .. ai, SMART.getActionIcon(a), function(newIc)
                a.icon = newIc; save()
            end, 28)
            imgui.SameLine(0, 6)
            imgui.TextColored(C_TEXT, a.desc or a.cmd or "")
            imgui.SameLine(imgui.GetWindowWidth() - 82)
            if pos > 1 then
                if imgui.SmallButton("^##fup" .. ai) then
                    local prevIdx = fastIdx[pos - 1]
                    actions[ai], actions[prevIdx] = actions[prevIdx], actions[ai]; save()
                end
            else
                imgui.Dummy(imgui.ImVec2(18, 0))
            end
            imgui.SameLine(0, 2)
            if pos < #fastIdx then
                if imgui.SmallButton("v##fdn" .. ai) then
                    local nextIdx = fastIdx[pos + 1]
                    actions[ai], actions[nextIdx] = actions[nextIdx], actions[ai]; save()
                end
            else
                imgui.Dummy(imgui.ImVec2(18, 0))
            end
            imgui.SameLine(0, 2)
            if imgui.SmallButton("X##fdel" .. ai) then
                a.fast = false; save()
            end
        end
        imgui.EndChild()

        if imgui.Button("Сбросить кнопки и иконки##rstfast", imgui.ImVec2(-1, 28)) then
            local defFast = {}
            for _, da in ipairs(DEFAULT_ACTIONS) do defFast[da.cmd] = da.fast end
            for _, a in ipairs(actions) do
                if defFast[a.cmd] ~= nil then a.fast = defFast[a.cmd] end
                a.icon = SMART.DEFAULT_ICON_BY_CMD[a.cmd] or a.icon
            end
            save(); notify("Быстрое меню", "Кнопки и иконки сброшены", "info", 2.5)
        end
        imgui.EndChild()

        imgui.SameLine()
        imgui.BeginChild("##setfastadd", imgui.ImVec2(0, 0), true)
        imgui.TextColored(C_ACCENT_LT, ic("PLUS") .. "Добавить в быстрое меню")
        imgui.Separator()
        local anyAvail = false
        for i, a in ipairs(actions) do
            if not a.fast then
                anyAvail = true
                if imgui.Button(ic("PLUS") .. SMART.actIconStr(a) .. a.desc .. "##afm" .. i, imgui.ImVec2(-1, 30)) then
                    a.fast = true; save()
                end
            end
        end
        if not anyAvail then
            imgui.TextColored(C_DIM, "Все действия уже добавлены в быстрое меню!")
        end
        imgui.EndChild()
    end

    function SMART.resetMobilePieDefaults()
        SMART.pieConfig = {
            { name = "Задержание", icon = "LOCK", items = {
                { label = "Документы",    cmd = "doc" },
                { label = "Наручники",    cmd = "cuff" },
                { label = "Конвой",       cmd = "cuffgo" },
                { label = "Снять нар.",   cmd = "uncuff" },
                { label = "Вести",        cmd = "gotome" },
                { label = "Тайзер",       cmd = "taser" },
                { label = "Метка /z",     cmd = "z" },
            }},
            { name = "Обыск", icon = "MAGNIFYING_GLASS", items = {
                { label = "Первичный",    cmd = "frisk1" },
                { label = "Полный",       cmd = "frisk" },
                { label = "Изъять",       cmd = "take" },
                { label = "Снять маску",  cmd = "unmask" },
                { label = "Миранда",      cmd = "mir" },
            }},
            { name = "Транспорт", icon = "CAR", items = {
                { label = "В авто",       cmd = "incar" },
                { label = "Из авто",      cmd = "pull" },
                { label = "Высадить",     cmd = "eject" },
                { label = "Арест КПЗ",    cmd = "arrest" },
            }},
            { name = "Мегафон", icon = "BULLHORN", items = {
                { label = "10-55 Стоп",   cmd = "m1" },
                { label = "Предупрежд.",  cmd = "m2" },
                { label = "Огонь",        cmd = "m3" },
                { label = "Уступить",     cmd = "m4" },
                { label = "10-66 Выход",  cmd = "m66" },
            }},
            { name = "Рация", icon = "WALKIE_TALKIE", items = {
                { label = "Выехал",       kind = "builtin", key = "r_start" },
                { label = "CODE 4",       kind = "builtin", key = "r_c4" },
                { label = "Подмога",      kind = "builtin", key = "r_bk" },
                { label = "Погоня",       kind = "builtin", key = "r_pursuit" },
                { label = "Часы /time",   kind = "builtin", key = "ctime" },
            }},
        }
    end

    function SMART.runMobilePieItem(it)
        if not it then return end
        if it.kind == "builtin" then
            if it.key == "r_start" then runText("/r " .. patrolUnitTag() .. ", выехал{sex} в патруль в районе {zone}, " .. settings.patrolStatus .. ".", {})
            elseif it.key == "r_c4" then runText("/r " .. patrolUnitTag() .. ", район {zone}, обстановка спокойная, CODE 4.", {})
            elseif it.key == "r_bk" then runText("/r " .. patrolUnitTag() .. ", запрашиваю подкрепление в районе {zone}! CODE 3!", {})
            elseif it.key == "r_pursuit" then SMART.togglePursuit()
            elseif it.key == "ctime" then runText("/me взглянул{sex} на наручные часы с гравировкой {tag}\n/time", {})
            elseif it.key == "main" then menuOpen[0] = true
            end
            return
        end
        local a = findAction(it.cmd)
        if a then
            if (a.args or ""):find("{id}", 1, true) and not getTargetStatus().canAct and settings.autoNearest then
                setTarget(nearestPlayer(10))
            end
            runFromMenu(a)
        end
    end

    function SMART.applyScreenPreset(preset)
        if preset == "clear" then
            SMART.screenBtns = {}
            save()
            notify("Кнопки экрана", "Все экранные кнопки удалены", "info", 2.5)
            return
        elseif preset == "patrol" then
            SMART.screenBtns = {
                { id = "sb_m1",    cmd = "m1",    label = "Мегафон",   icon = "BULLHORN", x = 0.84, y = 0.36, w = 104, h = 44, alpha = 0.86, enabled = true },
                { id = "sb_cuff",  cmd = "cuff",  label = "Наручники", icon = "LOCK",     x = 0.84, y = 0.45, w = 104, h = 44, alpha = 0.86, enabled = true },
                { id = "sb_taser", cmd = "taser", label = "Тайзер",    icon = "BOLT",     x = 0.84, y = 0.54, w = 104, h = 44, alpha = 0.86, enabled = true },
            }
        elseif preset == "arrest" then
            SMART.screenBtns = {
                { id = "sb_cuff",   cmd = "cuff",   label = "Наручн.",  icon = "LOCK",             x = 0.84, y = 0.30, w = 98, h = 42, alpha = 0.86, enabled = true },
                { id = "sb_gotome", cmd = "gotome", label = "Вести",    icon = "PERSON_WALKING",   x = 0.84, y = 0.39, w = 98, h = 42, alpha = 0.86, enabled = true },
                { id = "sb_frisk",  cmd = "frisk",  label = "Обыск",    icon = "MAGNIFYING_GLASS", x = 0.84, y = 0.48, w = 98, h = 42, alpha = 0.86, enabled = true },
                { id = "sb_incar",  cmd = "incar",  label = "В авто",   icon = "RIGHT_TO_BRACKET", x = 0.84, y = 0.57, w = 98, h = 42, alpha = 0.86, enabled = true },
            }
        end
        for _, b in ipairs(SMART.screenBtns) do SMART.sbNeedResetPos[b.id] = true end
        settings.screenBtnsEnabled = true
        ui.screenBtnsEnabled[0] = true
        save()
        notify("Кнопки экрана", "Набор применён! Нажми «Передвигать пальцем», чтобы расставить", "ok", 3.5)
    end

    function SMART.addScreenBtn(cmd, label, icon, w, h, alpha)
        local n = #SMART.screenBtns + 1
        local id = "sb_" .. tostring(math.floor(os.clock() * 1000)) .. "_" .. n
        local yOff = math.min(0.80, 0.26 + ((n - 1) % 6) * 0.09)
        local xOff = (n > 6) and 0.70 or 0.84
        SMART.screenBtns[n] = {
            id = id,
            cmd = cmd or "cuff",
            label = (label and #label > 0) and label or ("/" .. tostring(cmd or "?")),
            icon = icon or "",
            x = xOff, y = yOff,
            w = math.max(54, math.min(180, math.floor(w or 96))),
            h = math.max(32, math.min(84, math.floor(h or 44))),
            alpha = math.max(0.35, math.min(1.0, alpha or 0.88)),
            enabled = true,
        }
        SMART.sbNeedResetPos[id] = true
        settings.screenBtnsEnabled = true
        ui.screenBtnsEnabled[0] = true
        save()
    end

    function SMART.findTouchedPlayer(mx, my, maxRad)
        if not isSampAvailable() then return -1, 9999, 0, 0 end
        local okMy, px, py, pz = pcall(getCharCoordinates, PLAYER_PED)
        if not okMy then return -1, 9999, 0, 0 end
        local camOk, camX, camY, camZ = pcall(getActiveCameraCoordinates)
        if not camOk then camX, camY, camZ = px, py, pz + 0.8 end
        local maxD = settings.aimMaxDist or 20
        local bestId, bestScreenD, bestSx, bestSy = -1, maxRad or 76, 0, 0
        local maxId = sampGetMaxPlayerId(true) or 1000
        for id = 0, math.min(maxId, 1000) do
            if sampIsPlayerConnected(id) then
                local okP, ped = sampGetCharHandleBySampPlayerId(id)
                if okP and ped and ped ~= PLAYER_PED and doesCharExist(ped) then
                    local tx, ty, tz = getCharCoordinates(ped)
                    local d3 = getDistanceBetweenCoords3d(px, py, pz, tx, ty, tz)
                    if d3 <= maxD then
                        local losOk, clear = pcall(isLineOfSightClear, camX, camY, camZ, tx, ty, tz + 0.65, true, false, false, true, false)
                        if losOk and clear then
                            for _, zOff in ipairs({ 0.25, 0.80 }) do
                                local onOk, onScr = pcall(isPointOnScreen, tx, ty, tz + zOff, 0.6)
                                if onOk and onScr then
                                    local cOk, sx, sy = pcall(convert3DCoordsToScreen, tx, ty, tz + zOff)
                                    if cOk and sx and sy then
                                        local sd = math.sqrt((sx - mx)^2 + (sy - my)^2)
                                        if sd < bestScreenD then
                                            bestScreenD = sd
                                            bestId, bestSx, bestSy = id, sx, sy
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        return bestId, bestScreenD, bestSx, bestSy
    end

    function SMART.drawScreenBtnsSettings()
        local S = mobScale()
        local bh = math.max(30, math.floor(30 * S))
        if imgui.Checkbox("Показывать свои кнопки на экране##sben", ui.screenBtnsEnabled) then
            settings.screenBtnsEnabled = ui.screenBtnsEnabled[0]; save()
        end
        imgui.SameLine(0, 12)
        imgui.PushStyleColor(imgui.Col.Button, C_ACCENT)
        if imgui.Button(ic("CROSSHAIRS") .. "Передвигать пальцем на экране##sbmv", imgui.ImVec2(math.max(210, math.floor(225 * S)), bh)) then
            SMART.editScreenBtns = true
            menuOpen[0] = false
            notify("Расстановка кнопок", "Перетащи кнопки пальцем в нужное место и нажми «Готово» сверху", "info", 5.0)
        end
        imgui.PopStyleColor(1)

        imgui.SameLine(0, 8)
        if imgui.SmallButton("Набор: Патруль##sbp1") then SMART.applyScreenPreset("patrol") end
        imgui.SameLine(0, 4)
        if imgui.SmallButton("Набор: Задержание##sbp2") then SMART.applyScreenPreset("arrest") end
        imgui.SameLine(0, 4)
        if imgui.SmallButton("Очистить##sbp3") then SMART.applyScreenPreset("clear") end

        imgui.Separator()
        local half = (imgui.GetContentRegionAvail().x - 8) / 2

        -- ЛЕВАЯ КОЛОНКА: список своих экранных кнопок
        imgui.BeginChild("##sblist", imgui.ImVec2(half, 0), true)
        imgui.TextColored(C_ACCENT_LT, ic("BOLT") .. "Кнопки на экране (" .. #SMART.screenBtns .. ")")
        imgui.Separator()
        if #SMART.screenBtns == 0 then
            imgui.TextWrapped("Пока нет ни одной кнопки. Выбери команду справа или нажми «Набор: Патруль» сверху.")
        else
            local delIdx = nil
            for bi, b in ipairs(SMART.screenBtns) do
                SMART.drawIconBtn("sbic_" .. bi, b.icon or "", function(newIc)
                    b.icon = newIc; save()
                end, 26)
                imgui.SameLine(0, 6)
                local enCol = b.enabled and C_TEXT or C_DIM
                imgui.TextColored(enCol, (b.label or b.cmd) .. "  (/" .. tostring(b.cmd) .. ")")
                imgui.SameLine(math.max(120, imgui.GetWindowWidth() - 94))
                if imgui.SmallButton((b.enabled and "ВКЛ" or "ВЫКЛ") .. "##sbtg" .. bi) then
                    b.enabled = not b.enabled; save()
                end
                imgui.SameLine(0, 4)
                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.55, 0.16, 0.18, 0.85))
                if imgui.SmallButton("X##sbdel" .. bi) then delIdx = bi end
                imgui.PopStyleColor(1)
            end
            if delIdx then
                table.remove(SMART.screenBtns, delIdx)
                save()
            end
        end
        imgui.EndChild()

        -- ПРАВАЯ КОЛОНКА: добавить новую кнопку на экран
        imgui.SameLine()
        imgui.BeginChild("##sbadd", imgui.ImVec2(0, 0), true)
        imgui.TextColored(C_ACCENT_LT, ic("PLUS") .. "Добавить свою кнопку на экран")
        imgui.Separator()
        local edB = SMART.sbEditor
        local selAct = findAction(edB.cmd)
        local prevCmd = selAct and (selAct.desc .. " (/" .. selAct.cmd .. ")") or ("/" .. tostring(edB.cmd))
        imgui.TextColored(C_DIM, "Команда (из списка или своего Редактора):")
        imgui.PushItemWidth(-1)
        if imgui.BeginCombo("##sbcmd", prevCmd) then
            for _, a in ipairs(actions) do
                local lbl = SMART.actIconStr(a) .. a.desc .. " (/" .. a.cmd .. ")"
                if imgui.Selectable(lbl .. "##sbc_" .. a.cmd, edB.cmd == a.cmd) then
                    edB.cmd = a.cmd
                    edB.icon = SMART.getActionIcon(a)
                    setString(edB.labelBuf, a.desc:sub(1, 20))
                end
            end
            imgui.EndCombo()
        end
        imgui.PopItemWidth()

        imgui.TextColored(C_DIM, "Короткая подпись и иконка:")
        SMART.drawIconBtn("sbed_ic", edB.icon or "", function(newIc) edB.icon = newIc end, 30)
        imgui.SameLine(0, 6)
        imgui.PushItemWidth(-1)
        imgui.InputTextWithHint("##sblbl", "Текст на кнопке (напр. Наручн.)", edB.labelBuf, ffi.sizeof(edB.labelBuf))
        imgui.PopItemWidth()

        imgui.PushItemWidth(-1)
        imgui.SliderInt("Ширина##sbw", edB.w, 54, 170)
        imgui.SliderInt("Высота##sbh", edB.h, 32, 76)
        imgui.SliderFloat("Прозрачность##sba", edB.alpha, 0.35, 1.00)
        imgui.PopItemWidth()

        imgui.Dummy(imgui.ImVec2(0, 4))
        imgui.PushStyleColor(imgui.Col.Button, C_ACCENT)
        if imgui.Button(ic("PLUS") .. "Добавить кнопку на экран##sbgo", imgui.ImVec2(-1, math.max(34, math.floor(34 * S)))) then
            local lbl = ffi.string(edB.labelBuf)
            if #lbl == 0 and selAct then lbl = selAct.desc:sub(1, 18) end
            SMART.addScreenBtn(edB.cmd, lbl, edB.icon, edB.w[0], edB.h[0], edB.alpha[0])
            notify("Кнопка добавлена", "«" .. lbl .. "» появилась на экране. Можно перетащить пальцем!", "ok", 3.5)
        end
        imgui.PopStyleColor(1)
        imgui.EndChild()
    end
end

-- =====================================================================
-- РЕДАКТОР ДЕЙСТВИЙ + ПЕРСОНАЛЬНЫЕ ГОРЯЧИЕ КЛАВИШИ + ЛОКАЛЬНЫЙ ТЕСТ
-- =====================================================================
local function loadEditor(i)
    ed.idx = i
    ed.capturingKey = false
    local a = actions[i]
    if not a then
        setString(ed.cmd, "") setString(ed.desc, "") setString(ed.args, "") setString(ed.text, "")
        ed.fast[0] = false
        ed.cat = "custom"
        ed.icon = "BOLT"
        ed.hotkey = nil
        return
    end
    setString(ed.cmd, a.cmd) setString(ed.desc, a.desc) setString(ed.args, a.args)
    setString(ed.text, a.text)
    ed.fast[0] = a.fast and true or false
    ed.cat = a.cat or DEFAULT_CAT_BY_CMD[a.cmd] or "custom"
    ed.icon = SMART.getActionIcon(a)
    ed.hotkey = a.hotkey and { alt = a.hotkey.alt, ctrl = a.hotkey.ctrl, shift = a.hotkey.shift, key = a.hotkey.key } or nil
end

local function drawEditor()
    imgui.BeginChild("##edleft", imgui.ImVec2(205, 0), true)
    imgui.PushItemWidth(-1)
    imgui.InputTextWithHint("##edsearch", ic("MAGNIFYING_GLASS") .. "Поиск...", edSearchBuf, ffi.sizeof(edSearchBuf))
    imgui.PopItemWidth()
    if imgui.Button(ic("PLUS") .. "Новое действие", imgui.ImVec2(-1, 28)) then loadEditor(0) end
    imgui.Separator()
    local q = lowerU8(ffi.string(edSearchBuf))
    imgui.BeginChild("##edscroll", imgui.ImVec2(0, 0), false)
    for i, a in ipairs(actions) do
        if q == "" or lowerU8(a.cmd):find(q, 1, true) or lowerU8(a.desc):find(q, 1, true) then
            local mark = a.fast and "* " or "  "
            local hk = (a.hotkey and a.hotkey.key) and (" [" .. formatHotkey(a.hotkey) .. "]") or ""
            if imgui.Selectable(mark .. "/" .. a.cmd .. hk .. " — " .. a.desc .. "##ed" .. i, ed.idx == i) then
                loadEditor(i)
            end
        end
    end
    imgui.EndChild()
    imgui.EndChild()

    imgui.SameLine()
    imgui.BeginChild("##edform", imgui.ImVec2(0, 0), true)
    imgui.PushItemWidth(160)
    imgui.InputText("Команда##edcmd", ed.cmd, ffi.sizeof(ed.cmd))
    imgui.SameLine()
    imgui.PushItemWidth(-1)
    imgui.InputText("Аргументы##edargs", ed.args, ffi.sizeof(ed.args))
    imgui.PopItemWidth()
    imgui.PopItemWidth()

    SMART.drawIconBtn("##ed_icon_pick", ed.icon, function(newIc) ed.icon = newIc end, 32)
    imgui.SameLine()
    imgui.PushItemWidth(imgui.GetContentRegionAvail().x - 165)
    imgui.InputTextWithHint("##eddesc", "Название кнопки...", ed.desc, ffi.sizeof(ed.desc))
    imgui.PopItemWidth()
    imgui.SameLine()
    imgui.PushItemWidth(155)
    if imgui.BeginCombo("##edcat", catLabel(ed.cat)) then
        for _, c in ipairs(ACTION_CATEGORIES) do
            if c.id ~= "all" then
                if imgui.Selectable(ic(c.icon) .. c.label, ed.cat == c.id) then ed.cat = c.id end
            end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()

    imgui.Checkbox("Показывать в быстром тач-меню", ed.fast)

    imgui.PushItemWidth(-1)
    imgui.InputTextMultiline("##edtext", ed.text, ffi.sizeof(ed.text), imgui.ImVec2(-1, 130))
    imgui.PopItemWidth()

    local tags = {
        { "{id}", "ID цели" }, { "{nick}", "Ник цели" }, { "{ru_nick}", "Ник без _" },
        { "{number}", "Число" }, { "{arg}", "Причина/текст" }, { "{my_id}", "Твой ID" },
        { "{ru_name}", "Твоё имя" }, { "{rank}", "Звание" }, { "{tag}", "Тег" },
        { "{callsign}", "Позывной" }, { "{sex}", "Пол (а/пусто)" }, { "{zone}", "Район" },
        { "{city}", "Город" }, { "{car}", "Ближ. авто" }, { "{my_car}", "Твой т/с" },
        { "{hp}", "Твоё HP" }, { "{ap}", "Твоя броня" }, { "{time}", "Время" },
        { "{date}", "Дата" }, { "{unit}", "Юнит (ADAM-10)" }, { "{patrol_type}", "Тип патруля" },
        { "{partner}", "Напарник" }, { "{status}", "Статус патруля" }, { "{patrol_time}", "Время смены" },
        { "{pause}", "Пауза 1.5с" }, { "{siren}", "Мигалки" },
    }
    local rowW, curW = imgui.GetContentRegionAvail().x, 0
    for ti, tg in ipairs(tags) do
        local bw = imgui.CalcTextSize(tg[1]).x + 14
        if curW > 0 and (curW + bw) > rowW then curW = 0
        elseif curW > 0 then imgui.SameLine(0, 4) end
        curW = curW + bw + 4
        if imgui.SmallButton(tg[1] .. "##tg" .. ti) then
            setString(ed.text, ffi.string(ed.text) .. tg[1])
        end
        if imgui.IsItemHovered() then imgui.SetTooltip(tg[2]) end
    end

    imgui.Separator()
    if imgui.Button(ic("FLOPPY_DISK") .. "Сохранить") then
        local cmd = ffi.string(ed.cmd):gsub("^/", ""):gsub("%s", "")
        if #cmd > 0 then
            local item = {
                cmd = cmd, desc = ffi.string(ed.desc), args = ffi.string(ed.args),
                fast = ed.fast[0], cat = ed.cat or "custom", icon = ed.icon or "", text = ffi.string(ed.text), hotkey = ed.hotkey
            }
            if ed.idx > 0 and actions[ed.idx] then actions[ed.idx] = item
            else actions[#actions + 1] = item ed.idx = #actions end
            save()
            registerCommands()
            notify("Сохранено", "Команда /" .. cmd .. " обновлена", "ok", 2.5)
        end
    end
    imgui.SameLine()
    if imgui.Button(ic("EYE") .. "Тест (локально)") then
        local previewLines = splitLines(ffi.string(ed.text))
        local p = { id = tostring(targetId[0]), number = tostring(numBuf[0]), arg = ffi.string(argBuf) }
        chat("--- Локальный предпросмотр (видишь только ты) ---")
        for _, l in ipairs(previewLines) do
            chat("{AAAAAA}" .. fillUtf8(l, p))
        end
    end
    imgui.SameLine()
    if imgui.Button(ic("TRASH") .. "Удалить") and actions[ed.idx] then
        table.remove(actions, ed.idx)
        loadEditor(0); save(); registerCommands()
    end
    imgui.SameLine()
    if imgui.Button(ic("ROTATE_LEFT") .. "Сброс") then
        copyDefaults(); loadEditor(0); save(); registerCommands()
    end
    imgui.EndChild()
end

-- =====================================================================
-- НАСТРОЙКИ (Профиль, Кастомизация интерфейса, Наводка ПКМ и Функции)
-- =====================================================================
local function drawSettings()
    if imgui.BeginTabBar("##settabs") then
        -- ---------- 1. ПРОФИЛЬ И СЕРВЕР ----------
        if imgui.BeginTabItem(ic("ID_CARD") .. "Профиль и Сервер") then
            local half = (imgui.GetContentRegionAvail().x - 8) / 2
            imgui.BeginChild("##setprof", imgui.ImVec2(half, 0), true)
            imgui.TextColored(C_ACCENT_LT, ic("USER_POLICE") .. "Данные сотрудника")
            imgui.Separator()
            imgui.PushItemWidth(-1)
            local function field(label, key)
                imgui.TextColored(C_DIM, label)
                if imgui.InputText("##set_" .. key, setBuf[key], ffi.sizeof(setBuf[key])) then
                    settings[key] = ffi.string(setBuf[key]); save()
                end
            end
            field("Имя Фамилия (рус.):", "ruName")
            field("Должность / звание:", "rank")
            field("Тег организации (напр. ЛСПД):", "tag")
            field("Позывной для рации:", "callsign")
            imgui.PopItemWidth()

            imgui.TextColored(C_DIM, "Пол персонажа:")
            if imgui.RadioButtonBool("Мужской", settings.sex == "") then settings.sex = ""; save() end
            imgui.SameLine()
            if imgui.RadioButtonBool("Женский", settings.sex == "а") then settings.sex = "а"; save() end
            imgui.EndChild()

            imgui.SameLine()
            imgui.BeginChild("##setsrv", imgui.ImVec2(0, 0), true)
            imgui.TextColored(C_ACCENT_LT, ic("GAVEL") .. "Сервер (таблицы УК и ПДД)")
            imgui.Separator()
            local detected, dname = detectServer()
            imgui.TextColored(C_OK, "Определён: " .. (dname and (dname .. " [" .. detected .. "]") or "авто (01)"))
            local preview = (settings.server == "auto") and "Автоопределение" or settings.server
            imgui.PushItemWidth(-1)
            if imgui.BeginCombo("##srv", preview) then
                if imgui.Selectable("Автоопределение", settings.server == "auto") then settings.server = "auto"; save() end
                for _, s in ipairs(SERVERS) do
                    if imgui.Selectable(s[1] .. " [" .. s[2] .. "]", settings.server == s[2]) then
                        settings.server = s[2]; save()
                    end
                end
                imgui.EndCombo()
            end
            imgui.PopItemWidth()
            imgui.Separator()
            imgui.TextColored(C_ACCENT_LT, ic("SLIDERS") .. "Отыгровки")
            local ch = false
            if imgui.Checkbox("Отыгрывать RP (/me /do /todo /try)", ui.rp) then ch = true end
            if imgui.Checkbox("RP-отыгровка оружия (достать / убрать)", ui.rpGun) then ch = true end
            if imgui.SliderInt("Пауза строк (мс)", ui.delayMs, 500, 3000) then ch = true end
            if ch then
                settings.rp, settings.rpGun, settings.delayMs = ui.rp[0], ui.rpGun[0], ui.delayMs[0]
                save()
            end
            imgui.Separator()
            imgui.TextColored(C_ACCENT_LT, ic("CLOUD_ARROW_DOWN") .. "Обновление (v" .. SMART.UPD.curVer .. ")")
            imgui.PushItemWidth(-1)
            if imgui.InputTextWithHint("##updurl", "Ссылка на version.json или .lua", setBuf.updateUrl, ffi.sizeof(setBuf.updateUrl)) then
                settings.updateUrl = ffi.string(setBuf.updateUrl); save()
            end
            imgui.PopItemWidth()
            local U = SMART.UPD
            local uCol = (U.state == "available" or U.state == "done") and C_OK or (U.state == "error" and C_BAD or (U.state == "checking" and C_GOLD or C_DIM))
            imgui.TextColored(uCol, U.msg)
            if U.changelog and #U.changelog > 0 then imgui.TextWrapped(U.changelog) end
            if imgui.Button(ic("ARROWS_ROTATE") .. (U.busy and "Загрузка..." or "Проверить") .. "##chkupd", imgui.ImVec2(145, 28)) and not U.busy then
                SMART.checkUpdate()
            end
            if U.dlUrl and #U.dlUrl > 0 and (U.state == "available" or U.state == "uptodate") and not U.busy then
                imgui.SameLine()
                imgui.PushStyleColor(imgui.Col.Button, U.state == "available" and imgui.ImVec4(0.14, 0.56, 0.34, 0.95) or C_BTN)
                if imgui.Button(ic("DOWNLOAD") .. (U.state == "available" and ("Обновить v" .. tostring(U.remoteVer)) or "Переустановить") .. "##instupd", imgui.ImVec2(-1, 28)) then
                    SMART.installUpdate()
                end
                imgui.PopStyleColor(1)
            end
            imgui.EndChild()
            imgui.EndTabItem()
        end

        -- ---------- 2. ГРАФИКА И ОФОРМЛЕНИЕ ----------
        if imgui.BeginTabItem(ic("PALETTE") .. "Графика") then
            if imgui.BeginTabBar("##gfxsub") then
                if imgui.BeginTabItem(ic("PALETTE") .. "Темы и Градиент") then
                    local half = (imgui.GetContentRegionAvail().x - 8) / 2
                    imgui.BeginChild("##uileft", imgui.ImVec2(half, 0), true)
                    imgui.TextColored(C_ACCENT_LT, ic("PALETTE") .. "Готовые темы и цвета")
                    imgui.Separator()
                    for tid = 1, #THEMES do
                        local th = THEMES[tid]
                        local c = imgui.ImVec4(th.accent[1] * 0.65, th.accent[2] * 0.65, th.accent[3] * 0.65, 0.92)
                        local chv = imgui.ImVec4(th.accent[1] * 0.85, th.accent[2] * 0.85, th.accent[3] * 0.85, 1.0)
                        imgui.PushStyleColor(imgui.Col.Button, c)
                        imgui.PushStyleColor(imgui.Col.ButtonHovered, chv)
                        if imgui.Button(th.name .. "##th" .. tid, imgui.ImVec2((imgui.GetContentRegionAvail().x - 8) / 2, 26)) then
                            applyThemePreset(tid)
                        end
                        imgui.PopStyleColor(2)
                        if tid % 2 == 1 and tid < #THEMES then imgui.SameLine() end
                    end
                    imgui.Separator()
                    if settings.gradMode == 0 then
                        if imgui.ColorEdit3("Цвет акцента", ui.accentCol, 0) then
                            settings.accentR, settings.accentG, settings.accentB = ui.accentCol[0], ui.accentCol[1], ui.accentCol[2]
                            applyTheme(); save()
                        end
                    end
                    if imgui.ColorEdit3("Цвет фона окон", ui.bgCol, 0) then
                        settings.bgR, settings.bgG, settings.bgB = ui.bgCol[0], ui.bgCol[1], ui.bgCol[2]
                        applyTheme(); save()
                    end
                    imgui.Dummy(imgui.ImVec2(0, 4))
                    if imgui.Button(ic("ROTATE_LEFT") .. "Сбросить в нативный стиль", imgui.ImVec2(-1, 28)) then
                        settings.uiAlpha, settings.hudAlpha = 0.96, 0.88
                        settings.uiRounding, settings.uiScale, settings.uiBorder, settings.actionCols = 10, 1.0, 1.0, 2
                        settings.winW, settings.winH, settings.quickSize = 90, 86, 78
                        SMART.applyWinResize, SMART.applyQuickResize = true, true
                        settings.gradMode, settings.gradSpeed = 0, 1.0
                        settings.bgAnimMode, settings.bgAnimAlpha, settings.bgAnimSpeed, settings.bgCustomFile = 0, 0.42, 1.0, ""
                        settings.menuIcons = true
                        BG.release(); BG.custom.loadedName = nil
                        syncUi(); applyThemePreset(1)
                    end
                    imgui.EndChild()

                    imgui.SameLine()
                    imgui.BeginChild("##uigrad", imgui.ImVec2(0, 0), true)
                    imgui.TextColored(C_ACCENT_LT, ic("BOLT") .. "Переливающийся градиент")
                    imgui.Separator()
                    imgui.PushItemWidth(-1)
                    if imgui.BeginCombo("##gradmode", GRAD_MODES[settings.gradMode] or GRAD_MODES[0]) then
                        for gm = 0, 2 do
                            if imgui.Selectable(GRAD_MODES[gm], settings.gradMode == gm) then
                                settings.gradMode = gm; applyTheme(); save()
                            end
                        end
                        imgui.EndCombo()
                    end
                    imgui.PopItemWidth()
                    if settings.gradMode == 1 then
                        local gpW = (imgui.GetContentRegionAvail().x - 8) / 2
                        for gi, gp in ipairs(GRAD_PRESETS) do
                            local gc = imgui.ImVec4(gp.c1[1] * 0.55 + gp.c2[1] * 0.25, gp.c1[2] * 0.55 + gp.c2[2] * 0.25, gp.c1[3] * 0.55 + gp.c2[3] * 0.25, 0.92)
                            imgui.PushStyleColor(imgui.Col.Button, gc)
                            if imgui.Button(gp.name .. "##gp" .. gi, imgui.ImVec2(gpW, 24)) then
                                settings.grad1R, settings.grad1G, settings.grad1B = gp.c1[1], gp.c1[2], gp.c1[3]
                                settings.grad2R, settings.grad2G, settings.grad2B = gp.c2[1], gp.c2[2], gp.c2[3]
                                syncUi(); applyTheme(); save()
                            end
                            imgui.PopStyleColor(1)
                            if gi % 2 == 1 and gi < #GRAD_PRESETS then imgui.SameLine() end
                        end
                        if imgui.ColorEdit3("Градиент: Цвет 1", ui.grad1Col, 0) then
                            settings.grad1R, settings.grad1G, settings.grad1B = ui.grad1Col[0], ui.grad1Col[1], ui.grad1Col[2]
                            applyTheme(); save()
                        end
                        if imgui.ColorEdit3("Градиент: Цвет 2", ui.grad2Col, 0) then
                            settings.grad2R, settings.grad2G, settings.grad2B = ui.grad2Col[0], ui.grad2Col[1], ui.grad2Col[2]
                            applyTheme(); save()
                        end
                    end
                    if settings.gradMode > 0 then
                        if imgui.SliderFloat("Скорость перелива", ui.gradSpeed, 0.2, 3.0) then
                            settings.gradSpeed = ui.gradSpeed[0]; save()
                        end
                        local gp = imgui.GetCursorScreenPos()
                        local gw = imgui.GetContentRegionAvail().x
                        drawGradientRect(imgui.GetWindowDrawList(), gp, imgui.ImVec2(gp.x + gw, gp.y + 14), false, 1.0)
                        imgui.Dummy(imgui.ImVec2(gw, 16))
                    end
                    imgui.EndChild()
                    imgui.EndTabItem()
                end

                if imgui.BeginTabItem(ic("FIRE") .. "Фоны и Гифки") then
                    imgui.BeginChild("##uibg", imgui.ImVec2(0, 0), true)
                    imgui.TextColored(C_ACCENT_LT, ic("EYE") .. "Анимированный фон (60 FPS) или своя GIF / картинка")
                    imgui.Separator()
                    for bi, bm in ipairs({ 0, 1, 2, 3, 4, 5, 7, 6 }) do
                        local sel = (settings.bgAnimMode == bm)
                        if sel then imgui.PushStyleColor(imgui.Col.Button, C_ACCENT) end
                        if imgui.SmallButton(BG_ANIM_MODES[bm] .. "##bgchip" .. bm) then
                            settings.bgAnimMode = bm
                            if bm == 6 then
                                BG.scan()
                                if (settings.bgCustomFile or "") == "" and #BG.files > 0 then
                                    settings.bgCustomFile = BG.files[1].name; BG.custom.loadedName = nil
                                end
                            end
                            applyTheme(); save()
                        end
                        if sel then imgui.PopStyleColor(1) end
                        if bi % 4 ~= 0 and bi < 8 then imgui.SameLine(0, 4) end
                    end
                    if settings.bgAnimMode == 6 then
                        imgui.Separator()
                        imgui.PushItemWidth(imgui.GetContentRegionAvail().x - 104)
                        local curF = (settings.bgCustomFile ~= "" and settings.bgCustomFile) or "Выбрать GIF / картинку..."
                        if imgui.BeginCombo("##bgfile", curF) then
                            for _, bf in ipairs(BG.files) do
                                local lbl = (bf.isDir and "[Folder] " or "") .. bf.name
                                if imgui.Selectable(lbl, settings.bgCustomFile == bf.name) then
                                    settings.bgCustomFile = bf.name; BG.custom.loadedName = nil; save()
                                end
                            end
                            imgui.EndCombo()
                        end
                        imgui.PopItemWidth()
                        imgui.SameLine()
                        if imgui.Button(ic("ROTATE_LEFT") .. "Обновить", imgui.ImVec2(96, 0)) then
                            BG.scan(); BG.custom.loadedName = nil
                        end
                        if #BG.files > 0 then
                            local rowW, curW = imgui.GetContentRegionAvail().x, 0
                            for bi = 1, math.min(8, #BG.files) do
                                local bf = BG.files[bi]
                                local shortName = bf.name:gsub("%.[^%.]+$", "")
                                local bw = imgui.CalcTextSize(shortName).x + 14
                                if curW > 0 and (curW + bw) > rowW then curW = 0
                                elseif curW > 0 then imgui.SameLine(0, 4) end
                                curW = curW + bw + 4
                                local sel = (settings.bgCustomFile == bf.name)
                                imgui.PushStyleColor(imgui.Col.Button, sel and C_BTN_HOV or C_BG_CARD)
                                if imgui.SmallButton(shortName .. "##bgq" .. bi) then
                                    settings.bgCustomFile = bf.name; BG.custom.loadedName = nil; save()
                                end
                                imgui.PopStyleColor(1)
                            end
                        end
                        if BG.custom.err then imgui.TextColored(C_BAD, "Ошибка: " .. BG.custom.err)
                        elseif #BG.custom.info > 0 then imgui.TextColored(C_OK, "Загружено: " .. BG.custom.info) end
                    end
                    if settings.bgAnimMode > 0 then
                        imgui.Separator()
                        local bch = false
                        if imgui.SliderFloat("Яркость фона", ui.bgAnimAlpha, 0.12, 0.90) then bch = true end
                        if imgui.SliderFloat("Скорость анимации", ui.bgAnimSpeed, 0.3, 2.5) then bch = true end
                        if bch then
                            settings.bgAnimAlpha, settings.bgAnimSpeed = ui.bgAnimAlpha[0], ui.bgAnimSpeed[0]; save()
                        end
                    end
                    imgui.EndChild()
                    imgui.EndTabItem()
                end

                if imgui.BeginTabItem(ic("SLIDERS") .. "Окна и Иконки") then
                    local half = (imgui.GetContentRegionAvail().x - 8) / 2
                    imgui.BeginChild("##uiwinsz", imgui.ImVec2(half, 0), true)
                    imgui.TextColored(C_ACCENT_LT, ic("SLIDERS") .. "Размер окон (Mobile)")
                    imgui.Separator()
                    if imgui.SmallButton("Компакт##ws1") then
                        settings.winW, settings.winH = 70, 74; ui.winW[0], ui.winH[0] = 70, 74; SMART.applyWinResize = true; save()
                    end
                    imgui.SameLine(0, 4)
                    if imgui.SmallButton("Среднее##ws2") then
                        settings.winW, settings.winH = 82, 82; ui.winW[0], ui.winH[0] = 82, 82; SMART.applyWinResize = true; save()
                    end
                    imgui.SameLine(0, 4)
                    if imgui.SmallButton("Полное##ws3") then
                        settings.winW, settings.winH = 92, 88; ui.winW[0], ui.winH[0] = 92, 88; SMART.applyWinResize = true; save()
                    end
                    local wch = false
                    if imgui.SliderInt("Ширина окна (%)", ui.winW, 55, 98) then wch = true end
                    if imgui.SliderInt("Высота окна (%)", ui.winH, 55, 96) then wch = true end
                    if wch then
                        settings.winW, settings.winH = ui.winW[0], ui.winH[0]; SMART.applyWinResize = true; save()
                    end
                    if imgui.SliderInt("Быстрое меню (%)", ui.quickSize, 55, 95) then
                        settings.quickSize = ui.quickSize[0]; SMART.applyQuickResize = true; save()
                    end
                    imgui.Separator()
                    if imgui.Checkbox("Показывать иконки на кнопках##micons", ui.menuIcons) then
                        settings.menuIcons = ui.menuIcons[0]; save()
                    end
                    imgui.EndChild()

                    imgui.SameLine()
                    imgui.BeginChild("##uigeom", imgui.ImVec2(0, 0), true)
                    imgui.TextColored(C_ACCENT_LT, ic("PALETTE") .. "Прозрачность и стиль")
                    imgui.Separator()
                    local uch = false
                    if imgui.SliderFloat("Прозрачность меню", ui.uiAlpha, 0.55, 1.00) then uch = true end
                    if imgui.SliderFloat("Прозрачность HUD", ui.hudAlpha, 0.35, 1.00) then uch = true end
                    if imgui.SliderInt("Скругление углов", ui.uiRounding, 0, 18) then uch = true end
                    if imgui.SliderFloat("Масштаб интерфейса", ui.uiScale, 0.70, 1.50) then uch = true end
                    if imgui.SliderFloat("Толщина рамок", ui.uiBorder, 0.0, 2.5) then uch = true end
                    imgui.TextColored(C_DIM, "Колонок в «Действия»:")
                    imgui.SameLine()
                    if imgui.RadioButtonIntPtr("1", ui.actionCols, 1) then uch = true end
                    imgui.SameLine()
                    if imgui.RadioButtonIntPtr("2", ui.actionCols, 2) then uch = true end
                    imgui.SameLine()
                    if imgui.RadioButtonIntPtr("3", ui.actionCols, 3) then uch = true end
                    if uch then
                        settings.uiAlpha, settings.hudAlpha = ui.uiAlpha[0], ui.hudAlpha[0]
                        settings.uiRounding, settings.uiScale = ui.uiRounding[0], ui.uiScale[0]
                        settings.uiBorder, settings.actionCols = ui.uiBorder[0], ui.actionCols[0]
                        applyTheme(); save()
                    end
                    imgui.EndChild()
                    imgui.EndTabItem()
                end
                imgui.EndTabBar()
            end
            imgui.EndTabItem()
        end

        -- ---------- 3. ТАЧ-ДОК, ТАРГЕТ И RP-ЧАТ ----------
        if imgui.BeginTabItem(ic("CROSSHAIRS") .. "Тач и Таргет") then
            local half = (imgui.GetContentRegionAvail().x - 8) / 2
            local ch = false
            imgui.BeginChild("##setaim", imgui.ImVec2(half, 0), true)
            imgui.TextColored(C_ACCENT_LT, ic("CROSSHAIRS") .. "Зажатие на игроке (Touch Target)")
            imgui.Separator()
            if imgui.Checkbox("Зажать пальцем на игрока (метка + кнопка)", ui.touchTarget) then ch = true end
            if imgui.SliderFloat("Время зажатия (сек)", ui.touchHoldSec, 0.30, 1.20) then ch = true end
            if imgui.Checkbox("Появляющаяся кнопка цели (Быстрое + Pie)", ui.targetFastPill) then ch = true end
            if imgui.Checkbox("Метка над выбранным игроком", ui.aimMarker) then ch = true end
            if imgui.SliderInt("Дистанция захвата (м)", ui.aimMaxDist, 5, 25) then ch = true end

            imgui.Separator()
            imgui.TextColored(C_ACCENT_LT, ic("BOLT") .. "Плавающий тач-док")
            if imgui.Checkbox("Показать минимальный тач-док (PH / Q / Pie)", ui.dockEnabled) then ch = true end
            if imgui.Checkbox("Кнопка Pie-меню на доке", ui.dockPieBtn) then ch = true end
            if imgui.Checkbox("Кнопка 10-55/10-66 на доке", ui.dockWizardBtn) then ch = true end
            if imgui.Checkbox("Закрепить док и кнопку цели", ui.dockLock) then ch = true end
            if imgui.Checkbox("Вертикальный док", ui.dockVertical) then ch = true end

            imgui.Separator()
            imgui.TextColored(C_ACCENT_LT, ic("SLIDERS") .. "Дополнительно")
            if imgui.Checkbox("Камерный авто-таргет (по центру экрана)", ui.aimMode) then ch = true end
            if imgui.Checkbox("Карточка камерного таргета сверху", ui.aimHud) then ch = true end
            if imgui.Checkbox("Перехват запросов розыска (/r)", ui.radioIntercept) then ch = true end
            if imgui.Checkbox("HUD-таймер метки /z (10 мин)", ui.zTimerHud) then ch = true end
            if imgui.Checkbox("Автовыбор ближайшего при открытии", ui.autoNearest) then ch = true end
            if imgui.Checkbox("Авто Sport режим (/style при посадке)", ui.autoSport) then ch = true end
            imgui.Separator()
            imgui.TextColored(C_ACCENT_LT, ic("LOCATION_DOT") .. "Авто-пробив /find (GPS)")
            if imgui.SliderInt("Интервал /find (сек)", ui.autoFindSec, 4, 20) then ch = true end
            if imgui.Checkbox("Пауза /find рядом (<35м)", ui.autoFindPauseNear) then ch = true end
            if imgui.Checkbox("Скрывать повторы /find в чате", ui.autoFindHideChat) then ch = true end
            imgui.EndChild()

            imgui.SameLine()
            imgui.BeginChild("##setfn", imgui.ImVec2(0, 0), true)
            imgui.TextColored(C_ACCENT_LT, ic("WALKIE_TALKIE") .. "Умный RP-чат (Auto-RP)")
            imgui.Separator()
            if imgui.Checkbox("Авто-формат IC и RP-команд", ui.rpChat) then ch = true end
            imgui.TextColored(C_DIM, "  Заглавная, точка / ?, /me, /do, /todo, /s, /r, /d")
            if imgui.Checkbox("Авто-маршрутизация символов", ui.rpChatAutoRoute) then ch = true end
            imgui.TextColored(C_DIM, "  ((текст -> /b  |  *текст -> /me  |  **текст -> /do")
            if imgui.Checkbox("Анти-МГ: OOC-слова сами в /b", ui.rpChatAntiMg) then ch = true end
            imgui.TextColored(C_DIM, "  админ, фрапс, форум, дс, жб, дм, пинг, афк...")
            if imgui.Checkbox("Убирать смайлы ) / ( из IC-чата", ui.rpChatStripSmiles) then ch = true end
            imgui.Separator()
            imgui.TextWrapped("Команды в чат: /pol — меню, /phdock — тач-док, /pfind [id] — авто /find, /phstop — стоп отыгровки, /ctime — часы + /time.\nЧтобы отправить фразу без автоформата, поставь «\\» в начале.")
            imgui.EndChild()

            if ch then
                settings.autoNearest = ui.autoNearest[0]
                settings.touchTarget = ui.touchTarget[0]
                settings.touchHoldSec = ui.touchHoldSec[0]
                settings.targetFastPill = ui.targetFastPill[0]
                settings.aimMode, settings.aimHud = ui.aimMode[0], ui.aimHud[0]
                settings.aimMarker, settings.aimMaxDist = ui.aimMarker[0], ui.aimMaxDist[0]
                settings.radioIntercept, settings.zTimerHud = ui.radioIntercept[0], ui.zTimerHud[0]
                settings.rpChat, settings.rpChatAutoRoute = ui.rpChat[0], ui.rpChatAutoRoute[0]
                settings.rpChatAntiMg, settings.rpChatStripSmiles = ui.rpChatAntiMg[0], ui.rpChatStripSmiles[0]
                settings.dockEnabled, settings.dockLock = ui.dockEnabled[0], ui.dockLock[0]
                settings.dockVertical, settings.dockWizardBtn = ui.dockVertical[0], ui.dockWizardBtn[0]
                settings.dockPieBtn = ui.dockPieBtn[0]
                settings.autoSport = ui.autoSport[0]
                settings.autoFindSec = ui.autoFindSec[0]
                settings.autoFindPauseNear = ui.autoFindPauseNear[0]
                settings.autoFindHideChat = ui.autoFindHideChat[0]
                save()
            end
            imgui.EndTabItem()
        end

        -- ---------- 4. СВОИ КНОПКИ НА ЭКРАНЕ ----------
        local sbFlags = 0
        if SMART.focusScreenBtnsTab then
            sbFlags = (imgui.TabItemFlags and imgui.TabItemFlags.SetSelected) or (imgui.lib and imgui.lib.ImGuiTabItemFlags_SetSelected) or 2
            SMART.focusScreenBtnsTab = false
        end
        if imgui.BeginTabItem(ic("BOLT") .. "Кнопки экрана", nil, sbFlags) then
            SMART.drawScreenBtnsSettings()
            imgui.EndTabItem()
        end

        -- ---------- 5. БЫСТРОЕ МЕНЮ И ИКОНКИ ----------
        local fmFlags = 0
        if SMART.focusMenuSetTab then
            fmFlags = (imgui.TabItemFlags and imgui.TabItemFlags.SetSelected) or (imgui.lib and imgui.lib.ImGuiTabItemFlags_SetSelected) or 2
            SMART.focusMenuSetTab = false
        end
        if imgui.BeginTabItem(ic("SLIDERS") .. "Быстрое меню", nil, fmFlags) then
            SMART.drawMenuSettings()
            imgui.EndTabItem()
        end
        imgui.EndTabBar()
    end
end

-- =====================================================================
-- ГЛАВНОЕ ОКНО (АДАПТИВНОЕ ПОД ЭКРАН СМАРТФОНА)
-- =====================================================================
local NAV_TABS = {
    { id = 1, icon = "BOLT",          label = "Действия" },
    { id = 2, icon = "GAVEL",         label = "Розыск (УК)" },
    { id = 3, icon = "CAR",           label = "Штрафы (ПДД)" },
    { id = 4, icon = "USERS",         label = "Рядом" },
    { id = 5, icon = "CLOCK",         label = "Патруль и /z" },
    { id = 6, icon = "WALKIE_TALKIE", label = "Рация и /d" },
    { id = 7, icon = "NOTE_STICKY",   label = "Справочник" },
    { id = 8, icon = "PEN_TO_SQUARE", label = "Редактор" },
    { id = 9, icon = "GEAR",          label = "Настройки" },
}

imgui.OnFrame(
    function() return menuOpen[0] end,
    function(player)
        player.HideCursor = false
        updateAnimatedAccent(os.clock())
        local sw, sh = getScreenResolution()
        local S = mobScale()
        local wFrac = math.max(55, math.min(98, settings.winW or 92)) / 100
        local hFrac = math.max(55, math.min(96, settings.winH or 88)) / 100
        local winW = math.floor(sw * wFrac)
        local winH_init = math.floor(sh * hFrac)
        local sizeCond = SMART.applyWinResize and imgui.Cond.Always or imgui.Cond.FirstUseEver
        SMART.applyWinResize = false

        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh / 2), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
        imgui.SetNextWindowSize(imgui.ImVec2(winW, winH_init), sizeCond)
        if imgui.SetNextWindowSizeConstraints then
            imgui.SetNextWindowSizeConstraints(
                imgui.ImVec2(math.floor(sw * 0.50), math.floor(sh * 0.50)),
                imgui.ImVec2(math.floor(sw * 0.99), math.floor(sh * 0.97))
            )
        end

        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(0, 0))
        local open = imgui.Begin("##PoliceHelperMain", menuOpen, imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.NoCollapse)
        imgui.PopStyleVar(1)

        if open then
            imgui.SetWindowFontScale(S)
            local winPos = imgui.GetWindowPos()
            local winSz  = imgui.GetWindowSize()
            local winH   = winSz.y
            local mainDl = imgui.GetWindowDrawList()

            -- Сохраняем новый размер, если пользователь потянул окно за правый нижний уголок
            if sw > 0 and sh > 0 then
                local curWp = math.max(55, math.min(98, math.floor(winSz.x / sw * 100 + 0.5)))
                local curHp = math.max(55, math.min(96, math.floor(winSz.y / sh * 100 + 0.5)))
                if math.abs(curWp - (settings.winW or 92)) >= 2 or math.abs(curHp - (settings.winH or 88)) >= 2 then
                    settings.winW, settings.winH = curWp, curHp
                    ui.winW[0], ui.winH[0] = curWp, curHp
                    SMART.pendingSizeSave = true
                elseif SMART.pendingSizeSave and (not imgui.IsMouseDown or not imgui.IsMouseDown(0)) then
                    SMART.pendingSizeSave = false
                    save()
                end
            end

            BG.draw(mainDl, winPos, winSz)
            if (settings.gradMode or 0) > 0 then
                drawGradientRect(mainDl, winPos, imgui.ImVec2(winPos.x + winSz.x, winPos.y + 3), false, 0.95)
            end

            -- НАТИВНАЯ ВЕРХНЯЯ ШАПКА ОКНА (перетаскивается пальцем)
            local hdrH = math.max(36, math.floor(38 * S))
            mainDl:AddRectFilled(winPos, imgui.ImVec2(winPos.x + winSz.x, winPos.y + hdrH), imgui.GetColorU32Vec4(C_BG_SIDEBAR), 0)
            mainDl:AddLine(imgui.ImVec2(winPos.x, winPos.y + hdrH), imgui.ImVec2(winPos.x + winSz.x, winPos.y + hdrH), imgui.GetColorU32Vec4(C_BORDER), 1.0)

            imgui.SetCursorPos(imgui.ImVec2(14, math.floor((hdrH - 16 * S) / 2)))
            imgui.TextColored(C_ACCENT_LT, ic("BADGE_SHERIFF"))
            imgui.SameLine(0, 4)
            imgui.TextColored(C_TEXT, "Luke's Helper")
            imgui.SameLine(0, 8)
            imgui.TextColored(C_DIM, "v" .. SMART.UPD.curVer .. "  •  " .. patrolUnitTag())

            local updAvail = (SMART.UPD.state == "available")
            local hBtnH = math.max(24, math.floor(26 * S))
            local updW  = updAvail and math.floor(118 * S) or math.floor(34 * S)
            local clsW  = math.floor(34 * S)
            imgui.SetCursorPos(imgui.ImVec2(math.max(180, winSz.x - updW - clsW - 18), math.floor((hdrH - hBtnH) / 2)))
            if updAvail then imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.14, 0.56, 0.34, 0.95)) end
            local updBtnLbl = updAvail
                and (ic("DOWNLOAD") .. "v" .. tostring(SMART.UPD.remoteVer) .. "##sbupd")
                or ((icOnly("ARROWS_ROTATE") ~= "" and icOnly("ARROWS_ROTATE") or "U") .. "##sbupd")
            if imgui.Button(updBtnLbl, imgui.ImVec2(updW, hBtnH)) and not SMART.UPD.busy then
                if updAvail then SMART.installUpdate() else SMART.checkUpdate() end
            end
            if updAvail then imgui.PopStyleColor(1) end
            imgui.SameLine(0, 6)
            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.42, 0.14, 0.16, 0.85))
            imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.70, 0.20, 0.24, 1.00))
            if imgui.Button((icOnly("XMARK") ~= "" and icOnly("XMARK") or "X") .. "##mcls", imgui.ImVec2(clsW, hBtnH)) then
                menuOpen[0] = false
            end
            imgui.PopStyleColor(2)

            local bodyH = math.max(120, winH - hdrH)
            imgui.SetCursorPos(imgui.ImVec2(0, hdrH))

            -- ЛЕВЫЙ ТАЧ-САЙДБАР (спокойный, компактный, под палец)
            local sideW = math.min(math.floor(winSz.x * 0.24), math.floor(176 * S))
            local navH  = math.max(32, math.floor(31 * S))
            imgui.PushStyleColor(imgui.Col.ChildBg, C_BG_SIDEBAR)
            imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(8, 8))
            imgui.BeginChild("##ph_sidebar", imgui.ImVec2(sideW, bodyH), true, imgui.WindowFlags.AlwaysUseWindowPadding)

            local dl = imgui.GetWindowDrawList()
            for _, t in ipairs(NAV_TABS) do
                local active = (activeTab == t.id)
                local pos = imgui.GetCursorScreenPos()
                if active then
                    imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(C_ACCENT.x * 0.30, C_ACCENT.y * 0.30, C_ACCENT.z * 0.30, 0.90))
                    imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(C_ACCENT.x * 0.42, C_ACCENT.y * 0.42, C_ACCENT.z * 0.42, 0.96))
                else
                    imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0, 0, 0, 0))
                    imgui.PushStyleColor(imgui.Col.ButtonHovered, C_BG_CARD_HV)
                end
                imgui.PushStyleVarVec2(imgui.StyleVar.ButtonTextAlign, imgui.ImVec2(0.06, 0.5))
                if imgui.Button(" " .. ic(t.icon) .. t.label .. "##nav" .. t.id, imgui.ImVec2(-1, navH)) then
                    activeTab = t.id
                end
                imgui.PopStyleVar(1)
                imgui.PopStyleColor(2)

                if active then
                    dl:AddRectFilled(imgui.ImVec2(pos.x, pos.y + 5), imgui.ImVec2(pos.x + 3.5, pos.y + navH - 5), imgui.GetColorU32Vec4(C_ACCENT), 2)
                end
            end

            imgui.Separator()
            if imgui.Button(ic("SLIDERS") .. "Кнопки экрана", imgui.ImVec2(-1, navH)) then
                activeTab = 9; SMART.focusScreenBtnsTab = true
            end
            if imgui.Button(ic("BOLT") .. "Быстрое меню", imgui.ImVec2(-1, navH)) then
                menuOpen[0] = false; quickOpen[0] = true
            end
            if imgui.Button(ic("CROSSHAIRS") .. "Pie-меню", imgui.ImVec2(-1, navH)) then
                menuOpen[0] = false; SMART.pieSubGrp = 0; SMART.pieOpen[0] = true
            end
            if busy then
                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.62, 0.16, 0.20, 0.96))
                if imgui.Button(ic("STOP") .. "СТОП RP", imgui.ImVec2(-1, navH)) then
                    cancelFlag = true
                end
                imgui.PopStyleColor(1)
            end

            imgui.EndChild()
            imgui.PopStyleVar(1)
            imgui.PopStyleColor(1)

            -- ПРАВАЯ РАБОЧАЯ ЗОНА
            imgui.SameLine(0, 0)
            local contentBg = ((settings.bgAnimMode or 0) > 0) and imgui.ImVec4(0, 0, 0, 0) or C_BG_MAIN
            imgui.PushStyleColor(imgui.Col.ChildBg, contentBg)
            imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(12, 10))
            imgui.BeginChild("##ph_content", imgui.ImVec2(0, bodyH), false, imgui.WindowFlags.AlwaysUseWindowPadding)

            drawTopTargetBar()
            imgui.Dummy(imgui.ImVec2(0, 4))

            if activeTab == 1 then drawActions()
            elseif activeTab == 2 then drawLaw("UK")
            elseif activeTab == 3 then drawLaw("PDD")
            elseif activeTab == 4 then drawNearby()
            elseif activeTab == 5 then drawPatrol()
            elseif activeTab == 6 then drawRadio()
            elseif activeTab == 7 then drawCheatsheetAndNotes()
            elseif activeTab == 8 then drawEditor()
            elseif activeTab == 9 then drawSettings()
            end

            imgui.EndChild()
            imgui.PopStyleVar(1)
            imgui.PopStyleColor(1)
        end
        imgui.End()
    end
)

-- =====================================================================
-- БЫСТРОЕ ТАЧ-МЕНЮ (КРУПНЫЕ КНОПКИ В 2 КОЛОНКИ ПОД ПАЛЕЦ)
-- =====================================================================
imgui.OnFrame(
    function() return quickOpen[0] end,
    function(player)
        player.HideCursor = false
        updateAnimatedAccent(os.clock())
        local st = getTargetStatus()
        local sw, sh = getScreenResolution()
        local S = mobScale()
        local qFrac = math.max(55, math.min(95, settings.quickSize or 80)) / 100
        local qw = math.floor(sw * qFrac)
        local qh = math.floor(sh * qFrac)
        local qCond = SMART.applyQuickResize and imgui.Cond.Always or imgui.Cond.FirstUseEver
        SMART.applyQuickResize = false

        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh / 2), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
        imgui.SetNextWindowSize(imgui.ImVec2(qw, qh), qCond)
        if imgui.SetNextWindowSizeConstraints then
            imgui.SetNextWindowSizeConstraints(
                imgui.ImVec2(math.floor(sw * 0.45), math.floor(sh * 0.45)),
                imgui.ImVec2(math.floor(sw * 0.96), math.floor(sh * 0.95))
            )
        end
        local qRnd = settings.uiRounding or 12
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, qRnd)
        imgui.PushStyleVarFloat(imgui.StyleVar.FrameRounding, math.max(0, qRnd - 3))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(14, 12))
        imgui.PushStyleColor(imgui.Col.Border, (st.status == "offline" or st.status == "swapped") and C_BAD or C_ACCENT)

        if imgui.Begin("##phquick", quickOpen, imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoTitleBar) then
            imgui.SetWindowFontScale(S)
            local qdl, qwp, qws = imgui.GetWindowDrawList(), imgui.GetWindowPos(), imgui.GetWindowSize()
            if (settings.gradMode or 0) > 0 then
                drawGradientRect(qdl, qwp, imgui.ImVec2(qwp.x + qws.x, qwp.y + 4), false, 0.95)
            end

            if st.canAct then
                imgui.TextColored(C_ACCENT_LT, ic("USER_POLICE") .. st.nick .. " [" .. st.id .. "]")
                imgui.SameLine()
                imgui.TextColored(st.status == "online" and C_OK or C_GOLD, "● " .. st.shortBadge)
            elseif st.status == "offline" then
                imgui.TextColored(C_BAD, "✕ ВЫШЕЛ: " .. (st.lockedNick ~= "" and (st.lockedNick .. " ") or "") .. "[" .. st.id .. "]")
            elseif st.status == "swapped" then
                imgui.TextColored(C_BAD, "⚠ ПОДМЕНА ID [" .. st.id .. "]!")
                imgui.SameLine()
                if imgui.SmallButton("Принять##qswap") then setTarget(st.id) end
            else
                imgui.TextColored(C_BAD, ic("CROSSHAIRS") .. "Нет цели — выбери рядом")
            end

            imgui.SameLine(imgui.GetWindowWidth() - math.floor(42 * S))
            if imgui.Button("X##qclose", imgui.ImVec2(math.floor(32 * S), math.floor(28 * S))) then
                quickOpen[0] = false
            end

            imgui.Separator()
            local listH = qws.y - math.floor(110 * S)
            imgui.PushStyleColor(imgui.Col.ChildBg, imgui.ImVec4(0, 0, 0, 0))
            imgui.PushStyleVarVec2(imgui.StyleVar.ButtonTextAlign, imgui.ImVec2(0.06, 0.5))
            imgui.BeginChild("##qlist", imgui.ImVec2(0, math.max(120, listH)), false)
            local btnW = (imgui.GetContentRegionAvail().x - 8) / 2
            local btnH = math.max(38, math.floor(36 * S))
            local qn = 0
            for i, a in ipairs(actions) do
                if a.fast then
                    qn = qn + 1
                    local needId = (a.args or ""):find("{id}", 1, true) ~= nil
                    local blocked = needId and not st.canAct
                    imgui.PushStyleColor(imgui.Col.Button, blocked and imgui.ImVec4(0.22, 0.23, 0.27, 0.55) or C_BTN)
                    if imgui.Button(" " .. SMART.actIconStr(a) .. a.desc .. "##q" .. i, imgui.ImVec2(btnW, btnH)) then
                        runFromMenu(a)
                        if not blocked then quickOpen[0] = false end
                    end
                    imgui.PopStyleColor(1)
                    if qn % 2 == 1 then imgui.SameLine() end
                end
            end
            imgui.EndChild()
            imgui.PopStyleVar(1)
            imgui.PopStyleColor(1)

            imgui.Separator()
            local bw = (imgui.GetContentRegionAvail().x - 16) / 3
            local fh = math.max(34, math.floor(32 * S))
            if imgui.Button(ic("GAVEL") .. "Розыск", imgui.ImVec2(bw, fh)) then
                quickOpen[0] = false; activeTab = 2; menuOpen[0] = true
            end
            imgui.SameLine()
            if imgui.Button(ic("CAR") .. "Штраф", imgui.ImVec2(bw, fh)) then
                quickOpen[0] = false; activeTab = 3; menuOpen[0] = true
            end
            imgui.SameLine()
            if imgui.Button(ic("USERS") .. "Ближ.", imgui.ImVec2(bw, fh)) then
                setTarget(nearestPlayer(15))
            end
        end
        imgui.End()
        imgui.PopStyleColor(1)
        imgui.PopStyleVar(3)
    end
)

-- =====================================================================
-- ПЛАВАЮЩИЙ ТАЧ-ДОК (СПОКОЙНАЯ МИНИМАЛИСТИЧНАЯ ПАНЕЛЬ)
-- =====================================================================
imgui.OnFrame(
    function()
        return isSampAvailable() and settings.dockEnabled
            and not menuOpen[0] and not quickOpen[0] and not SMART.pieOpen[0]
            and not sampIsChatInputActive() and not sampIsDialogActive()
    end,
    function(player)
        player.HideCursor = false
        player.LockPlayer = false
        updateAnimatedAccent(os.clock())
        local sw, sh = getScreenResolution()
        local S = mobScale()
        local bh = math.max(34, math.floor(33 * S))
        local bw = math.max(44, math.floor(42 * S))

        imgui.SetNextWindowPos(imgui.ImVec2(14, math.floor(sh * 0.34)), imgui.Cond.FirstUseEver)
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(14, settings.uiRounding or 10))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(6, 6))
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, settings.hudAlpha or 0.88))
        imgui.PushStyleColor(imgui.Col.Border, C_BORDER)

        local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.AlwaysAutoResize + imgui.WindowFlags.NoFocusOnAppearing
        if settings.dockLock then flags = flags + imgui.WindowFlags.NoMove end

        if imgui.Begin("##ph_mob_dock", nil, flags) then
            imgui.SetWindowFontScale(S * 0.90)

            local function sep()
                if not settings.dockVertical then imgui.SameLine(0, 5) end
            end

            -- 1. Главное меню
            if imgui.Button("LH##dk_m", imgui.ImVec2(bw, bh)) then
                openMenu()
            end

            -- 2. Быстрое тач-меню
            sep()
            if imgui.Button((icOnly("BOLT") ~= "" and icOnly("BOLT") or "Q") .. "##dk_q", imgui.ImVec2(bw, bh)) then
                if not getTargetStatus().canAct then
                    if aimState.id >= 0 and (os.clock() - aimState.lastTime) <= settings.aimHoldSec and sampIsPlayerConnected(aimState.id) then
                        setTarget(aimState.id)
                    elseif settings.autoNearest then
                        setTarget(nearestPlayer(10))
                    end
                end
                quickOpen[0] = true
            end

            -- 3. Pie-меню (работает в 1 тап на Android!)
            if settings.dockPieBtn ~= false then
                sep()
                if imgui.Button((icOnly("CROSSHAIRS") ~= "" and icOnly("CROSSHAIRS") or "Pie") .. "##dk_pie", imgui.ImVec2(bw, bh)) then
                    if not getTargetStatus().canAct and settings.autoNearest then
                        setTarget(nearestPlayer(10))
                    end
                    SMART.pieSubGrp = 0
                    SMART.pieOpen[0] = true
                end
            end

            -- 4. Опциональная кнопка 10-55 / 10-66
            if settings.dockWizardBtn then
                sep()
                local is66 = (SMART.wizardMode == 2)
                local tbl = is66 and SMART.STEPS_1066 or SMART.STEPS_1055
                local cur = is66 and (SMART.step1066 or 0) or (SMART.step1055 or 0)
                local nxt = math.min(#tbl, cur + 1)
                local wLbl = (is66 and "66" or "55") .. (cur > 0 and (" " .. cur .. "/" .. #tbl) or "")
                imgui.PushStyleColor(imgui.Col.Button, is66 and imgui.ImVec4(0.62, 0.22, 0.22, 0.92) or C_BTN)
                if imgui.Button(wLbl .. "##dk_w", imgui.ImVec2(math.floor(bw * 1.25), bh)) then
                    if is66 then SMART.runStep1066(nxt) else SMART.runStep1055(nxt) end
                end
                imgui.PopStyleColor(1)
            end

            -- 5. В погоне: 1-тап 10-20 в /r
            if SMART.pursuit.active then
                sep()
                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.66, 0.22, 0.16, 0.95))
                if imgui.Button("10-20##dk_p", imgui.ImVec2(math.floor(bw * 1.25), bh)) then
                    SMART.sendPursuit1020()
                end
                imgui.PopStyleColor(1)
            end

            -- 6. Активный Авто /find: 1-тап остановить
            if SMART.autoFind.active then
                sep()
                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.68, 0.34, 0.12, 0.95))
                if imgui.Button("GPS X##dk_af", imgui.ImVec2(math.floor(bw * 1.25), bh)) then
                    SMART.stopAutoFind()
                end
                imgui.PopStyleColor(1)
            end

            -- 7. Перехваченный запрос розыска
            if radioReq and (os.clock() - radioReq.t) <= 30 then
                sep()
                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.76, 0.52, 0.12, 0.96))
                if imgui.Button("+SU##dk_su", imgui.ImVec2(math.floor(bw * 1.1), bh)) then
                    local req = radioReq
                    if not sampIsPlayerConnected(req.id) then
                        notify("Цель вышла из игры!", "ID [" .. req.id .. "] оффнулся", "alert", 4.0)
                    else
                        radioReq = nil
                        local a = findAction("su")
                        if a then
                            runText("/r 10-4, объявляю в розыск по запросу!\n" .. a.text, {
                                id = tostring(req.id), number = tostring(req.lvl), arg = req.reason, _expectedNick = playerName(req.id)
                            })
                        end
                    end
                end
                imgui.PopStyleColor(1)
            end

            -- 8. Во время отыгровки: 1-тап СТОП
            if busy then
                sep()
                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.72, 0.16, 0.20, 0.98))
                if imgui.Button("СТОП##dk_s", imgui.ImVec2(math.floor(bw * 1.25), bh)) then
                    cancelFlag = true
                end
                imgui.PopStyleColor(1)
            end
        end
        imgui.End()
        imgui.PopStyleColor(2)
        imgui.PopStyleVar(2)
    end
)

-- =====================================================================
-- СВОИ ЭКРАННЫЕ КНОПКИ ПОЛЬЗОВАТЕЛЯ + РЕЖИМ ПЕРЕТАСКИВАНИЯ ПАЛЬЦЕМ
-- =====================================================================
imgui.OnFrame(
    function()
        if not isSampAvailable() or sampIsChatInputActive() or sampIsDialogActive() then return false end
        if menuOpen[0] or quickOpen[0] or SMART.pieOpen[0] then return false end
        return SMART.editScreenBtns or (settings.screenBtnsEnabled ~= false and #SMART.screenBtns > 0)
    end,
    function(player)
        player.HideCursor = false
        player.LockPlayer = false
        local sw, sh = getScreenResolution()
        local S = mobScale()

        -- Плашка режима расстановки кнопок сверху экрана
        if SMART.editScreenBtns then
            imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, math.floor(14 * S)), imgui.Cond.Always, imgui.ImVec2(0.5, 0.0))
            imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, 10)
            imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(12, 8))
            imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(0.08, 0.10, 0.14, 0.95))
            imgui.PushStyleColor(imgui.Col.Border, C_ACCENT)
            local bflags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoMove + imgui.WindowFlags.AlwaysAutoResize
            if imgui.Begin("##ph_sb_editbar", nil, bflags) then
                imgui.SetWindowFontScale(S * 0.90)
                imgui.TextColored(C_TEXT, "Перетащи кнопки пальцем в нужное место")
                imgui.SameLine(0, 10)
                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.16, 0.58, 0.36, 0.96))
                if imgui.Button(ic("CHECK") .. "Готово##sbdone", imgui.ImVec2(math.floor(96 * S), math.floor(30 * S))) then
                    SMART.editScreenBtns = false
                    save()
                    notify("Кнопки экрана", "Позиции кнопок сохранены", "ok", 2.5)
                end
                imgui.PopStyleColor(1)
                imgui.SameLine(0, 6)
                if imgui.Button("Настройки##sbcfg", imgui.ImVec2(math.floor(96 * S), math.floor(30 * S))) then
                    SMART.editScreenBtns = false
                    activeTab = 9; SMART.focusScreenBtnsTab = true; menuOpen[0] = true
                end
            end
            imgui.End()
            imgui.PopStyleColor(2); imgui.PopStyleVar(2)
        end

        for bi, b in ipairs(SMART.screenBtns) do
            if b.enabled or SMART.editScreenBtns then
                local bw = math.max(50, math.floor((b.w or 96) * S))
                local bh = math.max(30, math.floor((b.h or 44) * S))
                local px = math.floor(math.max(0.01, math.min(0.95, b.x or 0.84)) * sw)
                local py = math.floor(math.max(0.02, math.min(0.92, b.y or 0.40)) * sh)
                local cond = SMART.sbNeedResetPos[b.id] and imgui.Cond.Always or imgui.Cond.FirstUseEver
                SMART.sbNeedResetPos[b.id] = nil

                imgui.SetNextWindowPos(imgui.ImVec2(px, py), cond)
                imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(12, settings.uiRounding or 10))
                imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(3, 3))
                local al = clamp01(b.alpha or 0.88)
                imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, al))
                imgui.PushStyleColor(imgui.Col.Border, SMART.editScreenBtns and C_ACCENT or C_BORDER)

                local wflags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.AlwaysAutoResize + imgui.WindowFlags.NoFocusOnAppearing
                if not SMART.editScreenBtns then wflags = wflags + imgui.WindowFlags.NoMove end

                if imgui.Begin("##ph_sbtn_" .. tostring(b.id or bi), nil, wflags) then
                    imgui.SetWindowFontScale(S * 0.88)
                    local lbl = SMART.iconPrefix(b.icon) .. (b.label or b.cmd or "?")
                    if SMART.editScreenBtns then
                        imgui.Button(lbl .. "##sbm_" .. bi, imgui.ImVec2(bw, bh))
                        local wp = imgui.GetWindowPos()
                        if sw > 0 and sh > 0 then
                            local nx = math.max(0.01, math.min(0.96, wp.x / sw))
                            local ny = math.max(0.02, math.min(0.94, wp.y / sh))
                            if math.abs(nx - (b.x or 0)) > 0.004 or math.abs(ny - (b.y or 0)) > 0.004 then
                                b.x, b.y = nx, ny
                            end
                        end
                    else
                        if imgui.Button(lbl .. "##sba_" .. bi, imgui.ImVec2(bw, bh)) then
                            local act = findAction(b.cmd)
                            if act then
                                if (act.args or ""):find("{id}", 1, true) and not getTargetStatus().canAct and settings.autoNearest then
                                    setTarget(nearestPlayer(10))
                                end
                                runFromMenu(act)
                            else
                                notify("Кнопка экрана", "Команда /" .. tostring(b.cmd) .. " не найдена", "warn", 3.0)
                            end
                        end
                    end
                end
                imgui.End()
                imgui.PopStyleColor(2); imgui.PopStyleVar(2)
            end
        end
    end
)

-- =====================================================================
-- КОНТЕКСТНАЯ ПЛАВАЮЩАЯ КНОПКА ВЫБРАННОЙ ЦЕЛИ (БЫСТРОЕ МЕНЮ + PIE)
-- =====================================================================
imgui.OnFrame(
    function()
        if not isSampAvailable() or not settings.targetFastPill then return false end
        if menuOpen[0] or quickOpen[0] or SMART.pieOpen[0] or SMART.editScreenBtns then return false end
        if sampIsChatInputActive() or sampIsDialogActive() then return false end
        local st = getTargetStatus()
        return st.id ~= nil and st.id >= 0
    end,
    function(player)
        player.HideCursor = false
        player.LockPlayer = false
        local st = getTargetStatus()
        local sw, sh = getScreenResolution()
        local S = mobScale()
        local bh = math.max(34, math.floor(34 * S))

        local px = math.floor(math.max(0.02, math.min(0.88, settings.targetPillX or 0.72)) * sw)
        local py = math.floor(math.max(0.04, math.min(0.90, settings.targetPillY or 0.72)) * sh)
        local cond = SMART.pillNeedResetPos and imgui.Cond.Always or imgui.Cond.FirstUseEver
        SMART.pillNeedResetPos = false

        local dotCol = (st.status == "online" and C_OK) or (st.status == "online_far" and C_GOLD) or C_BAD
        imgui.SetNextWindowPos(imgui.ImVec2(px, py), cond)
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(14, settings.uiRounding or 10))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(6, 6))
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, 0.92))
        imgui.PushStyleColor(imgui.Col.Border, (st.status == "offline" or st.status == "swapped") and C_BAD or C_BORDER)

        local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.AlwaysAutoResize + imgui.WindowFlags.NoFocusOnAppearing
        if settings.dockLock then flags = flags + imgui.WindowFlags.NoMove end

        if imgui.Begin("##ph_mob_tgtpill", nil, flags) then
            imgui.SetWindowFontScale(S * 0.88)
            local shortNick = (st.nick ~= "" and st.nick or (st.lockedNick ~= "" and st.lockedNick or "ID"))
            if #shortNick > 13 then shortNick = shortNick:sub(1, 12) .. ".." end
            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(dotCol.x * 0.28, dotCol.y * 0.28, dotCol.z * 0.28, 0.92))
            if imgui.Button(ic("BOLT") .. shortNick .. " [" .. st.id .. "]##tp_fast", imgui.ImVec2(0, bh)) then
                quickOpen[0] = true
            end
            imgui.PopStyleColor(1)
            imgui.SameLine(0, 5)
            if imgui.Button((icOnly("CROSSHAIRS") ~= "" and icOnly("CROSSHAIRS") or "Pie") .. "##tp_pie", imgui.ImVec2(math.floor(38 * S), bh)) then
                SMART.pieSubGrp = 0
                SMART.pieOpen[0] = true
            end
            imgui.SameLine(0, 5)
            if imgui.Button((icOnly("XMARK") ~= "" and icOnly("XMARK") or "X") .. "##tp_clr", imgui.ImVec2(math.floor(32 * S), bh)) then
                setTarget(-1)
            end
            local wp = imgui.GetWindowPos()
            if sw > 0 and sh > 0 and not settings.dockLock then
                local nx, ny = wp.x / sw, wp.y / sh
                if math.abs(nx - (settings.targetPillX or 0.72)) > 0.015 or math.abs(ny - (settings.targetPillY or 0.72)) > 0.015 then
                    settings.targetPillX, settings.targetPillY = nx, ny
                end
            end
        end
        imgui.End()
        imgui.PopStyleColor(2); imgui.PopStyleVar(2)
    end
)

-- =====================================================================
-- ЗАЖАТИЕ ПАЛЬЦЕМ НА ИГРОКЕ (0.5 СЕК) -> МЕТКА + КНОПКА БЫСТРОГО МЕНЮ
-- =====================================================================
imgui.OnFrame(
    function()
        if not isSampAvailable() or not settings.touchTarget then return false end
        if menuOpen[0] or quickOpen[0] or SMART.pieOpen[0] or SMART.editScreenBtns then
            SMART.touchHold.active = false
            return false
        end
        if sampIsChatInputActive() or sampIsDialogActive() then
            SMART.touchHold.active = false
            return false
        end
        return true
    end,
    function(player)
        player.HideCursor = true
        player.LockPlayer = false
        local io = imgui.GetIO()
        if not io then return end
        local down = io.MouseDown and io.MouseDown[0]
        local mx = io.MousePos and io.MousePos.x or -1
        local my = io.MousePos and io.MousePos.y or -1
        local th = SMART.touchHold
        local now = os.clock()
        local S = mobScale()
        local holdNeed = math.max(0.25, math.min(1.50, settings.touchHoldSec or 0.50))

        if down and not io.WantCaptureMouse and mx > 0 and my > 0 then
            if not th.active then
                local pid = SMART.findTouchedPlayer(mx, my, math.max(66, math.floor(78 * S)))
                if pid >= 0 then
                    th.active = true
                    th.pid = pid
                    th.startX, th.startY = mx, my
                    th.curX, th.curY = mx, my
                    th.startT = now
                    th.triggered = false
                end
            else
                th.curX, th.curY = mx, my
                local drift = math.sqrt((mx - th.startX)^2 + (my - th.startY)^2)
                if drift > math.max(46, 54 * S) then
                    th.active = false
                elseif not th.triggered then
                    local elapsed = now - th.startT
                    local frac = math.min(1.0, elapsed / holdNeed)
                    if elapsed >= 0.12 then
                        local dl = imgui.GetBackgroundDrawList and imgui.GetBackgroundDrawList() or nil
                        if dl then
                            local rad = math.max(24, math.floor(28 * S))
                            local c = imgui.ImVec2(th.curX, th.curY)
                            dl:AddCircleFilled(c, rad + 4, colU32(0.06, 0.07, 0.09, 0.72), 28)
                            dl:AddCircle(c, rad, colU32(1, 1, 1, 0.18), 28, 2.5)
                            local segs = math.max(2, math.floor(28 * frac))
                            local colA = imgui.GetColorU32Vec4(C_ACCENT_LT)
                            for si = 0, segs - 1 do
                                local a1 = -math.pi / 2 + (si / 28) * math.pi * 2
                                local a2 = -math.pi / 2 + ((si + 1) / 28) * math.pi * 2
                                dl:AddLine(
                                    imgui.ImVec2(c.x + math.cos(a1) * rad, c.y + math.sin(a1) * rad),
                                    imgui.ImVec2(c.x + math.cos(a2) * rad, c.y + math.sin(a2) * rad),
                                    colA, 3.2
                                )
                            end
                            local nm = playerName(th.pid) .. " [" .. th.pid .. "]"
                            local tw = imgui.CalcTextSize(nm).x
                            dl:AddRectFilled(imgui.ImVec2(c.x - tw / 2 - 8, c.y - rad - 28), imgui.ImVec2(c.x + tw / 2 + 8, c.y - rad - 6), colU32(0.06, 0.07, 0.09, 0.88), 6)
                            dl:AddText(imgui.ImVec2(c.x - tw / 2, c.y - rad - 24), imgui.GetColorU32Vec4(C_TEXT), nm)
                        end
                    end
                    if frac >= 1.0 then
                        th.triggered = true
                        setTarget(th.pid)
                        notify("Цель выбрана", playerName(th.pid) .. " [" .. th.pid .. "] — кнопка быстрого меню на экране", "ok", 2.5)
                    end
                end
            end
        else
            th.active = false
            th.triggered = false
        end
    end
)

-- =====================================================================
-- НАТИВНОЕ ТАЧ PIE-МЕНЮ (РАБОТАЕТ В 1 ТАП НА ANDROID!)
-- =====================================================================
imgui.OnFrame(
    function()
        return isSampAvailable() and SMART.pieOpen[0]
            and not menuOpen[0] and not quickOpen[0]
            and not sampIsChatInputActive() and not sampIsDialogActive()
    end,
    function(player)
        player.HideCursor = false
        player.LockPlayer = false
        local sw, sh = getScreenResolution()
        local S = mobScale()
        if #SMART.pieConfig == 0 then SMART.resetMobilePieDefaults() end

        imgui.SetNextWindowPos(imgui.ImVec2(0, 0), imgui.Cond.Always)
        imgui.SetNextWindowSize(imgui.ImVec2(sw, sh), imgui.Cond.Always)
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(0.02, 0.03, 0.05, 0.42))
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowBorderSize, 0)
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(0, 0))
        local pflags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoSavedSettings

        if imgui.Begin("##ph_mob_pie", SMART.pieOpen, pflags) then
            imgui.SetWindowFontScale(S * 0.96)
            local dl = imgui.GetWindowDrawList()
            local cx, cy = sw / 2, sh / 2
            local outerR = math.min(math.floor(math.min(sw, sh) * 0.36), math.floor(195 * S))
            local innerR = math.max(44, math.floor(outerR * 0.34))
            local btnR   = math.floor((innerR + outerR) * 0.54)

            -- Внешнее спокойное кольцо
            dl:AddCircleFilled(imgui.ImVec2(cx, cy), outerR + 6, colU32(settings.bgR, settings.bgG, settings.bgB, 0.92), 48)
            dl:AddCircle(imgui.ImVec2(cx, cy), outerR + 6, imgui.GetColorU32Vec4(C_BORDER), 48, 1.5)
            dl:AddCircleFilled(imgui.ImVec2(cx, cy), innerR, colU32(settings.bgR + 0.03, settings.bgG + 0.035, settings.bgB + 0.045, 0.98), 36)
            dl:AddCircle(imgui.ImVec2(cx, cy), innerR, imgui.GetColorU32Vec4(C_ACCENT), 36, 1.5)

            local entries = {}
            if SMART.pieSubGrp == 0 then
                for gi, g in ipairs(SMART.pieConfig) do
                    entries[#entries + 1] = { label = SMART.iconPrefix(g.icon) .. (g.name or ("Группа " .. gi)), kind = "grp", gi = gi }
                end
                entries[#entries + 1] = { label = ic("GEAR") .. "Меню", kind = "main" }
            else
                local grp = SMART.pieConfig[SMART.pieSubGrp]
                if grp and grp.items then
                    for _, it in ipairs(grp.items) do
                        local a = (it.kind ~= "builtin" and it.cmd) and findAction(it.cmd) or nil
                        local icName = (it.icon ~= nil) and it.icon or (a and SMART.getActionIcon(a) or "")
                        entries[#entries + 1] = { label = SMART.iconPrefix(icName) .. (it.label or (a and a.desc) or "?"), kind = "item", item = it }
                    end
                end
            end

            local cnt = math.max(1, #entries)
            local step = (math.pi * 2) / cnt
            local bw = math.max(82, math.floor(104 * S))
            local bh = math.max(36, math.floor(38 * S))

            for i = 1, cnt do
                local angLine = -math.pi / 2 + (i - 1) * step
                dl:AddLine(
                    imgui.ImVec2(cx + math.cos(angLine) * innerR, cy + math.sin(angLine) * innerR),
                    imgui.ImVec2(cx + math.cos(angLine) * outerR, cy + math.sin(angLine) * outerR),
                    imgui.GetColorU32Vec4(C_BORDER), 1.0
                )
                local angMid = angLine + step / 2
                local bx = cx + math.cos(angMid) * btnR - bw / 2
                local by = cy + math.sin(angMid) * btnR - bh / 2
                imgui.SetCursorScreenPos(imgui.ImVec2(bx, by))
                imgui.PushStyleColor(imgui.Col.Button, C_BG_CARD)
                imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(C_ACCENT.x * 0.55, C_ACCENT.y * 0.55, C_ACCENT.z * 0.55, 0.96))
                if imgui.Button(entries[i].label .. "##mpie_" .. i, imgui.ImVec2(bw, bh)) then
                    local e = entries[i]
                    if e.kind == "grp" then
                        SMART.pieSubGrp = e.gi
                    elseif e.kind == "main" then
                        SMART.pieOpen[0] = false; SMART.pieSubGrp = 0; menuOpen[0] = true
                    elseif e.kind == "item" then
                        SMART.pieOpen[0] = false; SMART.pieSubGrp = 0
                        SMART.runMobilePieItem(e.item)
                    end
                end
                imgui.PopStyleColor(2)
            end

            -- Центральная кнопка: Назад (в подменю) или Закрыть
            local cw = math.max(64, math.floor(innerR * 1.45))
            local ch = math.max(34, math.floor(36 * S))
            imgui.SetCursorScreenPos(imgui.ImVec2(cx - cw / 2, cy - ch / 2))
            imgui.PushStyleColor(imgui.Col.Button, SMART.pieSubGrp > 0 and C_BTN or imgui.ImVec4(0.45, 0.16, 0.18, 0.90))
            if imgui.Button((SMART.pieSubGrp > 0 and "Назад" or "Закрыть") .. "##mpie_c", imgui.ImVec2(cw, ch)) then
                if SMART.pieSubGrp > 0 then SMART.pieSubGrp = 0 else SMART.pieOpen[0] = false end
            end
            imgui.PopStyleColor(1)

            -- Подпись цели сверху колеса
            local st = getTargetStatus()
            local tLine = st.canAct and ("Цель: " .. st.nick .. " [" .. st.id .. "]") or "Цель не выбрана"
            local tw = imgui.CalcTextSize(tLine).x
            dl:AddRectFilled(imgui.ImVec2(cx - tw / 2 - 12, cy - outerR - 38), imgui.ImVec2(cx + tw / 2 + 12, cy - outerR - 12), colU32(settings.bgR, settings.bgG, settings.bgB, 0.92), 8)
            dl:AddText(imgui.ImVec2(cx - tw / 2, cy - outerR - 33), imgui.GetColorU32Vec4(st.canAct and C_TEXT or C_DIM), tLine)

            -- Тап за пределами колеса закрывает Pie-меню
            local io = imgui.GetIO()
            if io and imgui.IsMouseClicked(0) and not imgui.IsAnyItemHovered() then
                local dx = (io.MousePos.x or 0) - cx
                local dy = (io.MousePos.y or 0) - cy
                if math.sqrt(dx * dx + dy * dy) > (outerR + 12) then
                    SMART.pieOpen[0] = false
                    SMART.pieSubGrp = 0
                end
            end
        end
        imgui.End()
        imgui.PopStyleVar(2)
        imgui.PopStyleColor(1)
    end
)

-- =====================================================================
-- ОВЕРЛЕИ: TARGET HUD (КАМЕРА), МЕТКА, ПАТРУЛЬ + /z HUD, ПРОГРЕСС RP, ТОСТЫ
-- =====================================================================
imgui.OnFrame(
    function()
        if not isSampAvailable() then return false end
        local now = os.clock()
        local dt = math.min(math.max(now - aimState.lastFrame, 0.001), 0.1)
        aimState.lastFrame = now
        local show = settings.aimMode and settings.aimHud
            and aimState.active and aimState.id >= 0
            and not menuOpen[0] and not quickOpen[0]
            and not sampIsChatInputActive() and not sampIsDialogActive()
        local targetAlpha = show and 1.0 or 0.0
        aimState.alpha = aimState.alpha + (targetAlpha - aimState.alpha) * math.min(1.0, dt * (show and 14 or 12))
        if aimState.alpha < 0.02 and not show then aimState.alpha = 0.0 return false end
        return true
    end,
    function(player)
        player.HideCursor = false; player.LockPlayer = false
        local info = playerInfo(aimState.id)
        if not info then return end
        local sw, sh = getScreenResolution()
        local S = mobScale()
        local cardW = math.min(math.floor(sw * 0.72), math.floor(330 * S))
        local posY = (settings.aimHudPos == 2) and math.floor(18 * S) or (sh - math.floor(135 * S))

        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, posY), imgui.Cond.Always, imgui.ImVec2(0.5, 0.0))
        imgui.SetNextWindowSize(imgui.ImVec2(cardW, 0), imgui.Cond.Always)
        imgui.PushStyleVarFloat(imgui.StyleVar.Alpha, aimState.alpha)
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(14, settings.uiRounding or 11))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(12, 8))
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, settings.hudAlpha or 0.90))
        imgui.PushStyleColor(imgui.Col.Border, C_ACCENT)

        local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoMove
            + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.AlwaysAutoResize
        if imgui.Begin("##ph_aimhud", nil, flags) then
            imgui.SetWindowFontScale(S * 0.92)
            local dl, wp = imgui.GetWindowDrawList(), imgui.GetWindowPos()
            drawGradientRect(dl, imgui.ImVec2(wp.x + 2, wp.y + 6), imgui.ImVec2(wp.x + 5, wp.y + imgui.GetWindowHeight() - 6), true, 1.0)

            imgui.TextColored(C_ACCENT_LT, ic("CROSSHAIRS") .. info.nick .. " [" .. info.id .. "]")
            imgui.SameLine()
            imgui.TextColored(C_GOLD, info.dist and string.format("%.0f м", info.dist) or "?")

            local aimDos = SMART.get(info.nick)
            if aimDos and (aimDos.count or 0) > 0 then
                imgui.TextColored(C_WARN, string.format("%sMDT: Рецидивист (%d)", ic("GAVEL"), aimDos.count))
            end

            if targetId[0] ~= info.id then
                if imgui.SmallButton("Закрепить цель##m_lck") then
                    setTarget(info.id)
                    notify("Цель закреплена", info.nick .. " [" .. info.id .. "]", "ok", 2.0)
                end
            else
                imgui.TextColored(C_OK, "● Цель закреплена")
            end
        end
        imgui.End()
        imgui.PopStyleColor(2)
        imgui.PopStyleVar(3)
    end
)

-- Визуальная метка на таргет-игроке (честная дистанция + прямая видимость)
local markerSx, markerSy = nil, nil
imgui.OnFrame(
    function()
        markerSx, markerSy = nil, nil
        if not isSampAvailable() or not settings.aimMarker then return false end
        if menuOpen[0] or quickOpen[0] or sampIsChatInputActive() or sampIsDialogActive() then return false end
        local st = getTargetStatus()
        if st.status ~= "online" then return false end
        local id = st.id
        local ok, ped = sampGetCharHandleBySampPlayerId(id)
        if not ok or not ped or not doesCharExist(ped) then return false end
        local px, py, pz = getCharCoordinates(PLAYER_PED)
        local tx, ty, tz = getCharCoordinates(ped)
        if getDistanceBetweenCoords3d(px, py, pz, tx, ty, tz) > (settings.aimMaxDist or 18) then return false end
        local camOk, camX, camY, camZ = pcall(getActiveCameraCoordinates)
        if not camOk then camX, camY, camZ = px, py, pz + 0.8 end
        local losOk, clear = pcall(isLineOfSightClear, camX, camY, camZ, tx, ty, tz + 0.7, true, false, false, true, false)
        if not (losOk and clear) then return false end
        local osOk, onScr = pcall(isPointOnScreen, tx, ty, tz + 1.1, 0.5)
        if not (osOk and onScr) then return false end
        local cOk, sx, sy = pcall(convert3DCoordsToScreen, tx, ty, tz + 1.1)
        if not cOk then return false end
        markerSx, markerSy = sx, sy
        return markerSx ~= nil and markerSy ~= nil
    end,
    function(player)
        player.HideCursor = true; player.LockPlayer = false
        local id = targetId[0]
        imgui.SetNextWindowPos(imgui.ImVec2(markerSx, markerSy - 16), imgui.Cond.Always, imgui.ImVec2(0.5, 1.0))
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(12, settings.uiRounding or 8))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(8, 4))
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, settings.hudAlpha or 0.86))
        imgui.PushStyleColor(imgui.Col.Border, C_ACCENT)
        local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoInputs
            + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.AlwaysAutoResize
        if imgui.Begin("##ph_marker", nil, flags) then
            imgui.SetWindowFontScale(mobScale() * 0.86)
            local mdl, mwp = imgui.GetWindowDrawList(), imgui.GetWindowPos()
            mdl:AddRectFilled(imgui.ImVec2(mwp.x + 1, mwp.y + 4), imgui.ImVec2(mwp.x + 4, mwp.y + imgui.GetWindowHeight() - 4), imgui.GetColorU32Vec4(C_ACCENT), 2)
            imgui.SetCursorPosX(imgui.GetCursorPosX() + 4)
            imgui.TextColored(C_TEXT, ic("CROSSHAIRS") .. playerName(id) .. " [" .. id .. "]")
        end
        imgui.End()
        imgui.PopStyleColor(2); imgui.PopStyleVar(2)
    end
)

-- Мини-HUD патруля + активные таймеры /z
imgui.OnFrame(
    function()
        if not isSampAvailable() or sampIsDialogActive() then return false end
        return settings.patrolHud or SMART.autoFind.active or (settings.zTimerHud and #zTimers > 0)
    end,
    function(player)
        local canDrag = menuOpen[0] or not settings.dockLock
        player.HideCursor = not menuOpen[0]
        player.LockPlayer = false

        local sw, sh = getScreenResolution()
        imgui.SetNextWindowPos(imgui.ImVec2(sw - math.floor(260 * mobScale()), math.floor(sh * 0.35)), imgui.Cond.FirstUseEver)
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(14, settings.uiRounding or 10))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(10, 8))
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, settings.hudAlpha or 0.86))
        imgui.PushStyleColor(imgui.Col.Border, C_BORDER)

        local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.AlwaysAutoResize + imgui.WindowFlags.NoFocusOnAppearing
        if not canDrag then flags = flags + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoInputs end

        if imgui.Begin("##ph_patrolhud", nil, flags) then
            imgui.SetWindowFontScale(mobScale() * 0.88)
            if settings.patrolHud then
                imgui.TextColored(C_GOLD, ic("BADGE_SHERIFF") .. patrolUnitTag())
                imgui.SameLine()
                imgui.TextColored(statusColor(settings.patrolStatus), "[" .. settings.patrolStatus .. "]")
                imgui.SameLine()
                imgui.TextColored(C_TEXT, formatTime(patrol.elapsed))
                if settings.patrolHudPartner and settings.patrolPartner and #settings.patrolPartner > 0 then
                    imgui.TextColored(C_DIM, ic("USERS") .. settings.patrolPartner)
                end
                if settings.patrolHudZone then
                    imgui.TextColored(C_DIM, currentZone())
                end
                if settings.patrolHudStats then
                    imgui.TextColored(C_ACCENT_LT, string.format("Задерж: %d | Арест: %d | Штраф: %d", patrol.cuffs, patrol.arrests, patrol.tickets))
                end
                if settings.patrolHudTarget then
                    local st = getTargetStatus()
                    imgui.Separator()
                    if st.status == "none" then
                        imgui.TextColored(C_DIM, ic("CROSSHAIRS") .. "Цель: не выбрана")
                    elseif st.status == "offline" then
                        local who = (st.nick ~= "") and (st.nick .. " [" .. st.id .. "]") or ("ID [" .. st.id .. "]")
                        imgui.TextColored(C_BAD, ic("CROSSHAIRS") .. who .. " • ВЫШЕЛ!")
                    elseif st.status == "swapped" then
                        imgui.TextColored(C_BAD, ic("CROSSHAIRS") .. "ID [" .. st.id .. "] • ЗАНЯЛ ДРУГОЙ!")
                    else
                        local info = st.info
                        local near = info and info.inStream and (info.dist or 999) <= math.max(25, (settings.aimMaxDist or 20) + 10)
                        imgui.TextColored(C_TEXT, ic("CROSSHAIRS") .. st.nick .. " [" .. st.id .. "]")
                        imgui.SameLine()
                        if near then
                            imgui.TextColored(C_OK, string.format("• %.0fм", info.dist or 0))
                        else
                            imgui.TextColored(C_WARN, "• ДАЛЕКО")
                        end
                        local dos = SMART.get(st.nick)
                        if dos and (dos.count or 0) > 0 then
                            imgui.SameLine()
                            imgui.TextColored(C_GOLD, string.format("[MDT:%d]", dos.count))
                        end
                        if info then
                            if near then
                                local stTxt = info.inCar and "Авто" or "Пешком"
                                imgui.TextColored(C_DIM, string.format("LVL: %d | HP: %.0f | AP: %.0f | %s", info.score or 0, info.hp or 0, info.ap or 0, stTxt))
                            else
                                imgui.TextColored(C_DIM, string.format("LVL: %d | Пинг: %d", info.score or 0, info.ping or 0))
                            end
                        end
                    end
                end
            end
            if SMART.autoFind.active then
                if settings.patrolHud then imgui.Separator() end
                local af = SMART.autoFind
                local rem = math.max(0, math.ceil(af.nextAt - os.clock()))
                local tail = af.pausedNear and "• РЯДОМ (пауза)" or string.format("• %dс", rem)
                imgui.TextColored(af.pausedNear and C_OK or C_GOLD, string.format("%s/find: %s [%d] %s", ic("LOCATION_DOT"), af.nick, af.id, tail))
            end
            if settings.zTimerHud and #zTimers > 0 then
                if settings.patrolHud or SMART.autoFind.active then imgui.Separator() end
                local now = os.clock()
                for _, z in ipairs(zTimers) do
                    local rem = math.max(0, z.endTime - now)
                    imgui.TextColored(rem < 60 and C_BAD or C_OK, string.format("%s/z %s [%d] — %s", ic("HOURGLASS"), z.nick, z.id, formatMMSS(rem)))
                end
            end
        end
        imgui.End()
        imgui.PopStyleColor(2); imgui.PopStyleVar(2)
    end
)

-- Тапабельный индикатор прогресса длинной отыгровки (с кнопкой СТОП)
imgui.OnFrame(
    function() return isSampAvailable() and busy and rpTotal > 1 and not sampIsDialogActive() end,
    function(player)
        player.HideCursor = false; player.LockPlayer = false
        local sw, sh = getScreenResolution()
        local S = mobScale()
        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh - math.floor(42 * S)), imgui.Cond.Always, imgui.ImVec2(0.5, 1.0))
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(14, settings.uiRounding or 9))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(12, 8))
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, settings.hudAlpha or 0.92))
        imgui.PushStyleColor(imgui.Col.Border, C_ACCENT)
        local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoMove
            + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.AlwaysAutoResize
        if imgui.Begin("##ph_rpprog", nil, flags) then
            imgui.SetWindowFontScale(S * 0.95)
            imgui.TextColored(C_ACCENT_LT, string.format("%sОтыгровка: %d / %d", ic("BOLT"), rpStep, rpTotal))
            imgui.SameLine()
            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.72, 0.16, 0.20, 0.96))
            if imgui.Button("СТОП##rpstp", imgui.ImVec2(math.floor(72 * S), math.floor(28 * S))) then
                cancelFlag = true
            end
            imgui.PopStyleColor(1)
        end
        imgui.End()
        imgui.PopStyleColor(2); imgui.PopStyleVar(2)
    end
)

-- Toast-уведомления (справа снизу)
imgui.OnFrame(
    function() return isSampAvailable() and #toasts > 0 end,
    function(player)
        player.HideCursor = true; player.LockPlayer = false
        local sw, sh = getScreenResolution()
        local S = mobScale()
        local now = os.clock()
        local yOff = math.floor(22 * S)
        for i = #toasts, 1, -1 do
            local t = toasts[i]
            local age = now - t.t
            local alpha = 1.0
            if age < 0.25 then alpha = age / 0.25
            elseif age > t.dur - 0.4 then alpha = math.max(0, (t.dur - age) / 0.4) end
            local col = (t.kind == "ok" and C_OK) or (t.kind == "warn" and C_WARN) or (t.kind == "alert" and C_BAD) or C_ACCENT_LT

            imgui.SetNextWindowPos(imgui.ImVec2(sw - 18, sh - yOff), imgui.Cond.Always, imgui.ImVec2(1.0, 1.0))
            imgui.SetNextWindowSize(imgui.ImVec2(math.min(math.floor(sw * 0.45), math.floor(310 * S)), 0), imgui.Cond.Always)
            imgui.PushStyleVarFloat(imgui.StyleVar.Alpha, alpha)
            imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(14, settings.uiRounding or 10))
            imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(12, 8))
            imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, math.min(0.98, (settings.hudAlpha or 0.86) + 0.06)))
            imgui.PushStyleColor(imgui.Col.Border, col)
            local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoInputs
                + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.AlwaysAutoResize
            if imgui.Begin("##ph_toast_" .. i, nil, flags) then
                imgui.SetWindowFontScale(S * 0.88)
                imgui.TextColored(col, ic("BELL") .. t.title)
                if #t.msg > 0 then imgui.TextWrapped(t.msg) end
                yOff = yOff + imgui.GetWindowHeight() + 8
            end
            imgui.End()
            imgui.PopStyleColor(2); imgui.PopStyleVar(3)
        end
    end
)

-- =====================================================================
-- MAIN + MONETLOADER SCRIPT MANAGER EXPORTS
-- =====================================================================
local function openMenu(id)
    if id then setTarget(id)
    elseif settings.aimMode and aimState.id >= 0 and (os.clock() - aimState.lastTime) <= settings.aimHoldSec and sampIsPlayerConnected(aimState.id) then
        setTarget(aimState.id)
    elseif settings.autoNearest and not getTargetStatus().canAct then
        setTarget(nearestPlayer(15))
    end
    menuOpen[0] = true
end

EXPORTS = {
    canToggle = function() return true end,
    getToggle = function() return menuOpen[0] end,
    toggle = function()
        if menuOpen[0] then menuOpen[0] = false else openMenu() end
    end
}

function main()
    while not isSampAvailable() do wait(100) end
    load()
    BG.ensureDir()
    BG.scan()
    syncUi()
    applyTheme()
    loadVehicles()
    registerCommands()

    sampRegisterChatCommand("pol", function(arg)
        local id = tonumber(arg)
        if menuOpen[0] and not id then menuOpen[0] = false else openMenu(id) end
    end)
    sampRegisterChatCommand("phdock", function()
        settings.dockEnabled = not settings.dockEnabled
        ui.dockEnabled[0] = settings.dockEnabled
        save()
        notify("Тач-док", settings.dockEnabled and "Плавающая панель включена" or "Плавающая панель скрыта", "info", 2.5)
    end)
    sampRegisterChatCommand("phstop", function()
        cancelFlag = true
        notify("Отыгровка остановлена", "Текущая очередь очищена", "info", 2.5)
    end)
    sampRegisterChatCommand("ctime", function()
        runText("/me взглянул{sex} на наручные часы с гравировкой {tag}\n/time", {})
    end)
    sampRegisterChatCommand("autosport", function()
        settings.autoSport = not settings.autoSport
        ui.autoSport[0] = settings.autoSport
        save()
        notify("Auto-Sport", settings.autoSport and "Включён (/style при посадке за руль)" or "Выключен", settings.autoSport and "ok" or "info", 3.0)
    end)
    sampRegisterChatCommand("pfind", function(arg)
        SMART.toggleAutoFind(tonumber(arg))
    end)
    sampRegisterChatCommand("afind", function(arg)
        SMART.toggleAutoFind(tonumber(arg))
    end)

    chat("Mobile v4.6 загружен. Меню: {4DA6FF}/pol")

    local WEAPON_NAMES = {
        [3]  = "дубинку", [22] = "пистолет", [23] = "тайзер", [24] = "пистолет Desert Eagle",
        [25] = "дробовик", [27] = "боевой дробовик", [29] = "пистолет-пулемёт MP5",
        [30] = "автомат АК-47", [31] = "карабин M4", [33] = "винтовку", [34] = "снайперскую винтовку",
    }
    local lastWeapon = getCurrentCharWeapon(PLAYER_PED)
    local lastWeaponRp = 0
    local lastCamScan = 0

    while true do
        wait(20)
        local now = os.clock()

        if (settings.gradMode or 0) > 0 and not menuOpen[0] and not quickOpen[0]
            and (settings.patrolHud or settings.aimHud or settings.aimMarker or settings.dockEnabled or #zTimers > 0) then
            updateAnimatedAccent(now)
        end

        -- Мониторинг выбранной цели в реальном времени (резкий выход / подмена ID)
        if targetLock.wasOnline and targetLock.id >= 0 and not targetLock.leftAlerted then
            if not sampIsPlayerConnected(targetLock.id) then
                targetLock.leftAlerted = true
                notify("ЦЕЛЬ ВЫШЛА ИЗ ИГРЫ!", targetLock.nick .. " [" .. targetLock.id .. "] оффнулся — выдача заблокирована", "alert", 6.0)
            elseif targetLock.nick ~= "" and playerName(targetLock.id) ~= targetLock.nick then
                targetLock.leftAlerted = true
                notify("ПОДМЕНА ID ЦЕЛИ!", targetLock.nick .. " вышел, ID [" .. targetLock.id .. "] занял " .. playerName(targetLock.id) .. "!", "alert", 7.0)
            end
        end

        -- Очистка старых тостов
        for i = #toasts, 1, -1 do
            if (now - toasts[i].t) >= toasts[i].dur then table.remove(toasts, i) end
        end

        -- Обновление /z таймеров
        for i = #zTimers, 1, -1 do
            local z = zTimers[i]
            local rem = z.endTime - now
            if rem <= 0 then
                notify("Метка /z истекла", z.nick .. " [" .. z.id .. "] больше не под /z!", "alert", 5.0)
                table.remove(zTimers, i)
            elseif rem <= 60 and not z.warned then
                z.warned = true
                notify("Метка /z скоро спадёт!", z.nick .. " [" .. z.id .. "] — осталась 1 минута", "warn", 5.0)
            end
        end

        -- RP-отыгровка оружия (доставание и убирание, кулдаун 3 сек)
        if settings.rpGun and settings.rp and not busy and not sampIsChatInputActive() and not sampIsDialogActive() then
            local curW = getCurrentCharWeapon(PLAYER_PED)
            if curW ~= lastWeapon then
                local prevName = WEAPON_NAMES[lastWeapon]
                local curName  = WEAPON_NAMES[curW]
                lastWeapon = curW
                if (now - lastWeaponRp) >= 3.0 then
                    if curName then
                        lastWeaponRp = now
                        sampSendChat(u8:decode("/me достал" .. settings.sex .. " " .. curName .. " с тактического пояса"))
                    elseif curW == 0 and prevName then
                        lastWeaponRp = now
                        sampSendChat(u8:decode("/me убрал" .. settings.sex .. " " .. prevName .. " обратно на тактический пояс"))
                    end
                end
            end
        else
            lastWeapon = getCurrentCharWeapon(PLAYER_PED)
        end

        -- Тик таймера патруля + режим погони + Auto-Sport
        SMART.tickPursuit(now)
        SMART.tickAutoSport(now)
        SMART.tickAutoFind(now)
        if patrol.running then
            patrol.elapsed = patrol.elapsed + (now - patrol.lastTick)
            local stepSec = math.max(60, (settings.patrolRemindMin or 10) * 60)
            local stepIdx = math.floor(patrol.elapsed / stepSec)
            if settings.patrolRemind and stepIdx > patrol.lastRemindMin then
                patrol.lastRemindMin = stepIdx
                notify("Доклад патруля " .. patrolUnitTag() .. " (" .. (stepIdx * (settings.patrolRemindMin or 10)) .. " мин)", "Пора сделать доклад в /r и /ctime для отчёта!", "info", 7.0)
            end
        end
        patrol.lastTick = now

        -- Бережный камерный авто-таргет (раз в 120 мс — не нагружает FPS и батарею телефона)
        if settings.aimMode and not sampIsChatInputActive() and not sampIsDialogActive()
            and not menuOpen[0] and not quickOpen[0] then
            if (now - lastCamScan) >= 0.12 then
                lastCamScan = now
                local pid, dist, sx, sy = detectAimedPlayer()
                if pid >= 0 then
                    aimState.id, aimState.active, aimState.lastTime = pid, true, now
                    aimState.dist, aimState.screenX, aimState.screenY = dist, sx, sy
                    -- Автоматически подставляем цель только если текущая ещё не выбрана / вышла
                    if not getTargetStatus().canAct then
                        setTarget(pid)
                    end
                elseif (now - aimState.lastTime) > 1.2 then
                    aimState.active = false
                end
            end
        else
            aimState.active = false
        end
    end
end
