script_name("Luke's Helper")
script_author("Antigravity")
script_version("5.0")

local imgui    = require("mimgui")
local encoding = require("encoding")
local sampev   = require("samp.events")
local cjson    = require("cjson")
local ffi      = require("ffi")

local function optReq(name)
    local ok, mod = pcall(require, name)
    return ok and mod or nil
end
local fa     = optReq("fAwesome6")
local pie    = optReq("mimgui_piemenu_mod")
local lfs    = optReq("lfs")
local bitlib = optReq("bit")

encoding.default = "CP1251"
local u8 = encoding.UTF8

local ROOT = getWorkingDirectory()
local CONFIG_PATH = ROOT .. "\\config\\PoliceHelper.json"
local DATA_DIR = ROOT .. "\\PoliceHelper\\data\\"
local BG_DIR = ROOT .. "\\PoliceHelper\\backgrounds\\"

local function chat(text)
    if not sampAddChatMessage then return end
    pcall(sampAddChatMessage, u8:decode("{4DA6FF}[Luke's Helper]{FFFFFF} " .. tostring(text or "")), -1)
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
    { id = "fbi",     label = "ФБР / Спец",  icon = "SHIELD" },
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

    A("arrest_step", "Пошаговый арест (с паузами)", "{id}", false, "arrest", [[
/do Наручники закреплены на тактическом поясе.
/todo Не двигайтесь, вы задержаны*надевая наручники на запястья
/cuff {id}
/gotome {id}
{pause:Шаг 2: Провести полный обыск}
/do Резиновые перчатки на тактическом поясе.
/me надел{sex} перчатки и тщательно обыскал{sex} задержанного
/frisk {id}
{pause:Шаг 3: Зачитать права Миранды}
Вы имеете право хранить молчание. Всё, что вы скажете, может быть использовано против вас в суде.
Вы имеете право на один телефонный звонок и присутствие адвоката при допросе.
Вам ясны ваши права?
{pause:Шаг 4: Посадить в служебный транспорт}
/me открыл{sex} заднюю дверь служебного авто и усадил{sex} задержанного внутрь
/incar {id} 3
/me закрыл{sex} дверь транспорта
{pause:Шаг 5: Передать в КПЗ (/arrest)}
/me вводит данные задержанного в бортовой компьютер и оформляет протокол
/arrest]]),

    A("delo", "Осмотр места преступления (/delo)", "", false, "search", [[
/do Сотрудник прибыл на место происшествия. - | {my_nick}[{my_id}]
/todo Такс, что же здесь произошло?*осматривая место происшествия
/me внимательно осматривает округу и изучает следы
{pause:Собрать и зафиксировать улики}
/do На поясе резиновые перчатки и зип-пакеты для улик.
/me надел{sex} перчатки, аккуратно собрал{sex} улики и поместил{sex} их в зип-пакет
/me зафиксировал{sex} место происшествия на служебную камеру
{pause:Завершить осмотр и внести в КПК}
/me достал{sex} КПК и внёс{sex} данные осмотра в базу дела {tag}
/do Протокол осмотра места преступления сохранён.]]),

    A("interrog", "Проведение допроса (с паузами)", "{id}", false, "arrest", [[
/do В допросной установлена камера видеонаблюдения и диктофон.
/me включил{sex} диктофон и проверил{sex} запись камеры
Здравствуйте, {ru_nick}. Я {rank} {ru_name}, {tag}. Ведётся аудио- и видеозапись.
Напоминаю, вы имеете право хранить молчание и воспользоваться услугами адвоката.
{pause:Задать вопросы по делу и выслушать ответы}
/me внимательно выслушал{sex} показания и внёс{sex} их в протокол допроса
/do Показания зафиксированы в электронном протоколе.
{pause:Подписать протокол и завершить допрос}
Прошу ознакомиться с протоколом и поставить подпись.
/me сохранил{sex} протокол допроса и остановил{sex} запись диктофона]]),

    A("ram", "Выбить дверь / штурм (/ram)", "", false, "fbi", [[
/do В руках тактический таран для взлома дверей.
/me с размаху ударил{sex} тараном в замок и выбил{sex} входную дверь
/s Всем лежать! Работает {tag}! Руки за голову!
/ram]]),

    A("putobj", "Установить ограждение (/putobject)", "", false, "traffic", [[
/me открыл{sex} багажник патрульного авто и достал{sex} служебное ограждение
/me установил{sex} дорожный барьер на проезжей части
/putobject]]),

    A("tow", "Подцепить авто на эвакуатор (/tow)", "", false, "traffic", [[
/me опустил{sex} платформу эвакуатора и закрепил{sex} трос за переднюю ось автомобиля
/me поднял{sex} автомобиль на эвакуатор, проверив фиксацию
/tow]]),

    A("straf", "Отправить на штрафстоянку (/strafs)", "{id}", false, "traffic", [[
/me достал{sex} КПК и оформил{sex} акт эвакуации транспортного средства на штрафстоянку
/do Номер авто, причина эвакуации и время внесены в базу {tag}.
/strafs {id}]]),

    A("want", "База разыскиваемых (/wanted)", "", false, "wanted", [[
/me достал{sex} служебный КПК и открыл{sex} базу данных разыскиваемых граждан
/wanted]]),

    A("plate", "Выдать номерной знак (/giveplate)", "{id}", false, "traffic", [[
/me оформил{sex} регистрацию транспортного средства в базе данных ГИБДД / ПД
/me выдал{sex} гражданину {ru_nick} комплект государственных номерных знаков
/giveplate {id}]]),

    A("carm", "Проверить склад оружия (/carm)", "", false, "fbi", [[
/me открыл{sex} журнал учёта оружейной комнаты и сверил{sex} остаток боеприпасов
/carm]]),

    A("scutes", "ФБР: Установить жучок (/scutes)", "{id}", false, "fbi", [[
/do В ладони спрятан миниатюрный микропередатчик-жучок ФБР.
/me незаметным движением закрепил{sex} прослушивающее устройство на одежде гражданина {ru_nick}
/scutes {id}]]),

    A("demoute", "ФБР: Уволить/понизить гос. (/demoute)", "{id} {arg}", false, "fbi", [[
/me достал{sex} служебный КПК ФБР и авторизовался{sex} в реестре гос. структур
/me оформил{sex} приказ о дисциплинарном взыскании в отношении {ru_nick} ({arg})
/demoute {id} {arg}]]),

    A("fbipass", "ФБР: Выдать пропуск (/giveticket)", "{id}", false, "fbi", [[
/me достал{sex} бланк временного допуска и внёс{sex} данные гражданина {ru_nick}
/me передал{sex} электронный пропуск в офис ФБР
/giveticket {id}]]),

    A("fbipassoff", "ФБР: Изъять пропуск (/taketicket)", "{id}", false, "fbi", [[
/me забрал{sex} временный пропуск у гражданина {ru_nick} и деактивировал{sex} чип в КПК
/taketicket {id}]]),

    A("fbiid", "ФБР: Удостоверение агента", "{id}", false, "fbi", [[
/do В нагрудном кармане кожаная обложка с жетоном Федерального Бюро Расследований.
/me достал{sex} удостоверение агента ФБР и в раскрытом виде показал{sex} гражданину {ru_nick}
/showbadge {id}
Агент {ru_name}, {tag}. Выполняйте законные требования.]]),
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
    rp = true, delayMs = 1000, hotkeys = true, autoNearest = true,
    server = "auto", sex = "", ruName = "", rank = "Сотрудник", rankNum = 0, tag = "ЛСПД", callsign = "Офицер",
    aimMode = true, aimHud = true, aimMarker = true, aimMaxDist = 20, aimHoldSec = 5, aimHudPos = 1,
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
    -- Умный RP-чат и авто-функции
    rpChat = true, rpChatAutoRoute = true, rpChatAntiMg = true, rpChatStripSmiles = true,
    autoSport = true,
    autoFindSec = 7, autoFindPauseNear = true, autoFindHideChat = false,
    menuIcons = true, fastNumbers = true,
    -- Внешний вид Pie-меню
    pieScale = 1.05, pieBigFont = true, pieAlpha = 0.88, pieGap = 3, pieCenterR = 28, pieUseTheme = false,
    pieBgR = 0.08, pieBgG = 0.10, pieBgB = 0.15,
    pieHovR = 0.22, pieHovG = 0.52, pieHovB = 0.96,
    pieTxtR = 0.94, pieTxtG = 0.96, pieTxtB = 1.00,
    updateUrl = "https://raw.githubusercontent.com/MaybeMars123/LukesHelper/main/PoliceHelper.lua",
    -- v5.0: Умный штурман и Контекстный помощник
    navAlert = true,
    ctxAssist = true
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
    autoSport = { lastCar = nil, enterCar = nil, enterAt = 0, pending = false, tries = 0, ts = 0, cooldown = 3.6, nextTryAt = 0, lastSentAt = 0 },
    autoFind  = { active = false, id = -1, nick = "", lastSend = 0, nextAt = 0, pausedNear = false, count = 0, suppressUntil = 0 },
    pieConfig = {},
    pieSelGrp = 1,
    pieGrpNameBuf = imgui.new.char[64](),
    focusMenuSetTab = false,
    focusSetTab = 0,
    focusGfxTab = 0,
    focusRefTab = 0,
    globalSearchBuf = imgui.new.char[96](),
    intProgress = {}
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
        bk = "BELL", camon = "VIDEO", camoff = "CAMERA", siren = "SIREN_ON",
        arrest_step = "SHIELD", delo = "MAGNIFYING_GLASS", interrog = "COMMENT",
        ram = "FIRE", putobj = "TRIANGLE_EXCLAMATION", tow = "CAR", straf = "RECEIPT",
        want = "GAVEL", plate = "ID_CARD", carm = "CLIPBOARD", scutes = "BOLT",
        demoute = "GAVEL", fbipass = "KEY", fbipassoff = "LINK_SLASH", fbiid = "BADGE_SHERIFF"
    }

    SMART.PIE_BUILTINS = {
        { id = "patrol_report", label = "Доклад патруля",  icon = "CLIPBOARD" },
        { id = "r_104",         label = "10-4 Принял",     icon = "CHECK" },
        { id = "r_1020",        label = "10-20 Район",     icon = "LOCATION_DOT" },
        { id = "r_code4",       label = "CODE 4 Норм",     icon = "SHIELD" },
        { id = "ctime",         label = "RP-часы + /time", icon = "CLOCK" },
        { id = "toggle_pursuit",label = "Погоня CODE 3",   icon = "FIRE" },
        { id = "toggle_afind",  label = "Авто /find (GPS)",icon = "LOCATION_DOT" },
        { id = "open_uk",       label = "Розыск (УК)",     icon = "GAVEL" },
        { id = "open_pdd",      label = "Штраф (ПДД)",     icon = "RECEIPT" },
        { id = "stop_rp",       label = "Стоп отыгровки",  icon = "STOP" },
        { id = "open_menu",     label = "Главное меню",    icon = "GEAR" },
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

    function SMART.resetPieDefaults()
        SMART.pieConfig = {
            {
                name = "Задержание", icon = "USER_POLICE",
                items = {
                    { kind = "cmd", cmd = "pas",  label = "Документы",         icon = "ID_CARD" },
                    { kind = "cmd", cmd = "cf",   label = "Надеть наручники",  icon = "LOCK" },
                    { kind = "cmd", cmd = "gc",   label = "Наручники + вести", icon = "USER_LOCK" },
                    { kind = "cmd", cmd = "uf",   label = "Снять наручники",   icon = "UNLOCK" },
                    { kind = "cmd", cmd = "gtm",  label = "Вести за собой",    icon = "PERSON_WALKING" },
                    { kind = "cmd", cmd = "ugtm", label = "Отпустить",         icon = "LINK_SLASH" },
                    { kind = "cmd", cmd = "t",    label = "Тайзер",            icon = "BOLT" },
                    { kind = "cmd", cmd = "z",    label = "Метка /z",          icon = "HOURGLASS" },
                }
            },
            {
                name = "Обыск", icon = "MAGNIFYING_GLASS",
                items = {
                    { kind = "cmd", cmd = "frl", label = "Первичный обыск", icon = "HAND" },
                    { kind = "cmd", cmd = "fr",  label = "Полный обыск",    icon = "MAGNIFYING_GLASS" },
                    { kind = "cmd", cmd = "tk",  label = "Изъять предметы", icon = "HAND_FIST" },
                    { kind = "cmd", cmd = "bt",  label = "Изъять скрепки",  icon = "KEY" },
                    { kind = "cmd", cmd = "um",  label = "Снять маску",     icon = "MASK" },
                }
            },
            {
                name = "Транспорт", icon = "CAR",
                items = {
                    { kind = "cmd", cmd = "fara",  label = "Отпечаток на фаре",   icon = "FINGERPRINT" },
                    { kind = "cmd", cmd = "inc",   label = "Посадить в авто",     icon = "RIGHT_TO_BRACKET" },
                    { kind = "cmd", cmd = "ej",    label = "Высадить из авто",    icon = "RIGHT_FROM_BRACKET" },
                    { kind = "cmd", cmd = "pl",    label = "Вытащить из его авто",icon = "CAR_SIDE" },
                    { kind = "cmd", cmd = "siren", label = "Мигалки вкл/выкл",    icon = "SIREN_ON" },
                    { kind = "cmd", cmd = "arr",   label = "Арестовать",          icon = "SHIELD" },
                }
            },
            {
                name = "Мегафон", icon = "BULLHORN",
                items = {
                    { kind = "cmd", cmd = "55", label = "10-55 Остановка",   icon = "TRAFFIC_LIGHT" },
                    { kind = "cmd", cmd = "66", label = "10-66 Повыш. риск", icon = "TRIANGLE_EXCLAMATION" },
                    { kind = "cmd", cmd = "ss", label = "Кричалка",          icon = "VOLUME_HIGH" },
                    { kind = "cmd", cmd = "mr", label = "Права Миранды",     icon = "BOOK" },
                    { kind = "cmd", cmd = "bk", label = "Подкрепление",      icon = "BELL" },
                }
            },
            {
                name = "Рация", icon = "WALKIE_TALKIE",
                items = {
                    { kind = "builtin", id = "patrol_report", label = "Доклад патруля",  icon = "CLIPBOARD" },
                    { kind = "builtin", id = "r_104",         label = "10-4 Принял",     icon = "CHECK" },
                    { kind = "builtin", id = "r_1020",        label = "10-20 Район",     icon = "LOCATION_DOT" },
                    { kind = "builtin", id = "r_code4",       label = "CODE 4 Норм",     icon = "SHIELD" },
                    { kind = "builtin", id = "ctime",         label = "RP-часы + /time", icon = "CLOCK" },
                }
            },
        }
        SMART.pieSelGrp = 1
    end
    SMART.resetPieDefaults()

    -- =================================================================
    -- АВТООБНОВЛЕНИЕ ПО КНОПКЕ (GitHub Raw / version.json / Google Диск)
    -- =================================================================
    SMART.UPD = {
        curVer = "5.0", state = "idle", remoteVer = nil, dlUrl = nil,
        defaultUrl = "https://raw.githubusercontent.com/MaybeMars123/LukesHelper/main/PoliceHelper.lua",
        changelog = "", msg = "Нажми «Проверить обновления»", busy = false
    }

    -- v5.0 Состояние новых модулей (внутри SMART — 0 новых top-level local!)
    SMART.stepPause = {
        active = false, resume = false, hint = "", cmdName = "",
        step = 0, total = 0, openedAt = 0
    }
    SMART.nav = {
        active = false, nick = "", id = -1, channel = "/r", text = "", t = 0, dur = 25.0
    }
    SMART.statsFill = {
        waiting = false, startedAt = 0, lastMsg = ""
    }
    SMART.cfgShare = {
        cbActions = imgui.new.bool(true),
        cbPie = imgui.new.bool(true),
        cbDep = imgui.new.bool(true),
        cbInterview = imgui.new.bool(true),
        cbGfx = imgui.new.bool(true),
        codeBuf = imgui.new.char[65536](),
        statusMsg = "", statusOk = true
    }
    SMART.navAlertUi = imgui.new.bool(true)
    SMART.ctxUi = imgui.new.bool(true)
    SMART.focusGlobalSearch = false
    SMART.ctx = {
        active = false,
        stage = "",
        headline = "",
        targetId = -1,
        targetNick = "",
        shownAt = 0,
        ttl = 22.0,
        lastStage = "",
        lastTime = 0,
        options = {},
    }
    SMART.leader = {
        interviewOpen = imgui.new.bool(false),
        fastOpen = imgui.new.bool(false),
        rankBuf = imgui.new.int(2),
        reasonBuf = imgui.new.char[128](),
        govBuf = imgui.new.char[192](),
        cfg = { main = {}, extra = {}, refusals = {} },
        edKind = "extra",
        edIdx = 0,
        edLabelBuf = imgui.new.char[96](),
        edTextBuf = imgui.new.char[1024](),
        intProgressTargetId = -1,
        customRefusalBuf = imgui.new.char[160](),
    }

    function SMART.normalizeUpdateUrl(raw)
        local u = (raw or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if u == "" then return "" end
        -- Google Drive sharing link -> прямая загрузка
        local gd = u:match("drive%.google%.com/file/d/([%w_%-]+)") or u:match("drive%.google%.com/open%?id=([%w_%-]+)")
        if gd then return "https://drive.google.com/uc?export=download&id=" .. gd end
        -- GitHub blob link -> raw.githubusercontent.com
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
        local raw = settings.updateUrl or ""
        local url = SMART.normalizeUpdateUrl(raw)
        if url == "" then
            U.state = "nourl"
            U.msg = "Сначала укажи ссылку на version.json или .lua (GitHub / Google Диск)."
            activeTab = 9; menuOpen[0] = true
            notify("Обновление", "Вставь ссылку обновления в Настройки → Профиль и Сервер", "info", 4.5)
            return
        end
        if not downloadUrlToFile then
            U.state = "error"; U.msg = "downloadUrlToFile недоступен в этой среде"
            return
        end
        U.busy = true; U.state = "checking"; U.msg = "Проверяю обновления..."; U.changelog = ""
        local dir = ROOT .. "\\config"
        if not doesDirectoryExist(dir) then createDirectory(dir) end
        local tmp = dir .. "\\_ph_upd_check.tmp"
        pcall(os.remove, tmp)
        local handled = false
        downloadUrlToFile(url, tmp, function(id, status, p1, p2)
            if handled then return end
            if status == 6 or status == 58 then
                handled = true; U.busy = false
                local f = io.open(tmp, "rb")
                if not f then
                    U.state = "error"; U.msg = "Не удалось скачать файл проверки (проверь ссылку и интернет)."
                    return
                end
                local body = f:read("*a") or ""
                f:close(); pcall(os.remove, tmp)
                local headLow = body:sub(1, 256):lower()
                if #body < 10 or headLow:find("<!doctype", 1, true) or headLow:find("<html", 1, true) then
                    U.state = "error"; U.msg = "По ссылке вернулась HTML-страница (проверь доступ «Все по ссылке» или используй GitHub Raw)."
                    return
                end
                -- 1) JSON-манифест (version.json)
                if body:match("^%s*{") then
                    local okJ, data = pcall(cjson.decode, body)
                    if okJ and type(data) == "table" and data.version then
                        U.remoteVer = tostring(data.version)
                        U.dlUrl = SMART.normalizeUpdateUrl(data.url or data.pc_url or "")
                        U.changelog = tostring(data.changelog or "")
                        if SMART.compareVersions(U.remoteVer, U.curVer) > 0 then
                            U.state = "available"
                            U.msg = "Доступна новая версия v" .. U.remoteVer .. "!"
                            notify("Доступно обновление!", "PoliceHelper v" .. U.remoteVer .. " — жми «Скачать и обновить»", "ok", 6.0)
                        else
                            U.state = "uptodate"
                            U.msg = "Установлена актуальная версия (v" .. U.curVer .. ")."
                            notify("Обновление", "У тебя уже последняя версия v" .. U.curVer, "info", 3.5)
                        end
                        return
                    end
                end
                -- 2) Прямая ссылка на PoliceHelper.lua
                if body:find("script_name", 1, true) or body:find("script_version", 1, true) then
                    local okSyn = load(body)
                    if not okSyn then
                        U.state = "error"; U.msg = "Файл .lua по ссылке повреждён (ошибка синтаксиса)."
                        return
                    end
                    local rv = body:match('script_version%s*%(%s*["\']([^"\']+)["\']%s*%)') or U.curVer
                    U.remoteVer = rv
                    U.dlUrl = url
                    local cmp = SMART.compareVersions(rv, U.curVer)
                    if cmp > 0 then
                        U.state = "available"
                        U.msg = "Доступна новая версия v" .. rv .. "!"
                        notify("Доступно обновление!", "PoliceHelper v" .. rv .. " готова к установке", "ok", 6.0)
                    elseif cmp < 0 then
                        U.state = "newer"
                        U.dlUrl = nil
                        U.msg = "У тебя более свежая версия v" .. U.curVer .. " (на сервере v" .. rv .. ")."
                    else
                        U.state = "uptodate"
                        U.msg = "Актуально (v" .. rv .. "). Можно переустановить."
                    end
                    return
                end
                U.state = "error"; U.msg = "Неизвестный формат (нужен version.json или прямой .lua)."
            end
        end)
    end

    function SMART.installUpdate()
        local U = SMART.UPD
        if U.busy or not U.dlUrl or U.dlUrl == "" then return end
        if not downloadUrlToFile then
            U.state = "error"; U.msg = "downloadUrlToFile недоступен"
            return
        end
        U.busy = true; U.state = "downloading"; U.msg = "Скачиваю обновление..."
        local dir = ROOT .. "\\config"
        if not doesDirectoryExist(dir) then createDirectory(dir) end
        local tmp = dir .. "\\_ph_upd_new.lua"
        pcall(os.remove, tmp)
        local handled = false
        downloadUrlToFile(U.dlUrl, tmp, function(id, status, p1, p2)
            if handled then return end
            if status == 6 or status == 58 then
                handled = true; U.busy = false
                local f = io.open(tmp, "rb")
                if not f then
                    U.state = "error"; U.msg = "Ошибка скачивания обновления."
                    return
                end
                local code = f:read("*a") or ""
                f:close(); pcall(os.remove, tmp)
                local headLow = code:sub(1, 256):lower()
                if #code < 10000 or headLow:find("<!doctype", 1, true) or headLow:find("<html", 1, true) then
                    U.state = "error"; U.msg = "Скачался не скрипт (HTML или пустой файл) — обновление отменено."
                    return
                end
                local fn, synErr = load(code)
                if not fn then
                    U.state = "error"; U.msg = "Ошибка проверки кода: " .. tostring(synErr):sub(1, 80)
                    return
                end
                local selfPath = (thisScript and thisScript().path) or (ROOT .. "\\PoliceHelper.lua")
                -- Сохраняем резервную копию .bak перед заменой
                local orig = io.open(selfPath, "rb")
                if orig then
                    local oldCode = orig:read("*a"); orig:close()
                    local bak = io.open(selfPath .. ".bak", "wb")
                    if bak then bak:write(oldCode); bak:close() end
                end
                local out, werr = io.open(selfPath, "wb")
                if not out then
                    U.state = "error"; U.msg = "Не удалось записать файл: " .. tostring(werr)
                    return
                end
                out:write(code); out:close()
                U.state = "done"; U.msg = "Обновлено! Перезагружаю скрипт..."
                notify("Обновление установлено!", "Перезагружаю PoliceHelper (бэкап сохранён в .bak)", "ok", 4.0)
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
    rankNum = imgui.new.int(0),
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
    autoSport         = imgui.new.bool(true),
    autoFindSec       = imgui.new.int(7),
    autoFindPauseNear = imgui.new.bool(true),
    autoFindHideChat  = imgui.new.bool(false),
    menuIcons         = imgui.new.bool(true),
    fastNumbers       = imgui.new.bool(true),
    pieScale          = imgui.new.float(1.05),
    pieBigFont        = imgui.new.bool(true),
    pieAlpha          = imgui.new.float(0.88),
    pieGap            = imgui.new.int(3),
    pieCenterR        = imgui.new.int(28),
    pieUseTheme       = imgui.new.bool(false),
    pieBgCol          = imgui.new.float[3](0.08, 0.10, 0.15),
    pieHovCol         = imgui.new.float[3](0.22, 0.52, 0.96),
    pieTxtCol         = imgui.new.float[3](0.94, 0.96, 1.00),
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
    -- Нативные спокойные нейтральные кнопки (акцент только на важном)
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
            pcall(function()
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
            end)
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
            pcall(function()
                st.WindowRounding = rnd
                st.ChildRounding  = math.max(0, math.floor(rnd * 0.80))
                st.FrameRounding  = math.max(0, math.floor(rnd * 0.65))
                st.WindowBorderSize = settings.uiBorder or 1.0
                st.ChildBorderSize  = math.min(1.2, settings.uiBorder or 1.0)
                st.Colors[imgui.Col.WindowBg] = C_BG_MAIN
                st.Colors[imgui.Col.ChildBg]  = C_BG_CARD
            end)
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
    SMART.resetPieDefaults()
    if SMART.resetLeaderDefaults then SMART.resetLeaderDefaults() end
end

save = function()
    pcall(function()
        local dir = ROOT .. "\\config"
        if not doesDirectoryExist(dir) then createDirectory(dir) end
        local f = io.open(CONFIG_PATH, "w")
        if not f then return end
        local ok, enc = pcall(cjson.encode, {
            version = 5, settings = settings, actions = actions, radio = radio,
            notes = notes, dossier = SMART.dossier, pieConfig = SMART.pieConfig,
            leaderCfg = SMART.leader and SMART.leader.cfg or nil
        })
        if ok and enc then f:write(enc) end
        f:close()
    end)
end

local function load()
    copyDefaults()
    local okR, f = pcall(io.open, CONFIG_PATH, "r")
    if not okR or not f then save() return end
    local okRead, content = pcall(function() local c = f:read("*a"); f:close(); return c end)
    if not okRead or type(content) ~= "string" or #content == 0 then return end
    local ok, data = pcall(cjson.decode, content)
    if not ok or type(data) ~= "table" then return end
    if type(data.settings) == "table" then
        for k, v in pairs(data.settings) do
            if settings[k] ~= nil and type(v) == type(settings[k]) then settings[k] = v end
        end
        if settings.updateUrl == "" or tostring(settings.updateUrl):find("drive%.google%.com") then settings.updateUrl = SMART.UPD.defaultUrl end
    end
    if (data.version == 3 or data.version == 4 or data.version == 5) and type(data.actions) == "table" and #data.actions > 0 then
        local validActions = {}
        local existing = {}
        for _, a in ipairs(data.actions) do
            if type(a) == "table" and type(a.cmd) == "string" and #a.cmd > 0 then
                existing[a.cmd] = true
                if not a.cat or a.cat == "" then
                    a.cat = DEFAULT_CAT_BY_CMD[a.cmd] or "custom"
                end
                if a.icon == nil then
                    a.icon = SMART.DEFAULT_ICON_BY_CMD[a.cmd]
                end
                if type(a.text) ~= "string" then a.text = "" end
                if type(a.desc) ~= "string" then a.desc = a.cmd end
                if type(a.args) ~= "string" then a.args = "" end
                validActions[#validActions + 1] = a
            end
        end
        if #validActions > 0 then actions = validActions end
        for _, da in ipairs(DEFAULT_ACTIONS) do
            if not existing[da.cmd] then
                actions[#actions + 1] = { cmd = da.cmd, desc = da.desc, args = da.args, fast = da.fast, cat = da.cat, icon = SMART.DEFAULT_ICON_BY_CMD[da.cmd], text = da.text }
            end
        end
    end
    if type(data.radio) == "table" then radio = data.radio end
    if type(data.notes) == "table" and #data.notes > 0 then notes = data.notes end
    if type(data.dossier) == "table" then SMART.dossier = data.dossier end
    if type(data.pieConfig) == "table" and #data.pieConfig > 0 then SMART.pieConfig = data.pieConfig end
    if type(data.leaderCfg) == "table" and SMART.leader then
        if type(data.leaderCfg.main) == "table" and #data.leaderCfg.main > 0 then SMART.leader.cfg.main = data.leaderCfg.main end
        if type(data.leaderCfg.extra) == "table" and #data.leaderCfg.extra > 0 then SMART.leader.cfg.extra = data.leaderCfg.extra end
        if type(data.leaderCfg.refusals) == "table" and #data.leaderCfg.refusals > 0 then SMART.leader.cfg.refusals = data.leaderCfg.refusals end
    end
end

local function setString(buf, str)
    if not buf then return end
    local okSz, sz = pcall(ffi.sizeof, buf)
    if not okSz or not sz or sz <= 1 then return end
    local s = tostring(str or ""):sub(1, sz - 1)
    pcall(ffi.copy, buf, s)
end

local function syncUi()
    ui.rp[0], ui.hotkeys[0] = settings.rp, settings.hotkeys
    ui.rankNum[0] = math.max(0, math.min(10, tonumber(settings.rankNum) or 0))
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
    ui.autoSport[0] = settings.autoSport
    ui.autoFindSec[0] = settings.autoFindSec or 7
    ui.autoFindPauseNear[0] = settings.autoFindPauseNear ~= false
    ui.autoFindHideChat[0] = settings.autoFindHideChat == true
    ui.menuIcons[0], ui.fastNumbers[0] = settings.menuIcons ~= false, settings.fastNumbers ~= false
    ui.pieScale[0], ui.pieAlpha[0] = settings.pieScale or 1.05, settings.pieAlpha or 0.88
    ui.pieBigFont[0] = settings.pieBigFont ~= false
    ui.pieGap[0], ui.pieCenterR[0] = settings.pieGap or 3, settings.pieCenterR or 28
    ui.pieUseTheme[0] = settings.pieUseTheme == true
    ui.pieBgCol[0], ui.pieBgCol[1], ui.pieBgCol[2] = settings.pieBgR or 0.08, settings.pieBgG or 0.10, settings.pieBgB or 0.15
    ui.pieHovCol[0], ui.pieHovCol[1], ui.pieHovCol[2] = settings.pieHovR or 0.22, settings.pieHovG or 0.52, settings.pieHovB or 0.96
    ui.pieTxtCol[0], ui.pieTxtCol[1], ui.pieTxtCol[2] = settings.pieTxtR or 0.94, settings.pieTxtG or 0.96, settings.pieTxtB or 1.00
    for k, buf in pairs(setBuf) do setString(buf, settings[k]) end
    if notes[noteUi.idx] then
        setString(noteUi.title, notes[noteUi.idx].title)
        setString(noteUi.text, notes[noteUi.idx].text)
    end
    if SMART.navAlertUi then SMART.navAlertUi[0] = settings.navAlert ~= false end
    if SMART.ctxUi then SMART.ctxUi[0] = settings.ctxAssist ~= false end
end

local function readJson(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local content = f:read("*a")
    f:close()
    local ok, data = pcall(cjson.decode, content)
    if ok and type(data) == "table" then return data end
    return nil
end

local function serverNumber()
    if settings.server ~= "auto" then return settings.server end
    return (detectServer()) or "01"
end

local function getTable(kind)
    local num = serverNumber()
    local key = kind .. num
    if dataCache[key] ~= nil then return dataCache[key] or nil end
    local data = readJson(DATA_DIR .. "Smart" .. kind .. "\\" .. num .. "\\Smart" .. kind .. ".json")
    dataCache[key] = data or false
    return data
end

local function loadVehicles()
    local data = readJson(DATA_DIR .. "SmartVEH\\Vehicles.json")
    if data then
        for _, v in ipairs(data) do vehNames[v.model_id] = v.name end
    end
end

-- =====================================================================
-- ИГРОКИ / КОНТЕКСТ / НАВОДКА
-- =====================================================================
local function myId()
    if not PLAYER_PED then return 0 end
    local ok, _, id = pcall(sampGetPlayerIdByCharHandle, PLAYER_PED)
    return (ok and id) or 0
end

local function playerName(id)
    if not id or id < 0 then return "?" end
    local ok, n = pcall(sampGetPlayerNickname, id)
    return (ok and n) or "?"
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
    local maxD = settings.aimMaxDist or 20
    local ok, ped = getCharPlayerIsTargeting(PLAYER_HANDLE)
    if ok and ped and doesCharExist(ped) then
        local found, pid = sampGetPlayerIdByCharHandle(ped)
        if found and pid >= 0 then
            local px, py, pz = getCharCoordinates(PLAYER_PED)
            local tx, ty, tz = getCharCoordinates(ped)
            local dist = getDistanceBetweenCoords3d(px, py, pz, tx, ty, tz)
            if dist <= maxD then
                local sx, sy = nil, nil
                if isPointOnScreen(tx, ty, tz + 1.0, 0.5) then
                    sx, sy = convert3DCoordsToScreen(tx, ty, tz + 1.0)
                end
                return pid, dist, sx, sy
            end
        end
    end

    local sw, sh = getScreenResolution()
    local cx, cy = sw * 0.5, sh * 0.46
    local camX, camY, camZ = getActiveCameraCoordinates()
    local px, py, pz = getCharCoordinates(PLAYER_PED)
    local bestId, bestScore, bestDist, bestSx, bestSy = -1, 45, 0, nil, nil

    for _, ch in ipairs(getAllChars()) do
        if ch ~= PLAYER_PED then
            local found, pid = sampGetPlayerIdByCharHandle(ch)
            if found and pid >= 0 then
                local tx, ty, tz = getCharCoordinates(ch)
                local dist = getDistanceBetweenCoords3d(px, py, pz, tx, ty, tz)
                if dist <= maxD and isPointOnScreen(tx, ty, tz + 0.4, 0.5) then
                    local sx, sy = convert3DCoordsToScreen(tx, ty, tz + 0.4)
                    local screenDist = math.sqrt((sx - cx) ^ 2 + (sy - cy) ^ 2)
                    if screenDist < bestScore then
                        local losOk, clear = pcall(isLineOfSightClear, camX, camY, camZ, tx, ty, tz + 0.6, true, true, false, true, false)
                        if losOk and clear then
                            bestId, bestScore, bestDist = pid, screenDist, dist
                            if isPointOnScreen(tx, ty, tz + 1.05, 0.5) then
                                bestSx, bestSy = convert3DCoordsToScreen(tx, ty, tz + 1.05)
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
    if not PLAYER_PED then return "Сан-Андреас" end
    local okC, x, y, z = pcall(getCharCoordinates, PLAYER_PED)
    if not okC or not x then return "Сан-Андреас" end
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
    if not PLAYER_PED then return "Сан-Андреас" end
    local ok, cid = pcall(getCityPlayerIsIn, PLAYER_PED)
    return (ok and CITY_NAMES[cid]) or "Сан-Андреас"
end

local function nearestCarName()
    if not PLAYER_PED then return "транспорт" end
    local okC, px, py, pz = pcall(getCharCoordinates, PLAYER_PED)
    if not okC or not px then return "транспорт" end
    local okV, vehs = pcall(getAllVehicles)
    if not okV or type(vehs) ~= "table" then return "транспорт" end
    local best, bestD = nil, 60
    for _, car in ipairs(vehs) do
        local okP, x, y, z = pcall(getCarCoordinates, car)
        if okP and x then
            local d = getDistanceBetweenCoords3d(px, py, pz, x, y, z)
            if d < bestD and not isCharInCar(PLAYER_PED, car) then bestD, best = d, car end
        end
    end
    if best then
        local okM, mdl = pcall(getCarModel, best)
        if okM and mdl then return vehNames[mdl] or "транспорт" end
    end
    return "транспорт"
end

local function myCarName()
    if PLAYER_PED and isCharInAnyCar(PLAYER_PED) then
        local okC, car = pcall(storeCarCharIsInNoSave, PLAYER_PED)
        if okC and car then
            local okM, mdl = pcall(getCarModel, car)
            if okM and mdl then return vehNames[mdl] or "служебный транспорт" end
        end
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
    local lines = splitLines(tostring(text or ""))
    params = params or {}
    lua_thread.create(function()
        busy, cancelFlag = true, false
        rpStep, rpTotal = 0, #lines
        local sp = SMART.stepPause
        sp.active, sp.resume, sp.hint = false, false, ""
        for idx, line in ipairs(lines) do
            if cancelFlag then break end
            rpStep = idx
            local trimL = line:match("^%s*(.-)%s*$") or ""
            local waitMs = trimL:match("^{wait:(%d+)}$")
            local pauseHint = trimL:match("^{pause:(.*)}$")
            if waitMs then
                local ms = math.max(100, math.min(15000, tonumber(waitMs) or 1000))
                wait(ms)
            elseif trimL == "{pause}" or pauseHint ~= nil then
                sp.active = true
                sp.resume = false
                sp.hint = (pauseHint or ""):gsub("^%s+", ""):gsub("%s+$", "")
                sp.cmdName = tostring(params._cmd or "")
                sp.step = idx
                sp.total = #lines
                sp.openedAt = os.clock()
                local pMsg = (#sp.hint > 0) and sp.hint or "Нажми Enter или «Продолжить» для следующего шага"
                notify("Пауза отыгровки", pMsg, "info", 3.5)
                while sp.active and not sp.resume and not cancelFlag do
                    wait(25)
                end
                sp.active = false
                sp.resume = false
                if cancelFlag then break end
            elseif trimL == "{siren}" then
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
                pcall(sampSendChat, u8:decode(sentU8))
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
                    local tDet = sentU8:gsub("^/writeticket%s+%d+%s*", "")
                    if recNick and SMART.record then SMART.record(recNick, "Штраф", tDet) end
                elseif sentU8:match("^/su%s") then
                    patrol.wanteds = patrol.wanteds + 1
                    addLog("Розыск: " .. sentU8)
                    local sDet = sentU8:gsub("^/su%s+%d+%s*", "")
                    if recNick and SMART.record then SMART.record(recNick, "Розыск", sDet) end
                elseif sentU8:match("^/z%s+(%d+)") then
                    local zid = tonumber(sentU8:match("^/z%s+(%d+)"))
                    trackZTimer(zid)
                    if recNick and SMART.record then SMART.record(recNick, "Метка /z", "Активное преследование") end
                end
                if sentU8:sub(1, 1) == "/" and SMART.ctxOnCommand then
                    pcall(SMART.ctxOnCommand, sentU8)
                end
                wait(settings.delayMs)
            end
        end
        sp.active, sp.resume = false, false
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
    p._cmd = a.cmd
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
    local p = { id = tostring(st.id), number = tostring(numBuf[0]), arg = ffi.string(argBuf), _expectedNick = st.nick, _cmd = a.cmd }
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

    function RPCHAT.isInternalSend()
        return internalSend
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
        setClipboardText(u8:decode(txt))
        notify("Шаблон жалобы скопирован", "Данные об оффнувшейся цели в буфере (Ctrl+V)", "ok", 4.0)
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

    local AS_CD_HINTS = {
        lowerCP(u8:decode("подожд")), lowerCP(u8:decode("секунд")),
        lowerCP(u8:decode("флуд")),   lowerCP(u8:decode("не так быстро")),
    }

    local function isDriverNow()
        if not isCharInAnyCar(PLAYER_PED) then return false, nil end
        local car = storeCarCharIsInNoSave(PLAYER_PED)
        if not car then return false, nil end
        local ok, drv = pcall(getDriverOfCar, car)
        if ok and drv == PLAYER_PED then return true, car end
        return false, nil
    end

    local function sendAutoSportStyle(as, now)
        local cd = as.cooldown or 3.6
        if (now - (as.lastSentAt or 0)) < cd then return false end
        as.ts = now
        as.lastSentAt = now
        as.nextTryAt = 0
        SMART.lastSendTime = now
        sampSendChat("/style")
        return true
    end

    function SMART.tickAutoSport(now)
        local as = SMART.autoSport
        local cd = as.cooldown or 3.6
        local drv, car = isDriverNow()
        if not drv then
            as.lastCar, as.enterCar, as.pending = nil, nil, false
            as.nextTryAt, as.tries = 0, 0
            return
        end
        if car ~= as.lastCar then
            as.lastCar = car
            as.pending = false
            as.tries = 0
            as.nextTryAt = 0
            if settings.autoSport then
                as.enterCar = car
                as.enterAt = math.max(now + 0.90, (as.lastSentAt or 0) + cd)
            end
        end
        -- Первая отправка /style после посадки за руль (с учётом 3.6с кулдауна)
        if as.enterCar and as.enterCar == car and now >= as.enterAt and now >= (as.lastSentAt or 0) + cd then
            if settings.autoSport and not busy and not sampIsDialogActive() and not sampIsChatInputActive() then
                as.enterCar = nil
                as.pending = true
                as.tries = 1
                sendAutoSportStyle(as, now)
            end
        end
        -- Запланированный повтор (Comfort -> Sport) строго не раньше 3.6с
        if as.pending and (as.nextTryAt or 0) > 0 and now >= as.nextTryAt and now >= (as.lastSentAt or 0) + cd then
            if settings.autoSport and not busy and not sampIsDialogActive() and not sampIsChatInputActive() then
                as.tries = (as.tries or 1) + 1
                sendAutoSportStyle(as, now)
            end
        end
        -- Сброс ожидания, если ответ от сервера так и не пришёл
        if as.pending then
            if (as.nextTryAt or 0) == 0 and (now - (as.ts or 0)) > 5.0 then
                as.pending = false
            elseif (now - (as.ts or 0)) > 16.0 then
                as.pending = false
                as.nextTryAt = 0
            end
        end
    end

    function SMART.onAutoSportMsg(lowCP)
        local as = SMART.autoSport
        if not as.pending then return end
        local now = os.clock()
        local cd = as.cooldown or 3.6
        if (as.nextTryAt or 0) == 0 and (now - (as.ts or 0)) > 5.0 then return end
        if lowCP:find("sport", 1, true) or lowCP:find(AS_SPORT, 1, true) then
            as.pending = false
            as.nextTryAt = 0
            notify("Auto-Sport", "Режим езды Sport включён", "ok", 2.5)
            return
        end
        if lowCP:find("comfort", 1, true) or lowCP:find(AS_COMFORT, 1, true) then
            if (as.tries or 1) < 3 then
                as.nextTryAt = math.max(now + cd, (as.lastSentAt or 0) + cd)
                as.ts = now
            else
                as.pending = false
                as.nextTryAt = 0
            end
            return
        end
        for _, cp in ipairs(AS_CD_HINTS) do
            if lowCP:find(cp, 1, true) then
                if (as.tries or 1) < 3 then
                    as.nextTryAt = math.max(now + cd, (as.lastSentAt or 0) + cd)
                    as.ts = now
                else
                    as.pending = false
                    as.nextTryAt = 0
                end
                return
            end
        end
        for _, ep in ipairs(AS_ERRS) do
            if lowCP:find(ep, 1, true) then
                as.pending = false
                as.nextTryAt = 0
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
                notify("Авто /find", "Сначала выбери цель (ПКМ, ID или /afind [id])", "warn", 3.5)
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
        notify("Авто /find ВКЛ", string.format("%s [%d] — обновление каждые %d сек", nick, id, math.max(4, settings.autoFindSec or 7)), "ok", 4.0)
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
    local ok, res = pcall(function()
        local mode, out, hint = RPCHAT.processChat(msg)
        if mode == "ic" and out ~= msg then
            return { out }
        elseif mode == "cmd" then
            if hint then notify("RP-чат (" .. hint .. ")", u8(out):sub(1, 70), "info", 2.5) end
            RPCHAT.sendRedirected(out)
            return false
        end
    end)
    if ok then return res end
end

function sampev.onSendCommand(cmd)
    local ok, res = pcall(function()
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
            if settings.depSafe and not RPCHAT.isInternalSend() then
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
                        -- Проверка на случайную английскую раскладку (исключая термины CODE/FBI/SWAT/LSPD/ID)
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

        -- Умный контекстный помощник отслеживает реальные действия игрока
        if SMART.ctxOnCommand then pcall(SMART.ctxOnCommand, u8(cur)) end

        -- Умное RP-форматирование команд (/me, /do, /todo, /try, /s, /m, /r, /d, /w)
        cur = RPCHAT.processCommand(cur)
        if cur ~= cmd then
            return { cur }
        end
    end)
    if ok then return res end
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
    local ok, res = pcall(function()
        if type(text) ~= "string" then return end
        local cleanCP = stripColors(text)
        local low = lowerCP(cleanCP)
        SMART.onAutoSportMsg(low)
        if SMART.onAutoFindMsg(low) == false then return false end
        if SMART.checkNavBackup then SMART.checkNavBackup(cleanCP, low) end
        if SMART.ctxOnServerMessage then SMART.ctxOnServerMessage(cleanCP, low) end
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
                notify("Запрос розыска в /r", string.format("ID %d (%d*) %s\n[Alt+Y] Выдать розыск", radioReq.id, radioReq.lvl, reason), "warn", 10.0)
                return
            end
        end

        -- 2. Тревога / запрос подкрепления (CODE 0 / срочно нужна помощь)
        if low:find("code 0", 1, true) or low:find(PAT.code0, 1, true) or low:find(PAT.help, 1, true) then
            notify("ТРЕВОГА В РАЦИИ!", u8(cleanCP):sub(1, 90), "alert", 6.5)
        end
    end)
    if ok then return res end
end

function sampev.onShowDialog(dialogId, style, title, btn1, btn2, text)
    pcall(function()
        local sf = SMART.statsFill
        if not sf or not sf.waiting then return end
        if (os.clock() - (sf.startedAt or 0)) > 8.0 then
            sf.waiting = false
            return
        end
        if SMART.parseStatsDialog then
            local okFill = SMART.parseStatsDialog(title or "", text or "")
            if okFill then
                sf.waiting = false
            end
        end
    end)
end

-- =====================================================================
-- ИНИЦИАЛИЗАЦИЯ MIMGUI
-- =====================================================================
imgui.OnInitialize(function()
    pcall(function() imgui.GetIO().IniFilename = nil end)

    pcall(function()
        local fDir = getFolderPath and getFolderPath(0x14) or ""
        local fontPath = (#fDir > 0) and (fDir .. "\\trebucbd.ttf") or (ROOT .. "\\lib\\Trebucbd.ttf")
        if not doesFileExist(fontPath) then fontPath = ROOT .. "\\lib\\Trebucbd.ttf" end
        local fonts = imgui.GetIO().Fonts
        local cyrRanges = fonts:GetGlyphRangesCyrillic()

        if fa and fa.get_font_data_base85 then
            local cfg = imgui.ImFontConfig()
            cfg.MergeMode = true
            cfg.PixelSnapH = true
            cfg.GlyphMinAdvanceX = 14.0
            local iconRanges = imgui.new.ImWchar[3](0xe005, 0xf8ff, 0)
            fonts:AddFontFromMemoryCompressedBase85TTF(fa.get_font_data_base85("solid"), 13.5, cfg, iconRanges)

            if doesFileExist(fontPath) then
                fontBig = fonts:AddFontFromFileTTF(fontPath, 18.0, nil, cyrRanges)
                local cfg2 = imgui.ImFontConfig()
                cfg2.MergeMode = true
                cfg2.PixelSnapH = true
                cfg2.GlyphMinAdvanceX = 16.0
                fonts:AddFontFromMemoryCompressedBase85TTF(fa.get_font_data_base85("solid"), 16.5, cfg2, iconRanges)
            end
        elseif doesFileExist(fontPath) then
            fontBig = fonts:AddFontFromFileTTF(fontPath, 18.0, nil, cyrRanges)
        end
    end)

    pcall(function()
        local st = imgui.GetStyle()
        st.WindowRounding = 12
        st.ChildRounding = 9
        st.FrameRounding = 7
        st.GrabRounding = 6
        st.ScrollbarRounding = 6
        st.ScrollbarSize = 10
        st.ItemSpacing = imgui.ImVec2(8, 7)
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
        st.Colors[imgui.Col.Separator]      = imgui.ImVec4(0.22, 0.30, 0.46, 0.45)
        st.Colors[imgui.Col.ScrollbarBg]    = imgui.ImVec4(0.06, 0.08, 0.12, 0.60)
    end)
    SMART.imguiReady = true
    pcall(applyTheme)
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
    local pdir = ROOT .. "\\PoliceHelper"
    if not doesDirectoryExist(pdir) then createDirectory(pdir) end
    if not doesDirectoryExist(BG_DIR) then createDirectory(BG_DIR) end
    local readme = BG_DIR .. "README.txt"
    if not doesFileExist(readme) then
        local f = io.open(readme, "w")
        if f then
            f:write("PoliceHelper — Свои гифки и обои для фона\n\n")
            f:write("Просто положи сюда любой .gif, .png, .jpg или .bmp файл\n")
            f:write("(или папку с кадрами 001.png, 002.png, ...).\n")
            f:write("Затем в PoliceHelper открой:\n")
            f:write("  Настройки -> Интерфейс и Дизайн -> Анимированный фон -> Своя GIF / картинка\n")
            f:write("и нажми «Обновить список».\n")
            f:close()
        end
    end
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
    if #data > 8 * 1024 * 1024 then return nil, "GIF слишком большой (>8 МБ)" end
    local sig = data:sub(1, 6)
    if sig ~= "GIF87a" and sig ~= "GIF89a" then return nil, "Неверный заголовок GIF" end

    local sw = u16le(data, 7)
    local sh = u16le(data, 9)
    if sw <= 0 or sh <= 0 or sw > 2048 or sh > 2048 or (sw * sh) > 4000000 then return nil, "Некорректный размер GIF" end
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
    if not SMART.imguiReady or not menuOpen[0] or (settings.bgAnimMode or 0) ~= 6 then return end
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
            local h, en = findFirstFile(full .. "\\*")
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
        customBg.w, customBg.h = readImageDims(full .. "\\" .. list[1])
        local lim = math.min(#list, 90)
        for i = 1, lim do
            local ok, tex = pcall(imgui.CreateTextureFromFile, full .. "\\" .. list[i])
            if ok and tex then
                customBg.frames[#customBg.frames + 1] = tex
                customBg.delays[#customBg.delays + 1] = 0.05
            end
        end
        customBg.info = string.format("%d кадров (папка)", #customBg.frames)
        if #customBg.frames == 0 then customBg.err = "Не удалось загрузить кадры" end
    elseif doesFileExist(full) then
        if fname:lower():match("%.gif$") then
            local okDec, bufs, dels, ow, oh = pcall(decodeGifToBmpBuffers, full, 85, 420)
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
    for i = 1, 22 do
        BG_FLAMES[i] = {
            x = (i - 0.5) / 22 + (rnd() - 0.5) * 0.03,
            w = 0.045 + rnd() * 0.050,
            h = 0.17 + rnd() * 0.22,
            sp = 1.6 + rnd() * 1.9,
            ph = rnd() * 6.283,
            curl = (rnd() - 0.5) * 0.055,
            tall = (i % 3 == 0)
        }
    end
    for i = 1, 48 do
        BG_EMBERS[i] = {
            x = rnd(), y0 = rnd(),
            sp = 0.08 + rnd() * 0.18,
            sway = 0.8 + rnd() * 1.8,
            ph = rnd() * 6.283,
            r = 1.1 + rnd() * 2.2,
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
    -- Двойной ритмичный стробоскоп мигалок (wig-wag)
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
    -- Градиентное свечение огней с левого и правого краёв
    dl:AddRectFilledMultiColor(wp, imgui.ImVec2(wp.x + ws.x, wp.y + ws.y),
        colU32(c1.x, c1.y, c1.z, alpha * 0.42 * p1), colU32(c2.x, c2.y, c2.z, alpha * 0.42 * p2),
        colU32(c2.x, c2.y, c2.z, alpha * 0.22 * p2), colU32(c1.x, c1.y, c1.z, alpha * 0.22 * p1))

    -- Два объёмных прожектора мигалок
    local lx1 = wp.x + ws.x * (0.20 + 0.05 * math.sin(t * 0.6))
    local ly1 = wp.y + ws.y * 0.24
    local lx2 = wp.x + ws.x * (0.80 - 0.05 * math.cos(t * 0.6))
    local ly2 = wp.y + ws.y * 0.24
    for k = 4, 1, -1 do
        local rad = 36 * k
        dl:AddCircleFilled(imgui.ImVec2(lx1, ly1), rad, colU32(c1.x, c1.y, c1.z, alpha * 0.10 * p1), 24)
        dl:AddCircleFilled(imgui.ImVec2(lx2, ly2), rad, colU32(c2.x, c2.y, c2.z, alpha * 0.10 * p2), 24)
    end

    -- Мягкие переливающиеся боке-огни ночного города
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
    -- Переливающееся ночное небо над городом
    dl:AddRectFilledMultiColor(wp, imgui.ImVec2(wp.x + ws.x, horizY),
        colU32(0.02, 0.03, 0.08, alpha * 0.85), colU32(0.03, 0.03, 0.09, alpha * 0.85),
        colU32(c2.x * 0.7, c2.y * 0.7, c2.z * 0.7, alpha * (0.28 + 0.18 * (1 - wave))),
        colU32(c1.x * 0.7, c1.y * 0.7, c1.z * 0.7, alpha * (0.28 + 0.18 * wave)))
    -- Тёмная нижняя трасса / отражение
    dl:AddRectFilledMultiColor(imgui.ImVec2(wp.x, horizY), imgui.ImVec2(wp.x + ws.x, wp.y + ws.y),
        colU32(0.02, 0.03, 0.06, alpha * 0.92), colU32(0.02, 0.03, 0.06, alpha * 0.92),
        colU32(0.01, 0.015, 0.03, alpha * 0.95), colU32(0.01, 0.015, 0.03, alpha * 0.95))

    -- Пролетающий полицейский вертолёт (Air Unit) с покачивающимся лучом прожектора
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
    local hStrobe = ((t * 3.0) % 1.0) < 0.22
    if hStrobe then
        dl:AddCircleFilled(imgui.ImVec2(hx + 5, hy), 2.8, colU32(1.0, 0.22, 0.28, alpha * 0.95), 8)
    end

    -- Силуэт небоскрёбов Лос-Сантоса + горящие окна + авиамаячки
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
        -- Окна (разрежённые, без перегрузки)
        local padX = (x2 - x1) / (b.winCols + 1)
        local padY = (horizY - y1) / (b.winRows + 1)
        for r = 1, b.winRows, 2 do
            for c = 1, b.winCols do
                local hsh = (b.seed + r * 31 + c * 17) % 11
                if hsh < 4 then
                    local wx = x1 + c * padX
                    local wy = y1 + r * padY
                    local warm = (hsh == 0)
                    local wc = warm and colU32(1.0, 0.86, 0.54, alpha * 0.45) or colU32(c1.x * 0.7 + 0.3, c1.y * 0.7 + 0.3, c1.z * 0.7 + 0.3, alpha * 0.38)
                    dl:AddRectFilled(imgui.ImVec2(wx - 1.5, wy - 1.5), imgui.ImVec2(wx + 1.5, wy + 1.5), wc, 0)
                end
            end
        end
    end

    -- Огни ночного трафика внизу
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

    -- Тактическая сетка
    local gridCol = colU32(rc.x, rc.y, rc.z, alpha * 0.13)
    local step = 48
    for x = wp.x, wp.x + ws.x, step do
        dl:AddLine(imgui.ImVec2(x, wp.y), imgui.ImVec2(x, wp.y + ws.y), gridCol, 1.0)
    end
    for y = wp.y, wp.y + ws.y, step do
        dl:AddLine(imgui.ImVec2(wp.x, y), imgui.ImVec2(wp.x + ws.x, y), gridCol, 1.0)
    end

    -- 4 концентрических кольца радара + оси
    for ring = 1, 4 do
        dl:AddCircle(imgui.ImVec2(cx, cy), maxR * (ring / 4), colU32(rc.x, rc.y, rc.z, alpha * 0.30), 48, 1.1)
    end
    dl:AddLine(imgui.ImVec2(cx - maxR, cy), imgui.ImVec2(cx + maxR, cy), colU32(rc.x, rc.y, rc.z, alpha * 0.25), 1.0)
    dl:AddLine(imgui.ImVec2(cx, cy - maxR), imgui.ImVec2(cx, cy + maxR), colU32(rc.x, rc.y, rc.z, alpha * 0.25), 1.0)

    -- Вращающийся сканирующий луч со шлейфом (10 сегментов)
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

    -- Метки юнитов и целей (вспыхивают при прохождении луча!)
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
    -- Обочины и полосы автострады
    local roadCol = colU32(gL.x, gL.y, gL.z, alpha * 0.48)
    for _, lane in ipairs({ -3.2, -1.6, 1.6, 3.2 }) do
        dl:AddLine(imgui.ImVec2(cx + lane * ws.x * 0.025, horizY), imgui.ImVec2(cx + lane * ws.x * 0.16, botY), roadCol, (math.abs(lane) > 2) and 1.6 or 1.0)
    end
    -- Бегущая центральная пунктирная разметка
    for i = 0, 8 do
        local f0 = ((i + (t * 1.4 % 1.0)) / 9)
        local f1 = math.min(1.0, f0 + 0.055)
        local y0 = horizY + (f0 * f0) * (botY - horizY)
        local y1 = horizY + (f1 * f1) * (botY - horizY)
        dl:AddLine(imgui.ImVec2(cx, y0), imgui.ImVec2(cx, y1), colU32(1.0, 0.86, 0.42, alpha * (0.25 + 0.70 * f0)), 1.5 + f0 * 2.5)
    end
    -- Поперечные световые линии перспективы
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

    -- Чёрный верх -> тёмно-багровое тёплое зарево внизу
    dl:AddRectFilledMultiColor(wp, imgui.ImVec2(wp.x + ws.x, midY),
        colU32(0.01, 0.005, 0.005, alpha * 0.96), colU32(0.01, 0.005, 0.005, alpha * 0.96),
        colU32(cOut.x * 0.22, cOut.y * 0.14, cOut.z * 0.12, alpha * 0.92),
        colU32(cOut.x * 0.22, cOut.y * 0.14, cOut.z * 0.12, alpha * 0.92))
    dl:AddRectFilledMultiColor(imgui.ImVec2(wp.x, midY), imgui.ImVec2(wp.x + ws.x, botY),
        colU32(cOut.x * 0.22, cOut.y * 0.14, cOut.z * 0.12, alpha * 0.92),
        colU32(cOut.x * 0.22, cOut.y * 0.14, cOut.z * 0.12, alpha * 0.92),
        colU32(cMid.x * 0.72, cMid.y * 0.45, cMid.z * 0.18, alpha * 0.88 * glowPulse),
        colU32(cMid.x * 0.72, cMid.y * 0.45, cMid.z * 0.18, alpha * 0.88 * glowPulse))

    -- Мягкое объёмное свечение жара по нижнему краю
    for i = 0, 5 do
        local gx = wp.x + ws.x * (i / 5)
        dl:AddCircleFilled(imgui.ImVec2(gx, botY + 12), ws.y * 0.28, colU32(cOut.x, cOut.y, cOut.z, alpha * 0.16 * glowPulse), 24)
    end

    -- Искры и летящие угольки, поднимающиеся вверх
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

    -- 3 слоя живых вьющихся языков пламени снизу (внешний красный -> средний оранжевый -> горячее жёлтое ядро)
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
        -- Внешнее алое пламя
        drawFlameTongue(fx, fw * 1.15, fh * 1.08, swa * 1.15, colU32(cOut.x, cOut.y, cOut.z, alpha * 0.44))
        -- Среднее ярко-оранжевое пламя
        drawFlameTongue(fx + swa * 0.08, fw * 0.78, fh * 0.80, swa * 0.90, colU32(cMid.x, cMid.y, cMid.z, alpha * 0.62))
        -- Горячее золотистое ядро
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
    local barCol = (st.status == "online" and C_OK)
        or (st.status == "online_far" and C_GOLD)
        or ((st.status == "offline" or st.status == "swapped") and C_BAD)
        or C_DIM
    local cardBg = (st.status == "offline" or st.status == "swapped")
        and imgui.ImVec4(0.24, 0.08, 0.10, 0.88) or C_BG_CARD

    imgui.PushStyleColor(imgui.Col.ChildBg, cardBg)
    imgui.PushStyleColor(imgui.Col.Border, (st.status == "offline" or st.status == "swapped") and C_BAD or C_BORDER)
    imgui.BeginChild("##ph_topbar", imgui.ImVec2(0, 68), true, imgui.WindowFlags.NoScrollbar)

    local dl = imgui.GetWindowDrawList()
    local wp = imgui.GetWindowPos()
    local wh = imgui.GetWindowHeight()
    dl:AddRectFilled(imgui.ImVec2(wp.x + 2, wp.y + 6), imgui.ImVec2(wp.x + 6, wp.y + wh - 6), imgui.GetColorU32Vec4(barCol), 3)

    imgui.SetCursorPos(imgui.ImVec2(16, 8))
    if st.status == "online" or st.status == "online_far" then
        local info = st.info
        pushFontBig()
        imgui.TextColored(C_TEXT, ic("CROSSHAIRS") .. st.nick .. " [" .. st.id .. "]")
        popFontBig()
        imgui.SameLine()
        imgui.SetCursorPosY(11)
        imgui.TextColored(barCol, "● " .. st.shortBadge)
        local dos = SMART.get(st.nick)
        if dos and (dos.count or 0) > 0 then
            imgui.SameLine()
            imgui.TextColored(C_WARN, string.format("[MDT: %d наруш.]", dos.count))
            if imgui.IsItemHovered() then
                local tip = "История MDT (" .. st.nick .. "):\n" .. table.concat(dos.events or {}, "\n")
                if dos.note and #dos.note > 0 then tip = tip .. "\nЗаметка: " .. dos.note end
                imgui.SetTooltip(tip)
            end
        end

        imgui.SetCursorPos(imgui.ImVec2(16, 38))
        if info and info.inStream then
            local place = info.inCar and (ic("CAR") .. "в транспорте") or (ic("USERS") .. "пешком")
            imgui.TextColored(C_ACCENT_LT, "LVL " .. info.score)
            imgui.SameLine()
            imgui.TextColored(C_DIM, string.format("• %d ms  |  HP %d  |  AP %d  |  %s", info.ping, info.hp, info.ap, place))
        else
            imgui.TextColored(C_GOLD, "Игрок в игре, но вне зоны стрима (дистанция неизвестна)")
        end
    elseif st.status == "offline" then
        pushFontBig()
        imgui.TextColored(C_BAD, "✕ ВЫШЕЛ ИЗ ИГРЫ: " .. (st.lockedNick ~= "" and (st.lockedNick .. " ") or "") .. "[" .. st.id .. "]")
        popFontBig()
        imgui.SetCursorPos(imgui.ImVec2(16, 38))
        imgui.TextColored(C_WARN, "Розыск и штраф заблокированы.")
        imgui.SameLine()
        if imgui.SmallButton(ic("COPY") .. "Жалоба (Офф)##offrep") then
            SMART.copyOffReport(st.lockedNick, st.id)
        end
    elseif st.status == "swapped" then
        pushFontBig()
        imgui.TextColored(C_BAD, "⚠ ID [" .. st.id .. "] ЗАНЯЛ ДРУГОЙ ИГРОК!")
        popFontBig()
        imgui.SetCursorPos(imgui.ImVec2(16, 38))
        imgui.TextColored(C_WARN, "Был: " .. st.lockedNick .. "  ->  Сейчас: " .. st.nick)
        imgui.SameLine()
        if imgui.SmallButton("Принять " .. st.nick .. "##acptswap") then
            setTarget(st.id)
        end
    else
        pushFontBig()
        imgui.TextColored(C_DIM, ic("CROSSHAIRS") .. "Цель не выбрана")
        popFontBig()
        imgui.SetCursorPos(imgui.ImVec2(16, 38))
        imgui.TextColored(C_DIM, "Наведи ПКМ на игрока, введи ID справа или нажми «Ближайший»")
    end

    local w = imgui.GetWindowWidth()
    imgui.SetCursorPos(imgui.ImVec2(math.max(12, w - 324), 18))
    imgui.PushItemWidth(64)
    if imgui.InputInt("##tgtid", targetId, 0, 0) then
        setTarget(targetId[0])
    end
    imgui.PopItemWidth()
    imgui.SameLine(0, 4)
    local afAct = SMART.autoFind.active
    imgui.PushStyleColor(imgui.Col.Button, afAct and imgui.ImVec4(0.68, 0.24, 0.16, 0.94) or C_BTN)
    if imgui.Button(ic("LOCATION_DOT") .. (afAct and "Стоп /find" or "Авто /find") .. "##tbaf", imgui.ImVec2(96, 30)) then
        SMART.toggleAutoFind()
    end
    imgui.PopStyleColor(1)
    if imgui.IsItemHovered() then imgui.SetTooltip("Авто-пробив /find по цели (или /pfind [id])") end
    imgui.SameLine(0, 4)
    if imgui.Button(ic("CROSSHAIRS") .. "Ближайший", imgui.ImVec2(110, 30)) then
        setTarget(nearestPlayer(15))
    end
    imgui.SameLine(0, 4)
    if imgui.Button((icOnly("ROTATE_LEFT") ~= "" and icOnly("ROTATE_LEFT") or "C") .. "##clrtgt", imgui.ImVec2(30, 30)) then
        setTarget(-1)
    end
    if imgui.IsItemHovered() then imgui.SetTooltip("Сбросить цель") end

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
    if hovered and (settings.gradMode or 0) > 0 then
        drawGradientRect(dl, imgui.ImVec2(pos.x + 6, pMax.y - 2.5), imgui.ImVec2(pMax.x - 6, pMax.y), false, 0.95)
    end
    if a.fast then
        dl:AddRectFilled(imgui.ImVec2(pos.x + 1, pos.y + 10), imgui.ImVec2(pos.x + 3.5, pMax.y - 10), imgui.GetColorU32Vec4(C_ACCENT), 2)
    end

    dl:PushClipRect(imgui.ImVec2(pos.x + 6, pos.y + 2), imgui.ImVec2(pMax.x - 6, pMax.y - 2), true)
    dl:AddText(imgui.ImVec2(pos.x + 12, pos.y + 8), imgui.GetColorU32Vec4(C_TEXT), SMART.actIconStr(a) .. a.desc)
    local sub = "/" .. a.cmd .. ((a.args and #a.args > 0) and (" " .. a.args) or "")
    dl:AddText(imgui.ImVec2(pos.x + 12, pos.y + 29), imgui.GetColorU32Vec4(C_DIM), sub)

    local rightBadge = ""
    local rightCol = C_DIM
    if a.hotkey and a.hotkey.key and a.hotkey.key ~= 0 then
        rightBadge = "[" .. formatHotkey(a.hotkey) .. "]"
        rightCol = C_ACCENT_LT
    elseif a.fast then
        rightBadge = "ПКМ"
        rightCol = C_GOLD
    elseif activeActionCat == "all" then
        rightBadge = catLabel(a.cat)
        rightCol = C_DIM
    end
    if #rightBadge > 0 then
        local bw = imgui.CalcTextSize(rightBadge).x
        dl:AddText(imgui.ImVec2(pMax.x - bw - 10, pos.y + 29), imgui.GetColorU32Vec4(rightCol), rightBadge)
    end
    dl:PopClipRect()

    if hovered then
        local hkTip = (a.hotkey and a.hotkey.key) and ("\nКлавиша: " .. formatHotkey(a.hotkey)) or ""
        imgui.SetTooltip(a.desc .. " (/" .. a.cmd .. ")  [" .. catLabel(a.cat) .. "]" .. hkTip .. "\n\n" .. a.text)
    end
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
        setClipboardText(u8:decode(report))
        notify("Отчёт скопирован", "Вставь через Ctrl+V на форум или в Discord", "ok", 3.5)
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
    if imgui.IsItemHovered() then imgui.SetTooltip("Подтверждение перед отправкой + блокировка случайного /d без тегов, с (( )) или на англ. раскладке") end
    imgui.SameLine()
    if imgui.Checkbox("Авто-тег /d##dat", ui.depAutoTag) then
        settings.depAutoTag = ui.depAutoTag[0]; save()
    end

    imgui.PushItemWidth(92)
    if imgui.InputTextWithHint("##depmy", "[ЛСПД]", setBuf.depMyTag, ffi.sizeof(setBuf.depMyTag)) then
        settings.depMyTag = ffi.string(setBuf.depMyTag); save()
    end
    imgui.PopItemWidth()
    if imgui.IsItemHovered() then imgui.SetTooltip("Свой тег (можно писать вручную: LSPD, ЛСПД, Террористы...)") end
    imgui.SameLine(0, 2)
    if imgui.Button("v##depmyp", imgui.ImVec2(20, 0)) then imgui.OpenPopup("##depmy_pop") end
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
    if imgui.IsItemHovered() then imgui.SetTooltip("Кому (можно писать вручную: МЮ, FBI, Террористы, Всем...)") end
    imgui.SameLine(0, 2)
    if imgui.Button("v##depdstp", imgui.ImVec2(20, 0)) then imgui.OpenPopup("##depdst_pop") end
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

    -- Живой предпросмотр итоговой строки в гос. волну
    local curDepTxt = ffi.string(depMsgBuf)
    local prevLine = SMART.depPending or formatDepMessage(#curDepTxt > 0 and curDepTxt or "...")
    imgui.TextColored(SMART.depPending and C_GOLD or C_DIM, "Итог: " .. prevLine)

    -- Полоса подтверждения при включённой Защите /d
    if SMART.depPending then
        imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.14, 0.56, 0.34, 0.95))
        if imgui.Button(ic("CHECK") .. "Подтвердить отправку в /d##depok", imgui.ImVec2(230, 24)) then
            local toSend = SMART.depPending
            SMART.depPending = nil
            depMsgBuf[0] = 0
            runText(toSend, { id = tostring(targetId[0]) })
        end
        imgui.PopStyleColor(1)
        imgui.SameLine()
        imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.62, 0.16, 0.22, 0.95))
        if imgui.Button(ic("XMARK") .. "Отмена##depno", imgui.ImVec2(95, 24)) then
            SMART.depPending = nil
        end
        imgui.PopStyleColor(1)
    end

    -- Быстрые фразы для /d (включая экстренный откат «Помехи»)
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
        if imgui.SmallButton("Выдать [Alt+Y]##rreqgo") then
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
-- ПИКЕР ИКОНОК + НАСТРОЙКА ФАСТ-МЕНЮ И PIE-МЕНЮ (ВНУТРИ SMART)
-- =====================================================================
do
    function SMART.drawIconBtn(popupId, curIcon, onPick, btnW)
        local glyph = (curIcon and curIcon ~= "") and icOnly(curIcon) or ""
        local lbl = (glyph ~= "" and glyph or "·") .. "##btn_" .. popupId
        if imgui.Button(lbl, imgui.ImVec2(btnW or 28, 0)) then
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
                if imgui.Button(bLbl, imgui.ImVec2(32, 28)) then
                    onPick(entry[1])
                    imgui.CloseCurrentPopup()
                end
                if isSel then imgui.PopStyleColor(1) end
                if imgui.IsItemHovered() then imgui.SetTooltip(entry[2] .. " (" .. entry[1] .. ")") end
                col = col + 1
                if col % 8 ~= 0 and idx < #SMART.ICON_CATALOG then imgui.SameLine(0, 4) end
            end
            imgui.EndPopup()
        end
    end

    function SMART.runPieItem(it)
        if not it then return end
        if it.kind == "builtin" then
            if it.id == "patrol_report" then
                runText("/r [{unit}] Патруль ({patrol_time}). Состав: " .. buildPatrolSquad() .. ". Район: {zone}, {status}.", {})
            elseif it.id == "r_104" then
                runText("/r [{unit}] 10-4, принял" .. settings.sex .. ".", {})
            elseif it.id == "r_1020" then
                runText("/r [{unit}] 10-20, район {zone}.", {})
            elseif it.id == "r_code4" then
                runText("/r [{unit}] район {zone}, CODE 4.", {})
            elseif it.id == "ctime" then
                runText("/me взглянул{sex} на наручные часы с гравировкой {tag}\n/time", {})
            elseif it.id == "toggle_pursuit" then
                SMART.togglePursuit()
            elseif it.id == "toggle_afind" then
                SMART.toggleAutoFind()
            elseif it.id == "open_uk" then
                activeTab = 2; menuOpen[0] = true
            elseif it.id == "open_pdd" then
                activeTab = 3; menuOpen[0] = true
            elseif it.id == "stop_rp" then
                cancelFlag = true
            elseif it.id == "open_menu" then
                menuOpen[0] = true
            end
        elseif it.cmd then
            local a = findAction(it.cmd)
            if a then runFromMenu(a) end
        end
    end

    function SMART.drawMenuSettings()
        local half = (imgui.GetContentRegionAvail().x - 8) / 2

        -- ЛЕВАЯ КОЛОНКА: БЫСТРОЕ МЕНЮ (ПКМ + Alt+Q)
        imgui.BeginChild("##setfastcfg", imgui.ImVec2(half, 0), true)
        imgui.TextColored(C_ACCENT_LT, ic("BOLT") .. "Быстрое меню (ПКМ + Alt+Q)")
        imgui.Separator()

        -- Собираем индексы активных быстрых действий в порядке их вывода
        local fastIdx = {}
        for i, a in ipairs(actions) do
            if a.fast then fastIdx[#fastIdx + 1] = i end
        end
        imgui.TextColored(C_DIM, string.format("Кнопок: %d (иконка — сменить, ^/v — порядок)", #fastIdx))

        imgui.BeginChild("##fastlistcfg", imgui.ImVec2(0, -34), true)
        for pos, ai in ipairs(fastIdx) do
            local a = actions[ai]
            if pos <= 9 then
                imgui.TextColored(C_GOLD, "[" .. pos .. "]")
            else
                imgui.TextColored(C_DIM, " · ")
            end
            imgui.SameLine(0, 4)
            SMART.drawIconBtn("fic_" .. ai, SMART.getActionIcon(a), function(newIc)
                a.icon = newIc; save()
            end, 26)
            imgui.SameLine(0, 6)
            local lbl = (a.desc or a.cmd or "")
            if #lbl > 24 then lbl = lbl:sub(1, 24) .. ".." end
            imgui.TextColored(C_TEXT, lbl)
            imgui.SameLine(imgui.GetWindowWidth() - 78)
            if pos > 1 then
                if imgui.SmallButton("^##fup" .. ai) then
                    local prevIdx = fastIdx[pos - 1]
                    actions[ai], actions[prevIdx] = actions[prevIdx], actions[ai]
                    save()
                end
            else
                imgui.Dummy(imgui.ImVec2(18, 0))
            end
            imgui.SameLine(0, 2)
            if pos < #fastIdx then
                if imgui.SmallButton("v##fdn" .. ai) then
                    local nextIdx = fastIdx[pos + 1]
                    actions[ai], actions[nextIdx] = actions[nextIdx], actions[ai]
                    save()
                end
            else
                imgui.Dummy(imgui.ImVec2(18, 0))
            end
            imgui.SameLine(0, 2)
            if imgui.SmallButton("X##fdel" .. ai) then
                a.fast = false; save()
            end
        end
        if #fastIdx == 0 then
            imgui.TextColored(C_DIM, "Список пуст — добавь действия кнопкой ниже.")
        end
        imgui.EndChild()

        if imgui.Button(ic("PLUS") .. "Добавить действие##addfast", imgui.ImVec2(half - 110, 26)) then
            imgui.OpenPopup("##addfast_pop")
        end
        if imgui.BeginPopup("##addfast_pop") then
            local anyAdded = false
            for i, a in ipairs(actions) do
                if not a.fast then
                    anyAdded = true
                    if imgui.Selectable(SMART.actIconStr(a) .. a.desc .. " (/" .. a.cmd .. ")##af" .. i) then
                        a.fast = true; save()
                    end
                end
            end
            if not anyAdded then imgui.TextColored(C_DIM, "Все действия уже в быстром меню!") end
            imgui.EndPopup()
        end
        imgui.SameLine()
        if imgui.Button("Сброс##rstfast", imgui.ImVec2(-1, 26)) then
            local defFast = {}
            for _, da in ipairs(DEFAULT_ACTIONS) do defFast[da.cmd] = da.fast end
            for _, a in ipairs(actions) do
                if defFast[a.cmd] ~= nil then a.fast = defFast[a.cmd] end
                a.icon = SMART.DEFAULT_ICON_BY_CMD[a.cmd] or a.icon
            end
            save(); notify("Фаст-меню", "Кнопки и иконки сброшены по умолчанию", "info", 2.5)
        end
        imgui.EndChild()

        imgui.SameLine()

        -- ПРАВАЯ КОЛОНКА: PIE-МЕНЮ (ТОЛЬКО СОСТАВ И СЕКТОРЫ — ВИД В «ГРАФИКЕ»)
        imgui.BeginChild("##setpiecfg", imgui.ImVec2(0, 0), true)
        imgui.TextColored(C_ACCENT_LT, ic("COMPASS") .. "Pie-меню (Секторы и пункты)")
        imgui.SameLine(imgui.GetWindowWidth() - 95)
        if imgui.SmallButton("Сброс Pie##rstpie") then
            SMART.resetPieDefaults(); save()
            notify("Pie-меню", "Секторы и иконки сброшены по умолчанию", "info", 2.5)
        end
        imgui.Separator()
        if imgui.Checkbox("Включить Pie-меню на колёсико (СКМ)##pietog", ui.pieMenu) then
            settings.pieMenu = ui.pieMenu[0]; save()
        end
        imgui.TextColored(C_DIM, "Цвета, размер и шрифт Pie → в Настройки → Графика")

        if #SMART.pieConfig == 0 then SMART.resetPieDefaults() end
        SMART.pieSelGrp = math.max(1, math.min(#SMART.pieConfig, SMART.pieSelGrp or 1))

        -- Выбор сектора / группы Pie-меню (с аккуратным переносом строк)
        imgui.TextColored(C_DIM, "Секторы (подменю):")
        local pMaxW, pCurW = imgui.GetContentRegionAvail().x, 0
        for gi, grp in ipairs(SMART.pieConfig) do
            local btnTxt = SMART.iconPrefix(grp.icon) .. grp.name
            local bw = imgui.CalcTextSize(btnTxt).x + 14
            if pCurW > 0 and (pCurW + bw) > pMaxW then pCurW = 0
            elseif pCurW > 0 then imgui.SameLine(0, 4) end
            pCurW = pCurW + bw + 4
            local sel = (SMART.pieSelGrp == gi)
            if sel then imgui.PushStyleColor(imgui.Col.Button, C_ACCENT) end
            if imgui.SmallButton(btnTxt .. "##pgrp" .. gi) then
                SMART.pieSelGrp = gi
                setString(SMART.pieGrpNameBuf, grp.name)
            end
            if sel then imgui.PopStyleColor(1) end
        end
        if #SMART.pieConfig < 8 then
            if pCurW > 0 and (pCurW + 28) <= pMaxW then imgui.SameLine(0, 4) end
            if imgui.SmallButton("+##addpgrp") then
                SMART.pieConfig[#SMART.pieConfig + 1] = { name = "Новый", icon = "STAR", items = {} }
                SMART.pieSelGrp = #SMART.pieConfig
                setString(SMART.pieGrpNameBuf, "Новый")
                save()
            end
        end

        local grp = SMART.pieConfig[SMART.pieSelGrp]
        if grp then
            if ffi.string(SMART.pieGrpNameBuf) ~= grp.name then
                setString(SMART.pieGrpNameBuf, grp.name)
            end
            imgui.Separator()
            SMART.drawIconBtn("pgrpic_" .. SMART.pieSelGrp, grp.icon, function(newIc)
                grp.icon = newIc; save()
            end, 28)
            imgui.SameLine(0, 6)
            imgui.PushItemWidth(imgui.GetContentRegionAvail().x - 86)
            if imgui.InputText("##pgrpname", SMART.pieGrpNameBuf, ffi.sizeof(SMART.pieGrpNameBuf)) then
                local nv = ffi.string(SMART.pieGrpNameBuf)
                if #nv > 0 then grp.name = nv; save() end
            end
            imgui.PopItemWidth()
            imgui.SameLine(0, 4)
            if SMART.pieSelGrp > 1 and imgui.SmallButton("<##pgl") then
                SMART.pieConfig[SMART.pieSelGrp], SMART.pieConfig[SMART.pieSelGrp - 1] = SMART.pieConfig[SMART.pieSelGrp - 1], SMART.pieConfig[SMART.pieSelGrp]
                SMART.pieSelGrp = SMART.pieSelGrp - 1; save()
            end
            imgui.SameLine(0, 2)
            if SMART.pieSelGrp < #SMART.pieConfig and imgui.SmallButton(">##pgr") then
                SMART.pieConfig[SMART.pieSelGrp], SMART.pieConfig[SMART.pieSelGrp + 1] = SMART.pieConfig[SMART.pieSelGrp + 1], SMART.pieConfig[SMART.pieSelGrp]
                SMART.pieSelGrp = SMART.pieSelGrp + 1; save()
            end
            imgui.SameLine(0, 2)
            if #SMART.pieConfig > 1 and imgui.SmallButton("X##pgdel") then
                table.remove(SMART.pieConfig, SMART.pieSelGrp)
                SMART.pieSelGrp = math.max(1, SMART.pieSelGrp - 1)
                save()
            end

            -- Пункты внутри выбранного сектора Pie-меню
            grp.items = grp.items or {}
            imgui.BeginChild("##pieitems", imgui.ImVec2(0, -34), true)
            for ii, it in ipairs(grp.items) do
                local a = (it.kind ~= "builtin" and it.cmd) and findAction(it.cmd) or nil
                local curIc = (it.icon ~= nil) and it.icon or (a and SMART.getActionIcon(a) or "BOLT")
                SMART.drawIconBtn("pitic_" .. SMART.pieSelGrp .. "_" .. ii, curIc, function(newIc)
                    it.icon = newIc; save()
                end, 26)
                imgui.SameLine(0, 6)
                local txt = it.label or (a and a.desc) or ("/" .. tostring(it.cmd or "?"))
                imgui.TextColored(C_TEXT, txt)
                imgui.SameLine(imgui.GetWindowWidth() - 78)
                if ii > 1 then
                    if imgui.SmallButton("^##piu" .. ii) then
                        grp.items[ii], grp.items[ii - 1] = grp.items[ii - 1], grp.items[ii]; save()
                    end
                else
                    imgui.Dummy(imgui.ImVec2(18, 0))
                end
                imgui.SameLine(0, 2)
                if ii < #grp.items then
                    if imgui.SmallButton("v##pid" .. ii) then
                        grp.items[ii], grp.items[ii + 1] = grp.items[ii + 1], grp.items[ii]; save()
                    end
                else
                    imgui.Dummy(imgui.ImVec2(18, 0))
                end
                imgui.SameLine(0, 2)
                if imgui.SmallButton("X##pix" .. ii) then
                    table.remove(grp.items, ii); save()
                    break
                end
            end
            if #grp.items == 0 then
                imgui.TextColored(C_DIM, "В этом секторе пока пусто — добавь пункт ниже.")
            end
            imgui.EndChild()

            if imgui.Button(ic("PLUS") .. "Добавить пункт в «" .. grp.name .. "»##addpit", imgui.ImVec2(-1, 26)) then
                imgui.OpenPopup("##addpie_pop")
            end
            if imgui.BeginPopup("##addpie_pop") then
                imgui.TextColored(C_ACCENT_LT, "Спец-действия:")
                for _, bi in ipairs(SMART.PIE_BUILTINS) do
                    if imgui.Selectable(ic(bi.icon) .. bi.label .. "##pbi_" .. bi.id) then
                        grp.items[#grp.items + 1] = { kind = "builtin", id = bi.id, label = bi.label, icon = bi.icon }
                        save()
                    end
                end
                imgui.Separator()
                imgui.TextColored(C_ACCENT_LT, "Твои бинды и команды:")
                for i, a in ipairs(actions) do
                    if imgui.Selectable(SMART.actIconStr(a) .. a.desc .. " (/" .. a.cmd .. ")##pac_" .. i) then
                        grp.items[#grp.items + 1] = { kind = "cmd", cmd = a.cmd, label = a.desc, icon = SMART.getActionIcon(a) }
                        save()
                    end
                end
                imgui.EndPopup()
            end
        end
        imgui.EndChild()
    end
end

-- =====================================================================
-- v5.0 МОДУЛИ (ВНУТРИ SMART — 0 НОВЫХ TOP-LEVEL LOCAL)
-- 1) Пошаговая пауза  2) Умный штурман /r,/d  3) Обмен конфигами LH5:
-- 4) Сборщик отчётов + скрины F9  5) Лидер-панель + Собеседование + /stats
-- =====================================================================
do
    -- ---------- 1. УПРАВЛЕНИЕ ПОШАГОВОЙ ПАУЗОЙ ----------
    function SMART.resumeStepPause()
        local sp = SMART.stepPause
        if sp and sp.active then
            sp.resume = true
            return true
        end
        return false
    end

    function SMART.cancelStepPause()
        local sp = SMART.stepPause
        cancelFlag = true
        if sp then
            sp.active = false
            sp.resume = false
        end
    end

    -- ---------- 2. УМНЫЙ ШТУРМАН (/r И /d ЗАПРОСЫ ПОДКРЕПЛЕНИЯ) ----------
    local NAV_KEYS = {}
    for _, w in ipairs({
        "code 3", "код 3", "подкреп", "подмог", "погоня",
        "10-20", "10-70", "помощь", "экстрен"
    }) do
        NAV_KEYS[#NAV_KEYS + 1] = lowerCP(u8:decode(w))
    end
    local NAV_CHANS = {}
    for _, w in ipairs({
        "[r]", "[d]", "раци", "департамент",
        "[лспд]", "[сфпд]", "[лвпд]", "[ркшд]", "[сват]", "[фбр]", "[мю]",
        "[lspd]", "[sfpd]", "[lvpd]", "[rcsd]", "[swat]", "[fbi]"
    }) do
        NAV_CHANS[#NAV_CHANS + 1] = lowerCP(u8:decode(w))
    end

    function SMART.checkNavBackup(cleanCP, lowCP)
        if settings.navAlert == false then return false end
        if type(cleanCP) ~= "string" or type(lowCP) ~= "string" then return false end

        local isChannel = false
        local chanLabel = "/r"
        for i, ck in ipairs(NAV_CHANS) do
            if lowCP:find(ck, 1, true) then
                isChannel = true
                if i == 2 or i == 4 then chanLabel = "/d" end
                break
            end
        end
        if not isChannel then return false end

        local matched = false
        for _, kw in ipairs(NAV_KEYS) do
            if lowCP:find(kw, 1, true) then matched = true; break end
        end
        if not matched and (lowCP:find("/bk", 1, true) or lowCP:find("%f[%a]bk%f[%A]")) then
            matched = true
        end
        if not matched then return false end

        local nick, pidStr = cleanCP:match("([%a%d_]+)%[(%d+)%]")
        if not nick then nick, pidStr = cleanCP:match("([%a%d_]+)%s*%((%d+)%)") end
        local pid = tonumber(pidStr) or tonumber(cleanCP:match("[Ii][Dd]%s*:?%s*(%d+)")) or -1
        if pid >= 0 and pid == myId() then return false end

        local nv = SMART.nav
        nv.active = true
        nv.nick = nick or (pid >= 0 and playerName(pid) or "Офицер")
        nv.id = pid
        nv.channel = chanLabel
        nv.text = u8(cleanCP):gsub("%s+", " "):sub(1, 140)
        nv.t = os.clock()
        nv.dur = 25.0
        return true
    end

    function SMART.acceptNavBackup()
        local nv = SMART.nav
        if not nv or not nv.active then return false end
        local pid = nv.id
        nv.active = false
        runText("/r 10-4, выезжаю на подмогу!", {})
        if pid and pid >= 0 then
            local af = SMART.autoFind
            if not (af.active and af.id == pid) then
                SMART.toggleAutoFind(pid)
            end
        end
        return true
    end

    -- ---------- 3. BASE64 + ОБМЕН КОНФИГАМИ (LH5:... И .JSON) ----------
    local B64_ALPHA = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local B64_DEC = {}
    for i = 1, 64 do B64_DEC[B64_ALPHA:byte(i)] = i - 1 end

    function SMART.b64enc(data)
        data = tostring(data or "")
        local out, o = {}, 0
        local len = #data
        local i = 1
        while i <= len do
            local a = data:byte(i) or 0
            local b = data:byte(i + 1)
            local c = data:byte(i + 2)
            local n = a * 65536 + (b or 0) * 256 + (c or 0)
            local c1 = math.floor(n / 262144) % 64 + 1
            local c2 = math.floor(n / 4096) % 64 + 1
            local c3 = math.floor(n / 64) % 64 + 1
            local c4 = (n % 64) + 1
            o = o + 1; out[o] = B64_ALPHA:sub(c1, c1)
            o = o + 1; out[o] = B64_ALPHA:sub(c2, c2)
            o = o + 1; out[o] = b and B64_ALPHA:sub(c3, c3) or "="
            o = o + 1; out[o] = c and B64_ALPHA:sub(c4, c4) or "="
            i = i + 3
        end
        return table.concat(out)
    end

    function SMART.b64dec(str)
        str = tostring(str or ""):gsub("%s+", "")
        if #str == 0 or (#str % 4) ~= 0 then return nil end
        local out, o = {}, 0
        local i, len = 1, #str
        while i <= len do
            local b1, b2, b3, b4 = str:byte(i, i + 3)
            local v1, v2 = B64_DEC[b1], B64_DEC[b2]
            if not v1 or not v2 then return nil end
            local pad3 = (b3 == 61)
            local pad4 = (b4 == 61)
            local v3 = pad3 and 0 or B64_DEC[b3]
            local v4 = pad4 and 0 or B64_DEC[b4]
            if not v3 or not v4 then return nil end
            local n = v1 * 262144 + v2 * 4096 + v3 * 64 + v4
            o = o + 1; out[o] = string.char(math.floor(n / 65536) % 256)
            if not pad3 then o = o + 1; out[o] = string.char(math.floor(n / 256) % 256) end
            if not pad4 then o = o + 1; out[o] = string.char(n % 256) end
            i = i + 4
        end
        return table.concat(out)
    end

    local GFX_KEYS = {
        "theme", "accentR", "accentG", "accentB", "bgR", "bgG", "bgB",
        "uiAlpha", "hudAlpha", "uiRounding", "uiScale", "uiBorder", "actionCols",
        "gradMode", "grad1R", "grad1G", "grad1B", "grad2R", "grad2G", "grad2B", "gradSpeed",
        "bgAnimMode", "bgAnimAlpha", "bgAnimSpeed", "bgCustomFile",
        "menuIcons", "fastNumbers",
        "pieScale", "pieBigFont", "pieAlpha", "pieGap", "pieCenterR", "pieUseTheme",
        "pieBgR", "pieBgG", "pieBgB", "pieHovR", "pieHovG", "pieHovB", "pieTxtR", "pieTxtG", "pieTxtB"
    }

    function SMART.exportConfigTable(opts)
        opts = opts or {}
        local cs = SMART.cfgShare
        local useAct = opts.actions;   if useAct == nil then useAct = cs.cbActions[0] end
        local usePie = opts.pie;       if usePie == nil then usePie = cs.cbPie[0] end
        local useDep = opts.dep;       if useDep == nil then useDep = cs.cbDep[0] end
        local useInt = opts.interview; if useInt == nil then useInt = cs.cbInterview[0] end
        local useGfx = opts.gfx;       if useGfx == nil then useGfx = cs.cbGfx[0] end

        local payload = { v = 5 }
        if useAct then payload.actions = actions end
        if usePie then payload.pie = SMART.pieConfig end
        if useDep then
            payload.dep = {
                depMyTag = settings.depMyTag, depDstTag = settings.depDstTag,
                depClosed = settings.depClosed, depAutoTag = settings.depAutoTag,
                depSafe = settings.depSafe, radio = radio
            }
        end
        if useInt then payload.interview = SMART.leader.cfg end
        if useGfx then
            local g = {}
            for _, k in ipairs(GFX_KEYS) do g[k] = settings[k] end
            payload.gfx = g
        end
        return payload
    end

    function SMART.exportConfigCode(opts)
        local payload = SMART.exportConfigTable(opts)
        local ok, js = pcall(cjson.encode, payload)
        if not ok or not js then return nil, "Ошибка кодирования JSON" end
        return "LH5:" .. SMART.b64enc(js)
    end

    function SMART.applyImportedConfig(data)
        if type(data) ~= "table" then return false, "Некорректный формат конфига" end
        if data.v ~= nil and tonumber(data.v) ~= 5 then
            return false, "Неподдерживаемая версия конфига: v" .. tostring(data.v)
        end
        local applied = {}
        if type(data.actions) == "table" and #data.actions > 0 then
            local valid = {}
            for _, a in ipairs(data.actions) do
                if type(a) == "table" and type(a.cmd) == "string" and #a.cmd > 0 then
                    valid[#valid + 1] = {
                        cmd = a.cmd, desc = tostring(a.desc or a.cmd), args = tostring(a.args or ""),
                        fast = a.fast == true, cat = tostring(a.cat or DEFAULT_CAT_BY_CMD[a.cmd] or "custom"),
                        icon = a.icon or SMART.DEFAULT_ICON_BY_CMD[a.cmd],
                        text = tostring(a.text or ""), hotkey = type(a.hotkey) == "table" and a.hotkey or nil
                    }
                end
            end
            if #valid > 0 then
                actions = valid
                registerCommands()
                applied[#applied + 1] = "Бинды (" .. #valid .. ")"
            end
        end
        if type(data.pie) == "table" and #data.pie > 0 then
            SMART.pieConfig = data.pie
            SMART.pieSelGrp = 1
            applied[#applied + 1] = "Pie-меню"
        end
        if type(data.dep) == "table" then
            if type(data.dep.depMyTag) == "string" then settings.depMyTag = data.dep.depMyTag end
            if type(data.dep.depDstTag) == "string" then settings.depDstTag = data.dep.depDstTag end
            if type(data.dep.depClosed) == "boolean" then settings.depClosed = data.dep.depClosed end
            if type(data.dep.depAutoTag) == "boolean" then settings.depAutoTag = data.dep.depAutoTag end
            if type(data.dep.depSafe) == "boolean" then settings.depSafe = data.dep.depSafe end
            if type(data.dep.radio) == "table" and #data.dep.radio > 0 then radio = data.dep.radio end
            applied[#applied + 1] = "Теги /d"
        end
        if type(data.interview) == "table" then
            if type(data.interview.main) == "table" and #data.interview.main > 0 then SMART.leader.cfg.main = data.interview.main end
            if type(data.interview.extra) == "table" and #data.interview.extra > 0 then SMART.leader.cfg.extra = data.interview.extra end
            if type(data.interview.refusals) == "table" and #data.interview.refusals > 0 then SMART.leader.cfg.refusals = data.interview.refusals end
            applied[#applied + 1] = "Собеседование"
        end
        if type(data.gfx) == "table" then
            for _, k in ipairs(GFX_KEYS) do
                local v = data.gfx[k]
                if v ~= nil and settings[k] ~= nil and type(v) == type(settings[k]) then
                    settings[k] = v
                end
            end
            applied[#applied + 1] = "Графика"
        end
        if #applied == 0 then
            return false, "В конфиге нет подходящих разделов"
        end
        syncUi()
        applyTheme()
        save()
        return true, "Импортировано: " .. table.concat(applied, ", ")
    end

    function SMART.importConfigCode(raw)
        local s = tostring(raw or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if #s == 0 then return false, "Вставь код LH5:... перед импортом" end
        local jsonStr = nil
        if s:sub(1, 4) == "LH5:" then
            jsonStr = SMART.b64dec(s:sub(5))
            if not jsonStr then return false, "Повреждённый Base64 код LH5:" end
        elseif s:sub(1, 1) == "{" then
            jsonStr = s
        else
            return false, "Код должен начинаться с LH5:"
        end
        local ok, data = pcall(cjson.decode, jsonStr)
        if not ok or type(data) ~= "table" then return false, "Ошибка разбора JSON в коде" end
        return SMART.applyImportedConfig(data)
    end

    function SMART.exportConfigFile(opts)
        local path = ROOT .. "\\config\\LukesHelper_export.json"
        local payload = SMART.exportConfigTable(opts)
        local okJ, js = pcall(cjson.encode, payload)
        if not okJ or not js then return false, "Ошибка JSON" end
        local okW = pcall(function()
            local dir = ROOT .. "\\config"
            if not doesDirectoryExist(dir) then createDirectory(dir) end
            local f = io.open(path, "w")
            if not f then error("open failed") end
            f:write(js)
            f:close()
        end)
        if not okW then return false, "Не удалось записать " .. path end
        return true, path
    end

    function SMART.importConfigFile()
        local path = ROOT .. "\\config\\LukesHelper_export.json"
        local okR, content = pcall(function()
            local f = io.open(path, "r")
            if not f then return nil end
            local c = f:read("*a"); f:close(); return c
        end)
        if not okR or not content or #content == 0 then
            return false, "Файл config\\LukesHelper_export.json не найден"
        end
        local okJ, data = pcall(cjson.decode, content)
        if not okJ or type(data) ~= "table" then return false, "Файл повреждён (неверный JSON)" end
        return SMART.applyImportedConfig(data)
    end

    function SMART.drawConfigShare()
        local cs = SMART.cfgShare
        local half = (imgui.GetContentRegionAvail().x - 8) / 2

        imgui.BeginChild("##cfgexp", imgui.ImVec2(half, 0), true)
        imgui.TextColored(C_ACCENT_LT, ic("SHARE_NODES") .. "Экспорт настроек (ПК <-> Android)")
        imgui.Separator()
        imgui.TextColored(C_DIM, "Выбери разделы для передачи другу или переноса:")
        imgui.Checkbox("Бинды и Редактор (actions)##cs_act", cs.cbActions)
        imgui.Checkbox("Фаст и Pie меню##cs_pie", cs.cbPie)
        imgui.Checkbox("Теги /d и шаблоны рации##cs_dep", cs.cbDep)
        imgui.Checkbox("Собеседование (вопросы и отказы)##cs_int", cs.cbInterview)
        imgui.Checkbox("Графика и оформление##cs_gfx", cs.cbGfx)
        imgui.Separator()
        if imgui.Button(ic("COPY") .. "Копировать код (LH5:...)##cs_copy", imgui.ImVec2(-1, 30)) then
            local code, err = SMART.exportConfigCode()
            if code then
                pcall(setClipboardText, code)
                setString(cs.codeBuf, code)
                cs.statusOk = true
                cs.statusMsg = "Код LH5:... (" .. #code .. " симв.) скопирован в буфер!"
                notify("Конфиг скопирован", "Отправь код LH5:... другу в Discord / Telegram", "ok", 4.0)
            else
                cs.statusOk = false; cs.statusMsg = tostring(err)
            end
        end
        if imgui.Button(ic("FLOPPY_DISK") .. "Экспорт в файл (.json)##cs_fexp", imgui.ImVec2(-1, 28)) then
            local ok, info = SMART.exportConfigFile()
            cs.statusOk = ok
            cs.statusMsg = ok and ("Сохранено: config\\LukesHelper_export.json") or tostring(info)
            notify(ok and "Экспорт в файл" or "Ошибка экспорта", cs.statusMsg, ok and "ok" or "alert", 4.0)
        end
        imgui.Dummy(imgui.ImVec2(0, 4))
        imgui.TextColored(C_DIM, "Формат LH5:... полностью совместим между ПК и Android версиями Luke's Helper v5.0 — без серверов.")
        imgui.EndChild()

        imgui.SameLine()
        imgui.BeginChild("##cfgimp", imgui.ImVec2(0, 0), true)
        imgui.TextColored(C_ACCENT_LT, ic("DOWNLOAD") .. "Импорт конфига")
        imgui.Separator()
        imgui.TextColored(C_DIM, "Вставь код LH5:... ниже или нажми «Вставить из буфера»:")
        imgui.PushItemWidth(-1)
        imgui.InputTextMultiline("##cs_in", cs.codeBuf, ffi.sizeof(cs.codeBuf), imgui.ImVec2(-1, 120))
        imgui.PopItemWidth()

        local bw = (imgui.GetContentRegionAvail().x - 8) / 2
        if imgui.Button(ic("CLIPBOARD") .. "Вставить из буфера##cs_paste", imgui.ImVec2(bw, 28)) then
            local okC, clip = pcall(getClipboardText)
            if okC and type(clip) == "string" and #clip > 0 then
                setString(cs.codeBuf, clip)
                cs.statusOk = true; cs.statusMsg = "Вставлено из буфера (" .. #clip .. " симв.)"
            else
                cs.statusOk = false; cs.statusMsg = "Буфер обмена пуст"
            end
        end
        imgui.SameLine()
        imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.14, 0.50, 0.34, 0.94))
        if imgui.Button(ic("CHECK") .. "Импорт из кода##cs_doimp", imgui.ImVec2(bw, 28)) then
            local ok, msg = SMART.importConfigCode(ffi.string(cs.codeBuf))
            cs.statusOk = ok; cs.statusMsg = tostring(msg)
            notify(ok and "Конфиг применён!" or "Ошибка импорта", cs.statusMsg, ok and "ok" or "alert", 4.5)
        end
        imgui.PopStyleColor(1)

        if imgui.Button(ic("FILE_LINES") .. "Импорт из файла (LukesHelper_export.json)##cs_fimp", imgui.ImVec2(-1, 28)) then
            local ok, msg = SMART.importConfigFile()
            cs.statusOk = ok; cs.statusMsg = tostring(msg)
            notify(ok and "Файл импортирован!" or "Ошибка файла", cs.statusMsg, ok and "ok" or "alert", 4.5)
        end
        if #cs.statusMsg > 0 then
            imgui.Separator()
            imgui.TextColored(cs.statusOk and C_OK or C_BAD, cs.statusMsg)
        end
        imgui.EndChild()
    end

    -- ---------- 4. УМНЫЙ КОНТЕКСТНЫЙ ПОМОЩНИК (АВТО-ЦЕПОЧКИ ДЕЙСТВИЙ) + ГЛОБАЛЬНЫЙ ПОИСК ----------
    function SMART.ctxClear()
        local c = SMART.ctx
        if not c then return end
        c.active = false
        c.options = {}
    end

    function SMART.ctxTrigger(stage, headline, opts, tgtId)
        if settings.ctxAssist == false then return end
        local c = SMART.ctx
        local now = os.clock()
        if c.lastStage == stage and (now - (c.lastTime or 0)) < 1.3 then return end
        local id = tonumber(tgtId) or -1
        if id >= 0 and sampIsPlayerConnected(id) then
            setTarget(id)
        else
            local st = getTargetStatus()
            if st.canAct and st.id >= 0 then id = st.id end
        end
        local nick = (id >= 0 and sampIsPlayerConnected(id)) and playerName(id) or ""
        c.active = true
        c.stage = stage
        c.headline = headline
        c.targetId = id
        c.targetNick = nick
        c.shownAt = now
        c.ttl = 22.0
        c.lastStage = stage
        c.lastTime = now
        c.options = opts or {}
    end

    function SMART.ctxOnCommand(cmdU8)
        if settings.ctxAssist == false or type(cmdU8) ~= "string" then return end
        local trimmed = cmdU8:match("^%s*(.-)%s*$") or ""
        if trimmed:sub(1, 1) ~= "/" then return end
        local base, rest = trimmed:match("^/(%S+)%s*(.*)$")
        if not base then return end
        base = base:lower()
        local idArg = tonumber((rest or ""):match("^(%d+)"))

        if base == "taser" then
            SMART.ctxTrigger("taser", "Применён тайзер — цель оглушена", {
                { label = "Надеть наручники", cmd = "cf", icon = "LOCK" },
                { label = "Наручники + вести", cmd = "gc", icon = "USER_LOCK" },
                { label = "Снять маску", cmd = "um", icon = "MASK" },
            }, idArg)
        elseif base == "cuff" then
            SMART.ctxTrigger("cuff", "Надеты наручники на подозреваемого", {
                { label = "Вести за собой", cmd = "gtm", icon = "PERSON_WALKING" },
                { label = "Первичный обыск", cmd = "frl", icon = "HAND" },
                { label = "Снять маску", cmd = "um", icon = "MASK" },
            }, idArg)
        elseif base == "gotome" then
            SMART.ctxTrigger("gotome", "Конвоируешь задержанного", {
                { label = "Зачитать Миранду", cmd = "mr", icon = "BOOK" },
                { label = "Полный обыск", cmd = "fr", icon = "MAGNIFYING_GLASS" },
                { label = "Посадить в авто", cmd = "inc", icon = "RIGHT_TO_BRACKET" },
            }, idArg)
        elseif base == "frisk" then
            SMART.ctxTrigger("frisk", "Проведён обыск подозреваемого", {
                { label = "Изъять запрещённое", cmd = "tk", icon = "HAND_FIST" },
                { label = "Зачитать Миранду", cmd = "mr", icon = "BOOK" },
                { label = "Посадить в авто", cmd = "inc", icon = "RIGHT_TO_BRACKET" },
            }, idArg)
        elseif base == "take" then
            SMART.ctxTrigger("take", "Изъяты запрещённые предметы", {
                { label = "Посадить в авто", cmd = "inc", icon = "RIGHT_TO_BRACKET" },
                { label = "Зачитать Миранду", cmd = "mr", icon = "BOOK" },
                { label = "Арест в КПЗ", cmd = "arr", icon = "SHIELD" },
            }, idArg)
        elseif base == "incar" then
            SMART.ctxTrigger("incar", "Задержанный посажен в патрульное авто", {
                { label = "Зачитать Миранду", cmd = "mr", icon = "BOOK" },
                { label = "Арест в КПЗ", cmd = "arr", icon = "SHIELD" },
                { label = "Доклад 10-15 (/r)", textOverride = "/r {callsign}: 10-15, доставляю задержанного в участок ({zone}).", icon = "WALKIE_TALKIE" },
            }, idArg)
        elseif base == "arrest" then
            SMART.ctxTrigger("arrest", "Арест завершён — подозреваемый в КПЗ", {
                { label = "Доклад CODE 4 (/r)", textOverride = "/r {callsign}: CODE 4, задержанный доставлен в КПЗ. Возвращаюсь в патруль.", icon = "CHECK" },
                { label = "Стоп Авто /find", builtin = "stop_afind", icon = "LOCATION_DOT" },
            }, idArg)
        elseif base == "z" or base == "pursuit" then
            SMART.ctxTrigger("pursuit", "Начато преследование подозреваемого", {
                { label = "Мегафон 10-55", cmd = "55", icon = "BULLHORN" },
                { label = "Авто /find (GPS)", builtin = "start_afind", icon = "LOCATION_DOT" },
                { label = "Подкрепление (/bk)", cmd = "bk", icon = "BELL" },
            }, idArg)
        elseif base == "su" then
            SMART.ctxTrigger("su", "Гражданин объявлен в розыск", {
                { label = "Кинуть метку /z", cmd = "z", icon = "HOURGLASS" },
                { label = "Авто /find (GPS)", builtin = "start_afind", icon = "LOCATION_DOT" },
                { label = "Преследование", cmd = "prs", icon = "CROSSHAIRS" },
            }, idArg)
        elseif base == "m" then
            SMART.ctxTrigger("megaphone", "Отдан приказ в мегафон (10-55)", {
                { label = "Запрос документов", cmd = "pas", icon = "ID_CARD" },
                { label = "Отпечаток на фаре", cmd = "fara", icon = "FINGERPRINT" },
                { label = "Вытащить из авто", cmd = "pl", icon = "CAR_SIDE" },
            }, idArg)
        elseif base == "pull" then
            SMART.ctxTrigger("pull", "Водитель вытащен из транспорта", {
                { label = "Надеть наручники", cmd = "cf", icon = "LOCK" },
                { label = "Снять маску", cmd = "um", icon = "MASK" },
                { label = "Первичный обыск", cmd = "frl", icon = "HAND" },
            }, idArg)
        elseif base == "ram" then
            SMART.ctxTrigger("ram", "Дверь выбита — штурм помещения", {
                { label = "Тайзер", cmd = "t", icon = "BOLT" },
                { label = "Надеть наручники", cmd = "cf", icon = "LOCK" },
                { label = "Подкрепление (/bk)", cmd = "bk", icon = "BELL" },
            }, idArg)
        elseif base == "unmask" then
            SMART.ctxTrigger("unmask", "Маска снята — личность установлена", {
                { label = "Розыск (УК)", builtin = "open_uk", icon = "GAVEL" },
                { label = "Полный обыск", cmd = "fr", icon = "MAGNIFYING_GLASS" },
                { label = "Вести за собой", cmd = "gtm", icon = "PERSON_WALKING" },
            }, idArg)
        elseif base == "tow" then
            SMART.ctxTrigger("tow", "Автомобиль подцеплен на эвакуатор", {
                { label = "На штрафстоянку", cmd = "straf", icon = "RECEIPT" },
                { label = "Доклад в /r", textOverride = "/r {callsign}: эвакуирую транспорт на штрафстоянку из района {zone}.", icon = "WALKIE_TALKIE" },
            }, idArg)
        end
    end

    local CTX_PAT_STUN = u8:decode("оглушил")
    local CTX_PAT_TASER = u8:decode("тайзер")
    local CTX_PAT_CUFFED = u8:decode("надел наручники")
    function SMART.ctxOnServerMessage(cleanCP, lowCP)
        if settings.ctxAssist == false or type(lowCP) ~= "string" then return end
        local myNickLow = lowerCP(u8:decode(myNick() or ""))
        if #myNickLow < 3 then return end
        if lowCP:find(myNickLow, 1, true) then
            if lowCP:find(CTX_PAT_STUN, 1, true) and lowCP:find(CTX_PAT_TASER, 1, true) then
                SMART.ctxTrigger("taser_hit", "Попадание из тайзера — цель оглушена", {
                    { label = "Надеть наручники", cmd = "cf", icon = "LOCK" },
                    { label = "Наручники + вести", cmd = "gc", icon = "USER_LOCK" },
                    { label = "Снять маску", cmd = "um", icon = "MASK" },
                })
            elseif lowCP:find(CTX_PAT_CUFFED, 1, true) then
                SMART.ctxTrigger("cuff", "Надеты наручники на подозреваемого", {
                    { label = "Вести за собой", cmd = "gtm", icon = "PERSON_WALKING" },
                    { label = "Первичный обыск", cmd = "frl", icon = "HAND" },
                    { label = "Снять маску", cmd = "um", icon = "MASK" },
                })
            end
        end
    end

    function SMART.ctxExecute(idx)
        local c = SMART.ctx
        if not c or not c.active then return false end
        local opt = c.options and c.options[idx]
        if not opt then return false end
        if c.targetId and c.targetId >= 0 and sampIsPlayerConnected(c.targetId) then
            setTarget(c.targetId)
        end
        c.active = false
        if opt.builtin == "start_afind" then
            local st = getTargetStatus()
            if st.canAct and SMART.startAutoFind then
                SMART.startAutoFind(st.id)
            else
                notify("Умный помощник", "Нет активной цели для Авто /find", "warn", 3.0)
            end
            return true
        elseif opt.builtin == "stop_afind" then
            if SMART.stopAutoFind then SMART.stopAutoFind("Остановлен после ареста") end
            return true
        elseif opt.builtin == "open_uk" then
            activeTab = 2
            openMenu()
            return true
        elseif opt.textOverride then
            runText(opt.textOverride)
            return true
        elseif opt.cmd then
            local a = findAction(opt.cmd)
            if a then
                local needId = (a.args or ""):find("{id}", 1, true) ~= nil
                local argStr = (needId and c.targetId and c.targetId >= 0) and tostring(c.targetId) or ""
                runAction(a, argStr)
                return true
            end
        end
        return false
    end

    SMART.SEARCH_SECTIONS = {
        { title = "Действия и бинды (ПД / ФБР)",  kw = "действия бинды команды наручники обыск тайзер фбр штурм ram scutes demoute", tab = 1, icon = "BOLT" },
        { title = "Розыск (УК)",                   kw = "розыск ук статьи su звезды объявить преступник",                               tab = 2, icon = "GAVEL" },
        { title = "Штрафы (ПДД)",                  kw = "штрафы пдд дтп скорость парковка writeticket",                                tab = 3, icon = "CAR" },
        { title = "Игроки рядом",                  kw = "игроки рядом цель таргет ближайшие",                                          tab = 4, icon = "USERS" },
        { title = "Патруль и /z",                  kw = "патруль смена напарник 10-55 10-66 метка z погоня",                           tab = 5, icon = "CLOCK" },
        { title = "Рация и /d",                    kw = "рация департамент теги /r /d мегафон доклад",                                 tab = 6, icon = "WALKIE_TALKIE" },
        { title = "Лидер и Собеседование",         kw = "лидер собеседование invite инвайт выговор fwarn ранг gov lfast",              tab = 11, icon = "BADGE_SHERIFF", leaderOnly = true },
        { title = "Справочник (Шпаргалка, Блокнот, MDT)", kw = "справочник шпаргалка тен-коды 10-4 миранда стадии силы блокнот заметки досье mdt", tab = 7, icon = "NOTE_STICKY" },
        { title = "Редактор биндов",               kw = "редактор создать бинд пауза pause теги команда хоткей",                       tab = 8, icon = "PEN_TO_SQUARE" },
        { title = "Настройки (Профиль, Графика, Конфиги, Умный помощник)", kw = "настройки профиль stats графика темы гифка фон pie фаст конфиги lh5 штурман авто-спорт sport авто-find помощник", tab = 9, icon = "GEAR" },
    }

    SMART.CHEAT_INDEX = {
        { title = "Тен-коды (10-XX)",                         kw = "тен-коды 10-4 10-6 10-15 10-20 10-55 10-66 10-70 10-99" },
        { title = "Коды ситуации (CODE 0–4)",                 kw = "коды ситуации code 0 1 2 3 4 тревога сирена спокойно" },
        { title = "Основания для проверки документов и обыска", kw = "основания проверка документы паспорт обыск маска оружие" },
        { title = "Основания для задержания и ареста",        kw = "основания задержание арест ордер розыск неподчинение" },
        { title = "Порядок 10-55 и 10-66 (Трафик-стоп)",      kw = "порядок 10-55 10-66 трафик-стоп остановка фара" },
        { title = "Стадии применения силы",                   kw = "стадии применения силы дубинка тайзер огнестрельное" },
        { title = "Правило Миранды",                          kw = "правило миранды права хранить молчание адвокат звонок" },
    }

    function SMART.drawGlobalSearch(qRaw)
        local q = lowerU8(qRaw)
        local qCP = lowerCP(u8:decode(qRaw))
        local totalHits = 0

        imgui.BeginChild("##ph_gsearch_res", imgui.ImVec2(0, 0), true)

        -- 1. Разделы и настройки
        local secHits = {}
        for _, sec in ipairs(SMART.SEARCH_SECTIONS) do
            if not sec.leaderOnly or SMART.isLeaderRank() then
                local hay = lowerU8(sec.title .. " " .. sec.kw)
                if hay:find(q, 1, true) then
                    secHits[#secHits + 1] = sec
                end
            end
        end
        if #secHits > 0 then
            totalHits = totalHits + #secHits
            imgui.TextColored(C_ACCENT_LT, ic("GEAR") .. "Разделы и настройки (" .. #secHits .. ")")
            for si, sec in ipairs(secHits) do
                imgui.PushStyleColor(imgui.Col.Button, C_BG_CARD)
                imgui.PushStyleColor(imgui.Col.ButtonHovered, C_BG_CARD_HV)
                if imgui.Button(ic(sec.icon) .. sec.title .. "##gs_sec_" .. si, imgui.ImVec2(-1, 28)) then
                    activeTab = sec.tab
                    setString(SMART.globalSearchBuf, "")
                end
                imgui.PopStyleColor(2)
            end
            imgui.Separator()
        end

        -- 2. Действия и бинды (включая все ПД / ФБР команды)
        local actHits = {}
        for i, a in ipairs(actions) do
            local hay = lowerU8((a.desc or "") .. " " .. (a.cmd or "") .. " " .. (a.text or "") .. " " .. catLabel(a.cat))
            if hay:find(q, 1, true) then
                actHits[#actHits + 1] = { idx = i, act = a }
                if #actHits >= 14 then break end
            end
        end
        if #actHits > 0 then
            totalHits = totalHits + #actHits
            imgui.TextColored(C_ACCENT_LT, ic("BOLT") .. "Действия и бинды (" .. #actHits .. ")")
            for _, item in ipairs(actHits) do
                local a = item.act
                local i = item.idx
                local rowW = math.max(180, imgui.GetContentRegionAvail().x - 148)
                imgui.TextColored(C_TEXT, SMART.actIconStr(a) .. (a.desc or "?") .. "  [/" .. tostring(a.cmd or "") .. "]")
                imgui.SameLine(math.max(200, rowW))
                imgui.PushStyleColor(imgui.Col.Button, C_BTN)
                if imgui.Button("Запуск##gs_arun_" .. i, imgui.ImVec2(76, 24)) then
                    runFromMenu(a)
                end
                imgui.PopStyleColor(1)
                imgui.SameLine(0, 4)
                if imgui.Button("Ред.##gs_aed_" .. i, imgui.ImVec2(58, 24)) then
                    loadEditor(i)
                    activeTab = 8
                    setString(SMART.globalSearchBuf, "")
                end
            end
            imgui.Separator()
        end

        -- 3. Статьи УК и ПДД (с учётом синонимов)
        local lawHits = {}
        for _, kind in ipairs({ "UK", "PDD" }) do
            local tbl = getTable(kind)
            if type(tbl) == "table" then
                local kindCnt = 0
                for _, ch in ipairs(tbl) do
                    for _, it in ipairs(ch.item or {}) do
                        local hay = lowerCP((it.reason or "") .. " " .. (it.text or ""))
                        if SMART.matchLaw(qCP, hay) then
                            lawHits[#lawHits + 1] = { kind = kind, it = it }
                            kindCnt = kindCnt + 1
                            if kindCnt >= 7 then break end
                        end
                    end
                    if kindCnt >= 7 then break end
                end
            end
        end
        if #lawHits > 0 then
            totalHits = totalHits + #lawHits
            imgui.TextColored(C_ACCENT_LT, ic("GAVEL") .. "Статьи УК и ПДД (" .. #lawHits .. ")")
            for li, lh in ipairs(lawHits) do
                local badge = lh.kind == "UK" and "[УК]" or "[ПДД]"
                local rsnU8 = u8(lh.it.reason or "")
                local txtU8 = u8(lh.it.text or "")
                local label = badge .. " " .. rsnU8 .. " — " .. SMART.utf8Sub(txtU8, 52)
                imgui.PushStyleColor(imgui.Col.Button, C_BG_CARD)
                imgui.PushStyleColor(imgui.Col.ButtonHovered, C_BG_CARD_HV)
                if imgui.Button(label .. "##gs_law_" .. li, imgui.ImVec2(-1, 26)) then
                    activeTab = (lh.kind == "UK") and 2 or 3
                    if lh.kind == "UK" then setString(ukSearchBuf, rsnU8) else setString(pddSearchBuf, rsnU8) end
                    setString(SMART.globalSearchBuf, "")
                end
                imgui.PopStyleColor(2)
            end
            imgui.Separator()
        end

        -- 4. Шпаргалка, Блокнот и Досье MDT
        local refHits = {}
        for _, ch in ipairs(SMART.CHEAT_INDEX) do
            if lowerU8(ch.title .. " " .. ch.kw):find(q, 1, true) then
                refHits[#refHits + 1] = { kind = "cheat", title = "[Шпаргалка] " .. ch.title }
            end
        end
        for ni, n in ipairs(notes) do
            if lowerU8((n.title or "") .. " " .. (n.text or "")):find(q, 1, true) then
                refHits[#refHits + 1] = { kind = "note", idx = ni, title = "[Блокнот] " .. (n.title or "Заметка") }
            end
        end
        for nick, d in pairs(SMART.dossier or {}) do
            if lowerU8(nick):find(q, 1, true) then
                refHits[#refHits + 1] = { kind = "mdt", title = "[MDT] " .. nick .. " (" .. tostring(#(d.events or {})) .. " зап.)" }
                if #refHits >= 12 then break end
            end
        end
        if #refHits > 0 then
            totalHits = totalHits + #refHits
            imgui.TextColored(C_ACCENT_LT, ic("NOTE_STICKY") .. "Справочник, Блокнот и MDT (" .. #refHits .. ")")
            for ri, rh in ipairs(refHits) do
                imgui.PushStyleColor(imgui.Col.Button, C_BG_CARD)
                imgui.PushStyleColor(imgui.Col.ButtonHovered, C_BG_CARD_HV)
                if imgui.Button(rh.title .. "##gs_ref_" .. ri, imgui.ImVec2(-1, 26)) then
                    activeTab = 7
                    if rh.kind == "note" and rh.idx and notes[rh.idx] then
                        selNote = rh.idx
                        setString(noteUi.title, notes[rh.idx].title or "")
                        setString(noteUi.text, notes[rh.idx].text or "")
                    end
                    setString(SMART.globalSearchBuf, "")
                end
                imgui.PopStyleColor(2)
            end
        end

        if totalHits == 0 then
            imgui.Dummy(imgui.ImVec2(0, 12))
            imgui.TextColored(C_DIM, "Ничего не найдено по запросу «" .. qRaw .. "».")
            imgui.TextColored(C_DIM, "Попробуй: наручники, фбр, ram, жучок, нарко, миранда, графика, конфиги...")
        end
        imgui.EndChild()
    end

    -- ---------- 5. ЛИДЕР-ПАНЕЛЬ + 3-КОЛОНОЧНОЕ СОБЕСЕДОВАНИЕ + /STATS АВТОЗАПОЛНЕНИЕ ----------
    function SMART.resetLeaderDefaults()
        SMART.leader.cfg = {
            main = {
                { label = "Начать собеседование", icon = "PLAY", text = "Здравствуйте! Я {rank} {ru_name}, {tag}.\nВы пришли на собеседование в нашу организацию?" },
                { label = "Попросить документы", icon = "ID_CARD", text = "Хорошо, предъявите пожалуйста паспорт, мед.карту и пакет лицензий.\n/n @{nick}, введите /showpass {my_id}, /showmc {my_id}, /showlic {my_id}" },
                { label = "Расскажите о себе", icon = "USER_POLICE", text = "Расскажите немного о себе: где проживаете, чем занимались ранее?" },
                { label = "Собеседование пройдено", icon = "CHECK", text = "Отлично, вы успешно прошли собеседование!\nСейчас я подготовлю форму и внесу вас в базу сотрудников {tag}." },
                { label = "Пригласить в организацию", icon = "USERS", cmdInvite = true, text = "/me достал{sex} бланк контракта, форму и жетон из шкафчика\n/todo Добро пожаловать в {tag}!*передавая форму и жетон\n/invite {id}" },
            },
            extra = {
                { label = "Наличие спец.рации Discord", icon = "WALKIE_TALKIE", text = "У вас имеется спец.рация «Discord» для связи со старшим составом?" },
                { label = "Наличие опыта работы", icon = "CLIPBOARD", text = "Имеется ли у вас опыт работы в государственных структурах?" },
                { label = "Почему именно мы?", icon = "COMMENT", text = "Почему вы решили выбрать именно наш департамент ({tag})?" },
                { label = "Что такое адекватность?", icon = "BOOK", text = "Как вы понимаете слово «адекватность» и стрессоустойчивость?" },
                { label = "Что такое ДМ?", icon = "TRIANGLE_EXCLAMATION", text = "Расскажите, что в вашем понимании означает аббревиатура «ДМ»?" },
            },
            refusals = {
                { label = "Законопослушность", text = "К сожалению, вы нам не подходите по причине низкой законопослушности.\n/me вернул{sex} документы гражданину" },
                { label = "Укропозависимость", text = "К сожалению, вынужден{sex} отказать — в мед.карте выявлена наркозависимость.\n/me вернул{sex} документы гражданину" },
                { label = "Активная повестка", text = "К сожалению, отказ — у вас активная повестка, необходимо явиться в военкомат.\n/me вернул{sex} документы гражданину" },
                { label = "Нет мед.карты", text = "К сожалению, отказ — отсутствует действующая медицинская карта.\n/me вернул{sex} документы гражданину" },
                { label = "Нет военного билета", text = "К сожалению, отказ — для службы в {tag} необходим военный билет.\n/me вернул{sex} документы гражданину" },
                { label = "Нет жилья", text = "К сожалению, отказ — требуется постоянное место жительства или номер в отеле.\n/me вернул{sex} документы гражданину" },
                { label = "Состоит в ЧС", text = "К сожалению, отказ — вы числитесь в чёрном списке организации.\n/me вернул{sex} документы гражданину" },
                { label = "Проф.непригодность", text = "К сожалению, вы нам не подходите — профессиональная непригодность.\n/me вернул{sex} документы гражданину" },
            }
        }
    end
    SMART.resetLeaderDefaults()

    function SMART.isLeaderRank()
        local rn = tonumber(settings.rankNum) or 0
        if rn >= 9 then return true end
        if rn >= 1 and rn <= 8 then return false end
        -- Запасная проверка по названию должности, только если числовой ранг ещё не задан (0)
        local rlow = ""
        local s = tostring(settings.rank or "")
        local out, o, i, n = {}, 0, 1, #s
        while i <= n do
            local b = s:byte(i)
            if b >= 65 and b <= 90 then
                o = o + 1; out[o] = string.char(b + 32); i = i + 1
            elseif b == 208 and i < n then
                local b2 = s:byte(i + 1)
                if b2 >= 144 and b2 <= 159 then o = o + 1; out[o] = string.char(208, b2 + 32)
                elseif b2 >= 160 and b2 <= 175 then o = o + 1; out[o] = string.char(209, b2 - 32)
                elseif b2 == 129 then o = o + 1; out[o] = string.char(209, 145)
                else o = o + 1; out[o] = s:sub(i, i + 1) end
                i = i + 2
            else
                o = o + 1; out[o] = string.char(b); i = i + 1
            end
        end
        rlow = table.concat(out)
        if rlow == "" then return false end
        for _, kw in ipairs({
            "шеф", "шериф", "директор", "лидер", "зам.", "заместитель", "ассистент",
            "chief", "sheriff", "director", "leader", "deputy", "undersheriff", "assistant",
            "(9)", "(10)", "9 ранг", "10 ранг"
        }) do
            if rlow:find(kw, 1, true) then return true end
        end
        return false
    end

    function SMART.requireLeaderRank()
        if SMART.isLeaderRank() then return true end
        notify("Доступ ограничен", "Доступно только для 9–10 ранга (укажи ранг в Настройки → Профиль или через /stats)", "warn", 4.5)
        return false
    end

    function SMART.openInterview(pid)
        if not SMART.requireLeaderRank() then return false end
        if pid and tonumber(pid) then
            setTarget(tonumber(pid))
        elseif not getTargetStatus().canAct then
            local nid = nearestPlayer(8)
            if nid >= 0 then setTarget(nid) end
        end
        SMART.leader.interviewOpen[0] = true
        return true
    end

    function SMART.openLeaderFast(pid)
        if not SMART.requireLeaderRank() then return false end
        if pid and tonumber(pid) then
            setTarget(tonumber(pid))
        elseif not getTargetStatus().canAct then
            local nid = nearestPlayer(8)
            if nid >= 0 then setTarget(nid) end
        end
        SMART.leader.fastOpen[0] = true
        return true
    end

    function SMART.runLeaderCmd(kind)
        if not SMART.requireLeaderRank() then return false end
        local ld = SMART.leader
        local st = getTargetStatus()
        local rnk = math.max(1, math.min(9, ld.rankBuf[0] or 2))
        local rsn = ffi.string(ld.reasonBuf)
        if kind == "lmenu" then
            runText("/lmenu", {})
            return
        elseif kind == "gov" then
            local g = ffi.string(ld.govBuf)
            if #g == 0 then g = "Уважаемые жители штата! В холле {tag} проходит собеседование. Ждём всех желающих!" end
            runText("/gov " .. g, {})
            return
        end
        if not st.canAct then
            notify("Лидер-панель", st.reason, "warn", 3.5)
            return
        end
        local p = { id = tostring(st.id), number = tostring(rnk), arg = rsn, _expectedNick = st.nick }
        if kind == "invite" then
            if not sampIsPlayerConnected(st.id) or playerName(st.id) ~= st.nick then
                notify("Опасность (ID сменился!)", "Игрок вышел или ID [" .. st.id .. "] занял другой — /invite отменён!", "alert", 4.5)
                return
            end
            runText("/me достал{sex} контракт и форму сотрудника {tag}\n/invite {id}", p)
        elseif kind == "uninvite" then
            if #rsn == 0 then rsn = "ПСЖ" end
            p.arg = rsn
            runText("/me достал{sex} КПК и оформил{sex} приказ об увольнении\n/uninvite {id} {arg}", p)
        elseif kind == "giverank" then
            runText("/me достал{sex} КПК и обновил{sex} должность сотрудника\n/giverank {id} {number}", p)
        elseif kind == "fwarn" then
            if #rsn == 0 then rsn = "Нарушение устава" end
            p.arg = rsn
            runText("/me открыл{sex} личное дело и вынес{sex} дисциплинарный выговор\n/fwarn {id} {arg}", p)
        elseif kind == "unfwarn" then
            runText("/me открыл{sex} личное дело и аннулировал{sex} выговор\n/unfwarn {id}", p)
        end
    end

    -- Автозаполнение профиля из /stats (Экспериментальная функция)
    function SMART.startStatsAutoFill()
        SMART.statsFill.waiting = true
        SMART.statsFill.startedAt = os.clock()
        SMART.statsFill.lastMsg = "Ожидаю диалог /stats..."
        pcall(sampSendChat, "/stats")
        notify("Профиль из /stats (Эксп.)", "Открываю /stats для автозаполнения...", "info", 3.5)
    end

    local function toUtf8Smart(s)
        if type(s) ~= "string" then return "" end
        -- Если уже есть UTF-8 кириллица (\208 / \209), оставляем как есть, иначе декодируем CP1251 -> UTF-8
        if s:find("\208[\144-\191]") or s:find("\209[\128-\143]") then
            return s
        end
        return u8(s)
    end

    local function utf8Lower(s)
        if type(s) ~= "string" then return "" end
        local out, o, i, n = {}, 0, 1, #s
        while i <= n do
            local b = s:byte(i)
            if b >= 65 and b <= 90 then
                o = o + 1; out[o] = string.char(b + 32)
                i = i + 1
            elseif b == 208 and i < n then
                local b2 = s:byte(i + 1)
                if b2 >= 144 and b2 <= 159 then
                    o = o + 1; out[o] = string.char(208, b2 + 32)
                elseif b2 >= 160 and b2 <= 175 then
                    o = o + 1; out[o] = string.char(209, b2 - 32)
                elseif b2 == 129 then
                    o = o + 1; out[o] = string.char(209, 145)
                else
                    o = o + 1; out[o] = s:sub(i, i + 1)
                end
                i = i + 2
            else
                o = o + 1; out[o] = string.char(b)
                i = i + 1
            end
        end
        return table.concat(out)
    end

    local function utf8Truncate(s, maxChars)
        if type(s) ~= "string" then return "" end
        local chars, i, n = 0, 1, #s
        while i <= n do
            local b = s:byte(i)
            local step = (b < 128) and 1 or ((b < 224) and 2 or ((b < 240) and 3 or 4))
            if chars >= maxChars then return s:sub(1, i - 1) end
            chars = chars + 1
            i = i + step
        end
        return s
    end

    local function mapOrgToTag(orgU8)
        local low = utf8Lower(orgU8)
        if low:find("lspd", 1, true) or low:find("лспд", 1, true) or low:find("лос%-сантос") or low:find("полиция лс", 1, true) then return "ЛСПД"
        elseif low:find("sfpd", 1, true) or low:find("сфпд", 1, true) or low:find("сан%-фиерро") or low:find("полиция сф", 1, true) then return "СФПД"
        elseif low:find("lvpd", 1, true) or low:find("лвпд", 1, true) or low:find("лас%-вентурас") or low:find("полиция лв", 1, true) then return "ЛВПД"
        elseif low:find("rcsd", 1, true) or low:find("ркшд", 1, true) or low:find("областная", 1, true) or low:find("red county", 1, true) then return "РКШД"
        elseif low:find("swat", 1, true) or low:find("сват", 1, true) or low:find("спецназ", 1, true) then return "СВАТ"
        elseif low:find("fbi", 1, true) or low:find("фбр", 1, true) then return "ФБР"
        end
        local clean = orgU8:gsub("^%s+", ""):gsub("%s+$", "")
        local clow = utf8Lower(clean)
        if clean == "" or clow == "нет" or clow == "отсутствует" then return nil end
        return utf8Truncate(clean, 20)
    end

    local function hasCyrillicU8(s)
        if type(s) ~= "string" then return false end
        return (s:find("\208[\144-\191]") ~= nil) or (s:find("\209[\128-\143]") ~= nil)
            or (s:find("\208\129", 1, true) ~= nil) or (s:find("\209\145", 1, true) ~= nil)
    end

    local function utf8Capitalize(s)
        if type(s) ~= "string" or #s == 0 then return "" end
        local b = s:byte(1)
        if b >= 97 and b <= 122 then
            return string.char(b - 32) .. s:sub(2)
        elseif b == 208 and #s >= 2 then
            local b2 = s:byte(2)
            if b2 >= 176 and b2 <= 191 then
                return string.char(208, b2 - 32) .. s:sub(3)
            end
        elseif b == 209 and #s >= 2 then
            local b2 = s:byte(2)
            if b2 >= 128 and b2 <= 143 then
                return string.char(208, b2 + 32) .. s:sub(3)
            elseif b2 == 145 then
                return string.char(208, 129) .. s:sub(3)
            end
        end
        return s
    end

    local EN_NAME_DICT = {
        luke = "Люк", john = "Джон", jack = "Джек", michael = "Майкл", alex = "Алекс",
        max = "Макс", goji = "Годжи", james = "Джеймс", william = "Уильям", thomas = "Томас",
        david = "Дэвид", daniel = "Даниэль", kevin = "Кевин", brian = "Брайан", ryan = "Райан",
        tyler = "Тайлер", ethan = "Итан", noah = "Ной", mason = "Мейсон", liam = "Лиам",
        lucas = "Лукас", oliver = "Оливер", henry = "Генри", jacob = "Джейкоб", logan = "Логан",
        benjamin = "Бенджамин", samuel = "Сэмюэль", joseph = "Джозеф", anthony = "Энтони",
        andrew = "Эндрю", joshua = "Джошуа", christopher = "Кристофер", matthew = "Мэттью",
        nathan = "Нейтан", dylan = "Дилан", caleb = "Калеб", owen = "Оуэн", gabriel = "Габриэль",
        carter = "Картер", wyatt = "Уайатт", julian = "Джулиан", leo = "Лео", lincoln = "Линкольн",
        adam = "Адам", anna = "Анна", maria = "Мария", sofia = "София", emma = "Эмма",
        olivia = "Оливия", mia = "Миа", chloe = "Хлоя", emily = "Эмили", kate = "Кейт", alice = "Элис",
        smith = "Смит", johnson = "Джонсон", williams = "Уильямс", brown = "Браун", jones = "Джонс",
        miller = "Миллер", davis = "Дэвис", wilson = "Уилсон", taylor = "Тейлор", anderson = "Андерсон",
        moore = "Мур", jackson = "Джексон", martin = "Мартин", lee = "Ли", white = "Уайт",
        harris = "Харрис", clark = "Кларк", lewis = "Льюис", walker = "Уокер", hall = "Холл",
        young = "Янг", king = "Кинг", wright = "Райт", scott = "Скотт", green = "Грин",
        baker = "Бейкер", adams = "Адамс", nelson = "Нельсон", hill = "Хилл", parker = "Паркер",
        cooper = "Купер", morgan = "Морган", reed = "Рид", cook = "Кук", bell = "Белл",
        brooks = "Брукс", price = "Прайс", wood = "Вуд", ross = "Росс", ford = "Форд",
        cole = "Коул", west = "Уэст", jordan = "Джордан", fisher = "Фишер", black = "Блэк",
        stone = "Стоун", fox = "Фокс", wayne = "Уэйн", kent = "Кент", allen = "Аллен",
        mark = "Марк", frank = "Фрэнк", paul = "Пол", george = "Джордж", richard = "Ричард",
        charles = "Чарльз", robert = "Роберт", edward = "Эдвард", eric = "Эрик", steve = "Стив",
        steven = "Стивен", peter = "Питер", nick = "Ник", chris = "Крис", tom = "Том",
        sam = "Сэм", ben = "Бен", dan = "Дэн", mike = "Майк", jake = "Джейк", kyle = "Кайл",
        sean = "Шон", jason = "Джейсон", justin = "Джастин", brandon = "Брэндон", aaron = "Аарон",
        connor = "Коннор", evan = "Эван", isaac = "Айзек", sebastian = "Себастьян", adrian = "Адриан",
        victor = "Виктор", roman = "Роман", ivan = "Иван", vladimir = "Владимир", sergey = "Сергей",
        dmitry = "Дмитрий", nikita = "Никита", artem = "Артём", kirill = "Кирилл", andrey = "Андрей",
        egor = "Егор", maksim = "Максим", daniil = "Даниил", mikhail = "Михаил", aleksey = "Алексей",
        pavel = "Павел", anton = "Антон", denis = "Денис", igor = "Игорь", oleg = "Олег",
        ruslan = "Руслан", timur = "Тимур", arthur = "Артур", patrick = "Патрик", marcus = "Маркус",
        vincent = "Винсент", dominic = "Доминик", carlos = "Карлос", diego = "Диего", tony = "Тони",
        johnny = "Джонни", billy = "Билли", bobby = "Бобби", jimmy = "Джимми", rick = "Рик",
        dante = "Данте", leon = "Леон", raymond = "Рэймонд", bruce = "Брюс", trevor = "Тревор",
        carl = "Карл", tommy = "Томми", niko = "Нико", elena = "Елена", sarah = "Сара",
        jessica = "Джессика", ashley = "Эшли", amanda = "Аманда", megan = "Меган", hannah = "Ханна",
        rachel = "Рейчел", laura = "Лаура", victoria = "Виктория", diana = "Диана", eva = "Ева",
        bella = "Белла", luna = "Луна", lily = "Лили", zoe = "Зои", grace = "Грейс", claire = "Клэр"
    }

    local EN_DIGRAPHS = {
        { "shch", "щ" }, { "tion", "шн" }, { "sion", "жн" },
        { "sch", "щ" }, { "tch", "ч" }, { "dge", "дж" }, { "igh", "ай" }, { "eigh", "ей" },
        { "sh", "ш" }, { "ch", "ч" }, { "zh", "ж" }, { "kh", "х" }, { "ph", "ф" },
        { "th", "т" }, { "ck", "к" }, { "ts", "ц" }, { "qu", "кв" },
        { "yu", "ю" }, { "ya", "я" }, { "yo", "ё" }, { "oo", "у" }, { "ee", "и" },
        { "ji", "джи" }, { "ge", "дже" }, { "gi", "джи" }, { "gy", "джи" },
        { "je", "дже" }, { "ja", "джа" }, { "jo", "джо" }, { "ju", "джу" },
        { "ai", "ей" }, { "ay", "эй" }, { "ey", "эй" }, { "ou", "ау" }, { "ow", "оу" },
        { "oi", "ой" }, { "oy", "ой" }, { "wh", "у" }, { "kn", "н" }, { "gh", "г" },
        { "ce", "се" }, { "ci", "си" }, { "cy", "си" },
    }

    local EN_SINGLE = {
        a = "а", b = "б", c = "к", d = "д", e = "е", f = "ф", g = "г", h = "х",
        i = "и", j = "дж", k = "к", l = "л", m = "м", n = "н", o = "о", p = "п",
        q = "к", r = "р", s = "с", t = "т", u = "у", v = "в", w = "в", x = "кс",
        y = "и", z = "з"
    }

    function SMART.enToRuName(nameStr)
        if type(nameStr) ~= "string" then return "" end
        local clean = nameStr:gsub("_", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
        if clean == "" then return "" end
        if hasCyrillicU8(clean) then return clean end

        local parts = {}
        for word in clean:gmatch("[^%s%-]+") do
            local low = word:lower()
            local known = EN_NAME_DICT[low]
            if known then
                parts[#parts + 1] = known
            else
                local out, i, n = {}, 1, #low
                while i <= n do
                    local matched = false
                    for _, dg in ipairs(EN_DIGRAPHS) do
                        local pat = dg[1]
                        if low:sub(i, i + #pat - 1) == pat then
                            out[#out + 1] = dg[2]
                            i = i + #pat
                            matched = true
                            break
                        end
                    end
                    if not matched then
                        local ch = low:sub(i, i)
                        out[#out + 1] = EN_SINGLE[ch] or ch
                        i = i + 1
                    end
                end
                parts[#parts + 1] = utf8Capitalize(table.concat(out))
            end
        end
        return table.concat(parts, " ")
    end

    local EN_RANK_PHRASES = {
        { "assistant chief", "Ассистент шефа" },
        { "deputy chief", "Зам. шефа" },
        { "deputy sheriff", "Зам. шерифа" },
        { "deputy director", "Зам. директора" },
        { "assistant director", "Ассистент директора" },
        { "deputy commander", "Зам. командира" },
        { "chief of police", "Шеф полиции" },
        { "police chief", "Шеф полиции" },
        { "patrol officer", "Патрульный офицер" },
        { "police officer", "Офицер полиции" },
        { "police cadet", "Кадет полиции" },
        { "academy student", "Курсант академии" },
        { "staff sergeant", "Старший сержант" },
        { "master sergeant", "Мастер-сержант" },
        { "first sergeant", "Первый сержант" },
        { "special agent", "Спец. агент" },
        { "senior officer", "Старший офицер" },
        { "junior officer", "Младший офицер" },
        { "senior sergeant", "Старший сержант" },
        { "junior sergeant", "Младший сержант" },
        { "senior agent", "Старший агент" },
        { "junior agent", "Младший агент" },
        { "watch commander", "Командир смены" },
        { "swat operator", "Оперативник СВАТ" },
    }

    local EN_RANK_WORDS = {
        cadet = "Кадет", trainee = "Стажёр", recruit = "Рекрут", intern = "Стажёр",
        student = "Курсант", officer = "Офицер", corporal = "Капрал", sergeant = "Сержант",
        lieutenant = "Лейтенант", captain = "Капитан", major = "Майор", commander = "Командир",
        inspector = "Инспектор", detective = "Детектив", trooper = "Трупер", agent = "Агент",
        supervisor = "Супервайзер", commissioner = "Комиссар", undersheriff = "Зам. шерифа",
        chief = "Шеф", sheriff = "Шериф", director = "Директор", leader = "Лидер",
        deputy = "Зам.", assistant = "Ассистент", operator = "Оперативник",
        curator = "Куратор", head = "Глава", minister = "Министр", marshal = "Маршал",
        junior = "Младший", senior = "Старший", first = "Первый", second = "Второй", third = "Третий"
    }

    function SMART.enToRuRank(rankStr)
        if type(rankStr) ~= "string" then return "" end
        local clean = rankStr:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
        if clean == "" then return "" end
        if hasCyrillicU8(clean) and not clean:find("[A-Za-z][A-Za-z][A-Za-z]") then
            return clean
        end

        local work = clean
        -- Многословные звания (регистронезависимо)
        for _, ph in ipairs(EN_RANK_PHRASES) do
            local lowWork = work:lower()
            local sIdx, eIdx = lowWork:find(ph[1], 1, true)
            if sIdx then
                work = work:sub(1, sIdx - 1) .. ph[2] .. work:sub(eIdx + 1)
            end
        end
        -- Отдельные слова (кроме римских цифр I/II/III/IV/V)
        work = work:gsub("([A-Za-z]+)", function(w)
            local low = w:lower()
            if EN_RANK_WORDS[low] then return EN_RANK_WORDS[low] end
            return w
        end)
        work = work:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
        return utf8Capitalize(work)
    end

    local function inferRankNumFromText(rankU8)
        local low = utf8Lower(rankU8 or "")
        if low == "" then return 0 end
        if low:find("зам.", 1, true) or low:find("заместитель", 1, true) or low:find("deputy", 1, true)
            or low:find("undersheriff", 1, true) or low:find("assistant", 1, true) or low:find("ассистент", 1, true) then
            return 9
        end
        if low:find("шеф", 1, true) or low:find("шериф", 1, true) or low:find("директор", 1, true)
            or low:find("chief", 1, true) or low:find("sheriff", 1, true) or low:find("director", 1, true)
            or low:find("лидер", 1, true) or low:find("leader", 1, true) then
            return 10
        end
        return 0
    end

    local function extractRankNum(str)
        if type(str) ~= "string" or str == "" then return 0 end
        local n = tonumber(str:match("%(%s*(%d+)%s*%)"))
            or tonumber(str:match("%[%s*(%d+)%s*%]"))
            or tonumber(utf8Lower(str):match("(%d+)%s*ранг"))
            or tonumber(str:match("^%s*%[?(%d+)%]?%s*$"))
        if n and n >= 1 and n <= 10 then return n end
        return 0
    end

    function SMART.parseStatsDialog(titleRaw, textRaw)
        local titleU8 = stripColors(toUtf8Smart(titleRaw or ""))
        local textU8 = stripColors(toUtf8Smart(textRaw or ""))
        local looksStats = titleU8:find("Статистика", 1, true) or textU8:find("Имя:", 1, true) or textU8:find("Организация:", 1, true) or textU8:find("Должность:", 1, true)
        if not looksStats then return false end

        local filled = {}
        local rawNameLine = textU8:match("Имя:%s*([^\r\n]+)") or textU8:match("Ник:%s*([^\r\n]+)")
        if rawNameLine then
            local s = rawNameLine:gsub("^%s+", ""):gsub("%s+$", "")
            s = s:gsub("%[%s*№[^%]]*%]", "")      -- убрать [№1094002]
            s = s:gsub("%[%s*%d+%s*%]", "")       -- убрать [1094002]
            s = s:gsub("%([^%)]*%)", "")          -- убрать (...)
            s = s:gsub("№%s*%d+", "")             -- убрать №1094002
            s = s:gsub("^%s*%[(.*)%]%s*$", "%1")  -- снять внешние [...]
            s = s:gsub("%[[^%]]*%]", "")          -- убрать оставшиеся [...]
            s = s:gsub("[%[%]]", ""):gsub("№", "")
            s = s:gsub("_", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
            local ruName = SMART.enToRuName(s)
            if #ruName >= 3 then
                settings.ruName = ruName
                filled[#filled + 1] = "Имя: " .. ruName
            end
        end

        local rawOrgLine = textU8:match("Организация:%s*([^\r\n]+)") or textU8:match("Фракция:%s*([^\r\n]+)")
        if rawOrgLine then
            local orgClean = rawOrgLine:gsub("^%s*%[(.*)%]%s*$", "%1"):gsub("%[%s*№[^%]]*%]", ""):gsub("[%[%]]", ""):gsub("^%s+", ""):gsub("%s+$", "")
            local mapped = mapOrgToTag(orgClean)
            if mapped then
                settings.tag = mapped
                settings.depMyTag = "[" .. mapped .. "]"
                filled[#filled + 1] = "Тег: " .. mapped
            end
        end

        local rawRankLine = textU8:match("Должность:%s*([^\r\n]+)") or textU8:match("Ранг:%s*([^\r\n]+)")
        local rawRankOnlyLine = textU8:match("Ранг:%s*([^\r\n]+)")
        local parsedRankNum = extractRankNum(rawRankLine)
        if parsedRankNum == 0 then parsedRankNum = extractRankNum(rawRankOnlyLine) end
        if parsedRankNum == 0 then parsedRankNum = extractRankNum(rawOrgLine) end

        local translatedRank = ""
        if rawRankLine then
            local rk = rawRankLine
            rk = rk:gsub("%(%s*%d+%s*%)", "")
            rk = rk:gsub("%[%s*%d+%s*%]", "")
            rk = rk:gsub("^%s*%[(.*)%]%s*$", "%1")
            rk = rk:gsub("[%[%]]", ""):gsub("№%s*%d+", "")
            rk = rk:gsub("^%s+", ""):gsub("%s+$", "")
            local rlow = utf8Lower(rk)
            if #rk >= 2 and rlow ~= "нет" and rlow ~= "отсутствует" and not rk:match("^%d+$") then
                translatedRank = SMART.enToRuRank(rk)
                settings.rank = translatedRank
                filled[#filled + 1] = "Звание: " .. translatedRank
            end
        end

        if parsedRankNum == 0 then
            parsedRankNum = inferRankNumFromText((rawRankLine or "") .. " " .. translatedRank)
        end
        if parsedRankNum >= 1 and parsedRankNum <= 10 then
            settings.rankNum = parsedRankNum
            filled[#filled + 1] = "Ранг: " .. parsedRankNum
        end

        if #filled == 0 then return false end
        syncUi()
        save()
        SMART.statsFill.lastMsg = "Заполнено: " .. table.concat(filled, " | ")
        notify("Профиль заполнен из /stats!", table.concat(filled, ", "), "ok", 5.0)
        return true
    end

    function SMART.drawLeaderTab()
        local ld = SMART.leader
        if imgui.BeginTabBar("##leadertabs") then
            if imgui.BeginTabItem(ic("SHIELD") .. "Управление (Лидер / Зам)") then
                local half = (imgui.GetContentRegionAvail().x - 8) / 2
                imgui.BeginChild("##ldleft", imgui.ImVec2(half, 0), true)
                imgui.TextColored(C_ACCENT_LT, ic("USERS") .. "Быстрый доступ к окнам лидера")
                imgui.Separator()

                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.16, 0.44, 0.78, 0.94))
                if imgui.Button(ic("COMMENT") .. "Открыть Собеседование (3 колонки)", imgui.ImVec2(-1, 34)) then
                    SMART.openInterview()
                end
                imgui.PopStyleColor(1)

                if imgui.Button(ic("BOLT") .. "Лидер Фаст-меню (Alt+L / /lfast)", imgui.ImVec2(-1, 30)) then
                    SMART.openLeaderFast()
                end

                imgui.Separator()
                imgui.TextColored(C_ACCENT_LT, ic("SLIDERS") .. "Параметры кадровых команд")
                imgui.PushItemWidth(100)
                imgui.InputInt("Ранг (1-9)##ldrnk", ld.rankBuf, 1, 1)
                if ld.rankBuf[0] < 1 then ld.rankBuf[0] = 1 end
                if ld.rankBuf[0] > 9 then ld.rankBuf[0] = 9 end
                imgui.PopItemWidth()
                imgui.PushItemWidth(-1)
                imgui.TextColored(C_DIM, "Причина (/uninvite, /fwarn):")
                imgui.InputTextWithHint("##ldrsn", "Напр.: ПСЖ / Нарушение устава...", ld.reasonBuf, ffi.sizeof(ld.reasonBuf))
                imgui.TextColored(C_DIM, "Текст гос. волны (/gov):")
                imgui.InputTextWithHint("##ldgov", "Сообщение в /gov...", ld.govBuf, ffi.sizeof(ld.govBuf))
                imgui.PopItemWidth()
                imgui.EndChild()

                imgui.SameLine()
                imgui.BeginChild("##ldright", imgui.ImVec2(0, 0), true)
                imgui.TextColored(C_ACCENT_LT, ic("BADGE_SHERIFF") .. "Кадровые действия (с RP-отыгровкой)")
                imgui.Separator()
                local bw = (imgui.GetContentRegionAvail().x - 8) / 2
                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.14, 0.48, 0.34, 0.92))
                if imgui.Button(ic("PLUS") .. "Принять (/invite)", imgui.ImVec2(bw, 30)) then SMART.runLeaderCmd("invite") end
                imgui.PopStyleColor(1)
                imgui.SameLine()
                if imgui.Button(ic("STAR") .. "Изменить ранг (/giverank)", imgui.ImVec2(bw, 30)) then SMART.runLeaderCmd("giverank") end

                if imgui.Button(ic("TRIANGLE_EXCLAMATION") .. "Выговор (/fwarn)", imgui.ImVec2(bw, 30)) then SMART.runLeaderCmd("fwarn") end
                imgui.SameLine()
                if imgui.Button(ic("CHECK") .. "Снять выговор (/unfwarn)", imgui.ImVec2(bw, 30)) then SMART.runLeaderCmd("unfwarn") end

                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.56, 0.18, 0.22, 0.92))
                if imgui.Button(ic("XMARK") .. "Уволить (/uninvite)", imgui.ImVec2(bw, 30)) then SMART.runLeaderCmd("uninvite") end
                imgui.PopStyleColor(1)
                imgui.SameLine()
                if imgui.Button(ic("BULLHORN") .. "Гос. волна (/gov)", imgui.ImVec2(bw, 30)) then SMART.runLeaderCmd("gov") end

                if imgui.Button(ic("GEAR") .. "Меню лидера (/lmenu)", imgui.ImVec2(-1, 30)) then SMART.runLeaderCmd("lmenu") end

                imgui.Separator()
                imgui.TextColored(C_DIM, "Горячие клавиши и команды:")
                imgui.TextWrapped("• Alt+L или /lfast — быстрое меню лидера на цель\n• /interview или /sobes [id] — окно собеседования (3 колонки)\n• Выбери цель в шапке или наведи ПКМ перед действием.")
                imgui.EndChild()
                imgui.EndTabItem()
            end

            if imgui.BeginTabItem(ic("PEN_TO_SQUARE") .. "Редактор собеседования") then
                local list = (ld.edKind == "refusals") and ld.cfg.refusals or ld.cfg.extra
                imgui.BeginChild("##ldedl", imgui.ImVec2(220, 0), true)
                if imgui.RadioButtonBool("Дополнительно", ld.edKind == "extra") then ld.edKind = "extra"; ld.edIdx = 0 end
                imgui.SameLine()
                if imgui.RadioButtonBool("Отказы", ld.edKind == "refusals") then ld.edKind = "refusals"; ld.edIdx = 0 end
                list = (ld.edKind == "refusals") and ld.cfg.refusals or ld.cfg.extra
                imgui.Separator()
                if imgui.Button(ic("PLUS") .. "Добавить пункт##ldadd", imgui.ImVec2(-1, 26)) then
                    ld.edIdx = 0
                    setString(ld.edLabelBuf, ""); setString(ld.edTextBuf, "")
                end
                imgui.BeginChild("##ldedscroll", imgui.ImVec2(0, -32), false)
                for i, item in ipairs(list) do
                    if imgui.Selectable((item.label or "?") .. "##ldit" .. i, ld.edIdx == i) then
                        ld.edIdx = i
                        setString(ld.edLabelBuf, item.label or "")
                        setString(ld.edTextBuf, item.text or "")
                    end
                end
                imgui.EndChild()
                if imgui.Button(ic("ROTATE_LEFT") .. "Сброс по умолчанию##ldrst", imgui.ImVec2(-1, 26)) then
                    SMART.resetLeaderDefaults(); ld.edIdx = 0; save()
                    notify("Собеседование", "Вопросы и отказы сброшены по умолчанию", "info", 2.5)
                end
                imgui.EndChild()

                imgui.SameLine()
                imgui.BeginChild("##ldedr", imgui.ImVec2(0, 0), true)
                imgui.TextColored(C_ACCENT_LT, (ld.edKind == "refusals") and "Редактирование отказа" or "Редактирование вопроса")
                imgui.Separator()
                imgui.PushItemWidth(-1)
                imgui.TextColored(C_DIM, "Название кнопки:")
                imgui.InputText("##ldelbl", ld.edLabelBuf, ffi.sizeof(ld.edLabelBuf))
                imgui.TextColored(C_DIM, "Текст в чат (поддерживает {nick}, {tag}, {rank}, {ru_name}, {sex}, {my_id}):")
                imgui.InputTextMultiline("##ldetxt", ld.edTextBuf, ffi.sizeof(ld.edTextBuf), imgui.ImVec2(-1, -44))
                imgui.PopItemWidth()

                if imgui.Button(ic("FLOPPY_DISK") .. "Сохранить пункт##ldsv", imgui.ImVec2(150, 28)) then
                    local lbl = ffi.string(ld.edLabelBuf)
                    local txt = ffi.string(ld.edTextBuf)
                    if #lbl > 0 and #txt > 0 then
                        local rec = { label = lbl, icon = (ld.edKind == "refusals") and "XMARK" or "COMMENT", text = txt }
                        if ld.edIdx > 0 and list[ld.edIdx] then list[ld.edIdx] = rec
                        else list[#list + 1] = rec; ld.edIdx = #list end
                        save()
                        notify("Собеседование", "Пункт «" .. lbl .. "» сохранён", "ok", 2.5)
                    end
                end
                if ld.edIdx > 0 and list[ld.edIdx] then
                    imgui.SameLine()
                    if imgui.Button(ic("TRASH") .. "Удалить##lddel", imgui.ImVec2(110, 28)) then
                        table.remove(list, ld.edIdx); ld.edIdx = 0; save()
                    end
                end
                imgui.EndChild()
                imgui.EndTabItem()
            end
            imgui.EndTabBar()
        end
    end

    -- Отдельное 3-колоночное окно Собеседования (по стилю Референса 4 в Native Dark)
    function SMART.drawInterviewWindow()
        local ld = SMART.leader
        if not SMART.isLeaderRank() then
            ld.interviewOpen[0] = false
            return
        end
        local st = getTargetStatus()
        if st.id ~= ld.intProgressTargetId then
            SMART.intProgress = {}
            ld.intProgressTargetId = st.id
        end
        local p = { id = tostring(st.id), _expectedNick = st.nick }

        local doneCnt = 0
        for _ in pairs(SMART.intProgress) do doneCnt = doneCnt + 1 end

        local sw, sh = getScreenResolution()
        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh / 2), imgui.Cond.Appearing, imgui.ImVec2(0.5, 0.5))
        imgui.SetNextWindowSize(imgui.ImVec2(860, 425), imgui.Cond.FirstUseEver)
        local rnd = math.min(14, settings.uiRounding or 10)
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, rnd)
        imgui.PushStyleVarFloat(imgui.StyleVar.ChildRounding, math.max(6, rnd - 2))
        imgui.PushStyleVarFloat(imgui.StyleVar.FrameRounding, math.max(6, rnd - 2))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(12, 10))
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, 0.96))
        imgui.PushStyleColor(imgui.Col.Border, C_ACCENT)

        local flags = imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.NoCollapse
        if imgui.Begin("##ph_interview", ld.interviewOpen, flags) then
            imgui.SetWindowFontScale(settings.uiScale or 1.0)
            local winW = imgui.GetWindowWidth()
            local hdrTxt = ic("USER_POLICE") .. "Проведение собеседования" .. (doneCnt > 0 and ("  •  Пройдено шагов: " .. doneCnt) or "")
            local tw = imgui.CalcTextSize(hdrTxt).x
            imgui.SetCursorPosX(math.max(12, (winW - tw) * 0.5 - 12))
            pushFontBig()
            imgui.TextColored(C_TEXT, hdrTxt)
            popFontBig()
            imgui.SameLine(math.max(20, winW - 36))
            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0, 0, 0, 0))
            imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.74, 0.20, 0.24, 0.90))
            if imgui.Button((icOnly("XMARK") ~= "" and icOnly("XMARK") or "X") .. "##intclose", imgui.ImVec2(24, 24)) then
                ld.interviewOpen[0] = false
            end
            imgui.PopStyleColor(2)

            -- Живая шапка цели: статус-индикатор (Ник [ID] • LVL X) + [ID] + [Ближ.] + [Сброс прогресса]
            local dotCol = (st.status == "online" and C_OK)
                or (st.status == "online_far" and C_GOLD)
                or ((st.status == "offline" or st.status == "swapped") and C_BAD)
                or C_WARN
            local barBg = (st.status == "offline" or st.status == "swapped")
                and imgui.ImVec4(0.26, 0.08, 0.10, 0.88) or C_BG_CARD
            imgui.PushStyleColor(imgui.Col.ChildBg, barBg)
            imgui.PushStyleColor(imgui.Col.Border, (st.status == "offline" or st.status == "swapped") and C_BAD or C_BORDER)
            imgui.BeginChild("##int_hdr", imgui.ImVec2(0, 38), true, imgui.WindowFlags.NoScrollbar)
            imgui.SetCursorPosY(9)
            if st.canAct then
                local lvl = (st.info and st.info.score) or sampGetPlayerScore(st.id) or 0
                imgui.TextColored(dotCol, "●")
                imgui.SameLine(0, 5)
                imgui.TextColored(C_TEXT, st.nick .. " [" .. st.id .. "]")
                imgui.SameLine(0, 6)
                imgui.TextColored(C_ACCENT_LT, "• LVL " .. tostring(lvl))
            elseif st.status == "offline" or st.status == "swapped" then
                imgui.TextColored(C_BAD, "● " .. st.shortBadge .. ": " .. (st.lockedNick ~= "" and st.lockedNick or ("ID " .. st.id)))
            else
                imgui.TextColored(C_WARN, "● Кандидат не выбран — введи ID или нажми «Ближ.»")
            end

            local hdrW = imgui.GetWindowWidth()
            imgui.SameLine(math.max(260, hdrW - 318))
            imgui.SetCursorPosY(6)
            imgui.TextColored(C_DIM, "ID:")
            imgui.SameLine(0, 4)
            imgui.PushItemWidth(56)
            if imgui.InputInt("##int_tid", targetId, 0, 0) then
                setTarget(targetId[0])
            end
            imgui.PopItemWidth()
            imgui.SameLine(0, 6)
            if imgui.Button(ic("CROSSHAIRS") .. "Ближ.##int_near", imgui.ImVec2(72, 24)) then
                local nid = nearestPlayer(15)
                if nid >= 0 then
                    setTarget(nid)
                else
                    notify("Собеседование", "Рядом нет игроков в радиусе 15м", "warn", 2.5)
                end
            end
            imgui.SameLine(0, 6)
            if imgui.Button(ic("ROTATE_LEFT") .. "Сброс прогресса##int_rst", imgui.ImVec2(142, 24)) then
                SMART.intProgress = {}
                notify("Собеседование", "Прогресс шагов сброшен", "info", 2.0)
            end
            imgui.EndChild()
            imgui.PopStyleColor(2)

            local availW = imgui.GetContentRegionAvail().x
            local col1W = math.floor(availW * 0.34)
            local col2W = math.floor(availW * 0.35)
            local col3W = math.max(170, availW - col1W - col2W - 16)
            local colH = math.max(230, imgui.GetContentRegionAvail().y - 4)
            local btnBlue = imgui.ImVec4(C_ACCENT.x * 0.44, C_ACCENT.y * 0.52, C_ACCENT.z * 0.68, 0.94)
            local btnBlueHov = imgui.ImVec4(C_ACCENT.x * 0.62, C_ACCENT.y * 0.68, C_ACCENT.z * 0.86, 1.0)
            local btnDone = imgui.ImVec4(0.14, 0.42, 0.28, 0.94)
            local btnDoneHov = imgui.ImVec4(0.18, 0.54, 0.36, 1.0)

            -- Колонка 1: Основное
            imgui.PushStyleColor(imgui.Col.ChildBg, C_BG_CARD)
            imgui.BeginChild("##int_c1", imgui.ImVec2(col1W, colH), true)
            local h1 = ic("CLIPBOARD") .. "Основное"
            imgui.SetCursorPosX(math.max(8, (col1W - imgui.CalcTextSize(h1).x) * 0.5))
            imgui.TextColored(C_ACCENT_LT, h1)
            imgui.Separator()
            for i, it in ipairs(ld.cfg.main or {}) do
                local key = "m_" .. i
                local isDone = SMART.intProgress[key] == true
                local lbl = (isDone and "✓ " or ic(it.icon or "PLAY")) .. (it.label or "") .. "##im_" .. i
                imgui.PushStyleColor(imgui.Col.Button, isDone and btnDone or btnBlue)
                imgui.PushStyleColor(imgui.Col.ButtonHovered, isDone and btnDoneHov or btnBlueHov)
                if imgui.Button(lbl, imgui.ImVec2(-1, 38)) then
                    if it.cmdInvite then
                        if not st.canAct or st.id < 0 or not sampIsPlayerConnected(st.id) or playerName(st.id) ~= st.nick then
                            local msg = (not st.canAct and st.reason) or ("Игрок вышел или ID [" .. tostring(st.id) .. "] занял другой — /invite отменён!")
                            notify("Опасность (офф/смена ID)!", msg, "alert", 4.5)
                        else
                            runText(it.text, p)
                            SMART.intProgress[key] = true
                        end
                    else
                        runText(it.text, p)
                        SMART.intProgress[key] = true
                    end
                end
                imgui.PopStyleColor(2)
            end
            imgui.EndChild()
            imgui.PopStyleColor(1)

            imgui.SameLine(0, 8)

            -- Колонка 2: Дополнительно
            imgui.PushStyleColor(imgui.Col.ChildBg, C_BG_CARD)
            imgui.BeginChild("##int_c2", imgui.ImVec2(col2W, colH), true)
            local h2 = ic("COMMENT") .. "Дополнительно"
            imgui.SetCursorPosX(math.max(8, (col2W - imgui.CalcTextSize(h2).x) * 0.5))
            imgui.TextColored(C_ACCENT_LT, h2)
            imgui.Separator()
            for i, it in ipairs(ld.cfg.extra or {}) do
                local key = "e_" .. i
                local isDone = SMART.intProgress[key] == true
                local lbl = (isDone and "✓ " or ic(it.icon or "COMMENT")) .. (it.label or "") .. "##ie_" .. i
                imgui.PushStyleColor(imgui.Col.Button, isDone and btnDone or btnBlue)
                imgui.PushStyleColor(imgui.Col.ButtonHovered, isDone and btnDoneHov or btnBlueHov)
                if imgui.Button(lbl, imgui.ImVec2(-1, 38)) then
                    runText(it.text, p)
                    SMART.intProgress[key] = true
                end
                imgui.PopStyleColor(2)
            end
            imgui.EndChild()
            imgui.PopStyleColor(1)

            imgui.SameLine(0, 8)

            -- Колонка 3: Отказы + своя причина отказа
            imgui.PushStyleColor(imgui.Col.ChildBg, C_BG_CARD)
            imgui.BeginChild("##int_c3", imgui.ImVec2(col3W, colH), true)
            local h3 = ic("XMARK") .. "Отказы"
            imgui.SetCursorPosX(math.max(8, (col3W - imgui.CalcTextSize(h3).x) * 0.5))
            imgui.TextColored(C_BAD, h3)
            imgui.Separator()
            imgui.BeginChild("##int_reflist", imgui.ImVec2(0, -64), false)
            for i, it in ipairs(ld.cfg.refusals or {}) do
                local key = "r_" .. i
                local isDone = SMART.intProgress[key] == true
                local prefix = isDone and "✓ " or "  "
                if imgui.Selectable(prefix .. (it.label or "") .. "##ir_" .. i, isDone, 0, imgui.ImVec2(-1, 24)) then
                    runText(it.text, p)
                    SMART.intProgress[key] = true
                end
            end
            imgui.EndChild()
            imgui.Separator()
            imgui.PushItemWidth(-1)
            imgui.InputTextWithHint("##int_custref", "Своя причина отказа...", ld.customRefusalBuf, ffi.sizeof(ld.customRefusalBuf))
            imgui.PopItemWidth()
            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.56, 0.18, 0.22, 0.92))
            imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.72, 0.22, 0.26, 1.00))
            if imgui.Button(ic("XMARK") .. "Отказать##int_custref_go", imgui.ImVec2(-1, 26)) then
                local rsn = ffi.string(ld.customRefusalBuf):gsub("^%s+", ""):gsub("%s+$", "")
                if #rsn == 0 then rsn = "Не подходит по критериям" end
                runText("К сожалению, вынужден{sex} вам отказать. Причина: " .. rsn .. ".\n/me вернул{sex} документы гражданину", p)
                SMART.intProgress["r_custom"] = true
                setString(ld.customRefusalBuf, "")
            end
            imgui.PopStyleColor(2)
            imgui.EndChild()
            imgui.PopStyleColor(1)
        end
        imgui.End()
        imgui.PopStyleColor(2)
        imgui.PopStyleVar(4)
    end

    -- Лидер Фаст-меню (Alt+L / /lfast)
    function SMART.drawLeaderFastWindow()
        local ld = SMART.leader
        local st = getTargetStatus()
        local sw, sh = getScreenResolution()
        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh / 2), imgui.Cond.Appearing, imgui.ImVec2(0.5, 0.5))
        imgui.SetNextWindowSize(imgui.ImVec2(370, 0), imgui.Cond.Always)
        local rnd = math.min(14, settings.uiRounding or 10)
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, rnd)
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(14, 12))
        imgui.PushStyleColor(imgui.Col.Border, C_ACCENT)

        if imgui.Begin("##ph_lfast", ld.fastOpen, imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.NoCollapse + imgui.WindowFlags.AlwaysAutoResize) then
            imgui.SetWindowFontScale(settings.uiScale or 1.0)
            pushFontBig()
            imgui.TextColored(C_ACCENT_LT, ic("BADGE_SHERIFF") .. "Лидер Фаст-меню")
            popFontBig()
            imgui.SameLine(imgui.GetWindowWidth() - 34)
            if imgui.SmallButton((icOnly("XMARK") ~= "" and icOnly("XMARK") or "X") .. "##lfclose") then
                ld.fastOpen[0] = false
            end
            if st.canAct then
                imgui.TextColored(C_OK, "● Цель: " .. st.nick .. " [" .. st.id .. "]")
            else
                imgui.TextColored(C_WARN, "● Цель не выбрана — наведи ПКМ или введи ID")
            end
            imgui.Separator()

            imgui.PushItemWidth(74)
            imgui.InputInt("Ранг##lfrnk", ld.rankBuf, 1, 1)
            if ld.rankBuf[0] < 1 then ld.rankBuf[0] = 1 end
            if ld.rankBuf[0] > 9 then ld.rankBuf[0] = 9 end
            imgui.PopItemWidth()
            imgui.SameLine(0, 8)
            imgui.PushItemWidth(-1)
            imgui.InputTextWithHint("##lfrsn", "Причина (fwarn/uninvite)...", ld.reasonBuf, ffi.sizeof(ld.reasonBuf))
            imgui.PopItemWidth()
            imgui.Separator()

            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.16, 0.44, 0.78, 0.94))
            if imgui.Button(ic("COMMENT") .. "Собеседование (3 колонки)", imgui.ImVec2(-1, 32)) then
                ld.fastOpen[0] = false
                SMART.openInterview()
            end
            imgui.PopStyleColor(1)
            if imgui.Button(ic("ID_CARD") .. "Попросить документы", imgui.ImVec2(-1, 29)) then
                local docIt = ld.cfg.main and ld.cfg.main[2]
                if docIt then runText(docIt.text, { id = tostring(st.id), _expectedNick = st.nick }) end
                ld.fastOpen[0] = false
            end
            if imgui.Button(ic("PLUS") .. "Пригласить (/invite)", imgui.ImVec2(-1, 29)) then SMART.runLeaderCmd("invite"); ld.fastOpen[0] = false end
            if imgui.Button(ic("STAR") .. "Выдать ранг (/giverank)", imgui.ImVec2(-1, 29)) then SMART.runLeaderCmd("giverank"); ld.fastOpen[0] = false end
            if imgui.Button(ic("TRIANGLE_EXCLAMATION") .. "Выдать выговор (/fwarn)", imgui.ImVec2(-1, 29)) then SMART.runLeaderCmd("fwarn"); ld.fastOpen[0] = false end
            if imgui.Button(ic("CHECK") .. "Снять выговор (/unfwarn)", imgui.ImVec2(-1, 29)) then SMART.runLeaderCmd("unfwarn"); ld.fastOpen[0] = false end
            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.56, 0.18, 0.22, 0.92))
            if imgui.Button(ic("XMARK") .. "Уволить (/uninvite)", imgui.ImVec2(-1, 29)) then SMART.runLeaderCmd("uninvite"); ld.fastOpen[0] = false end
            imgui.PopStyleColor(1)
        end
        imgui.End()
        imgui.PopStyleColor(1)
        imgui.PopStyleVar(2)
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
    if imgui.IsItemHovered() then imgui.SetTooltip("Выбрать иконку для кнопки в Фаст/Pie меню") end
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

    imgui.Checkbox("В быстром меню (ПКМ + Alt+Q)", ed.fast)
    imgui.SameLine()
    -- Кнопка назначения персонального хоткея
    local hkLabel = ed.capturingKey and "Нажми клавишу (Esc — отмена)..." or (ic("KEYBOARD") .. "Бинд: " .. formatHotkey(ed.hotkey))
    imgui.PushStyleColor(imgui.Col.Button, ed.capturingKey and imgui.ImVec4(0.68, 0.42, 0.12, 0.95) or C_BTN)
    if imgui.SmallButton(hkLabel .. "##edhk") then
        ed.capturingKey = not ed.capturingKey
    end
    imgui.PopStyleColor(1)
    if ed.hotkey and ed.hotkey.key then
        imgui.SameLine()
        if imgui.SmallButton("X##clrhk") then ed.hotkey = nil; ed.capturingKey = false end
    end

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
        { "{pause}", "Пошаговая пауза (Enter / кнопка)" }, { "{pause:Подсказка}", "Пауза с подсказкой шага" }, { "{siren}", "Мигалки" },
    }
    local rowW, curW = imgui.GetContentRegionAvail().x, 0
    for ti, tg in ipairs(tags) do
        local bw = imgui.CalcTextSize(tg[1]).x + 14
        if curW > 0 and (curW + bw) > rowW then curW = 0
        elseif curW > 0 then imgui.SameLine(0, 4) end
        curW = curW + bw + 4
        if imgui.SmallButton(tg[1] .. "##tg" .. ti) then
            local curT = ffi.string(ed.text)
            if tg[1]:sub(1, 6) == "{pause" then
                local sep = (#curT > 0 and curT:sub(-1) ~= "\n") and "\n" or ""
                setString(ed.text, curT .. sep .. tg[1] .. "\n")
            else
                setString(ed.text, curT .. tg[1])
            end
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

            imgui.Separator()
            imgui.TextColored(C_ACCENT_LT, ic("BOLT") .. "Автозаполнение из /stats")
            imgui.TextColored(C_DIM, "(Экспериментальная функция)")
            if imgui.Button(ic("ARROWS_ROTATE") .. "Заполнить профиль из /stats##autofill_stats", imgui.ImVec2(-1, 28)) then
                SMART.startStatsAutoFill()
            end
            if SMART.statsFill and #SMART.statsFill.lastMsg > 0 then
                imgui.TextColored(C_OK, SMART.statsFill.lastMsg)
            end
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
            imgui.TextColored(C_ACCENT_LT, ic("CLOUD_ARROW_DOWN") .. "Обновление скрипта (v" .. SMART.UPD.curVer .. ")")
            imgui.PushItemWidth(-1)
            if imgui.InputTextWithHint("##updurl", "Ссылка на version.json или .lua (GitHub Raw / Google Диск)", setBuf.updateUrl, ffi.sizeof(setBuf.updateUrl)) then
                settings.updateUrl = ffi.string(setBuf.updateUrl); save()
            end
            imgui.PopItemWidth()
            local U = SMART.UPD
            local uCol = (U.state == "available" or U.state == "done") and C_OK or (U.state == "error" and C_BAD or (U.state == "checking" and C_GOLD or C_DIM))
            imgui.TextColored(uCol, U.msg)
            if U.changelog and #U.changelog > 0 then
                imgui.TextWrapped(U.changelog)
            end
            if imgui.Button(ic("ARROWS_ROTATE") .. (U.busy and "Загрузка..." or "Проверить обновления") .. "##chkupd", imgui.ImVec2(195, 26)) and not U.busy then
                SMART.checkUpdate()
            end
            if U.dlUrl and #U.dlUrl > 0 and (U.state == "available" or U.state == "uptodate") and not U.busy then
                imgui.SameLine()
                imgui.PushStyleColor(imgui.Col.Button, U.state == "available" and imgui.ImVec4(0.14, 0.56, 0.34, 0.95) or C_BTN)
                local bTxt = (U.state == "available") and ("Обновить до v" .. tostring(U.remoteVer)) or "Переустановить"
                if imgui.Button(ic("DOWNLOAD") .. bTxt .. "##instupd", imgui.ImVec2(-1, 26)) then
                    SMART.installUpdate()
                end
                imgui.PopStyleColor(1)
            end
            imgui.EndChild()
            imgui.EndTabItem()
        end

        -- ---------- 2. ГРАФИКА И ОФОРМЛЕНИЕ (ВСЕ ВИЗУАЛЬНЫЕ НАСТРОЙКИ В ОДНОМ МЕСТЕ) ----------
        if imgui.BeginTabItem(ic("PALETTE") .. "Графика") then
            if imgui.BeginTabBar("##gfxsub") then
                -- 2.1 ТЕМЫ И ГРАДИЕНТ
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
                    imgui.Dummy(imgui.ImVec2(0, 6))
                    if imgui.Button(ic("ROTATE_LEFT") .. "Сбросить в нативный стиль", imgui.ImVec2(-1, 26)) then
                        settings.uiAlpha, settings.hudAlpha = 0.96, 0.88
                        settings.uiRounding, settings.uiScale, settings.uiBorder, settings.actionCols = 10, 1.0, 1.0, 2
                        settings.gradMode, settings.gradSpeed = 0, 1.0
                        settings.bgAnimMode, settings.bgAnimAlpha, settings.bgAnimSpeed, settings.bgCustomFile = 0, 0.42, 1.0, ""
                        settings.menuIcons, settings.fastNumbers = true, true
                        settings.pieScale, settings.pieBigFont, settings.pieAlpha, settings.pieGap, settings.pieCenterR = 1.05, true, 0.88, 3, 28
                        settings.pieUseTheme = false
                        settings.pieBgR, settings.pieBgG, settings.pieBgB = 0.08, 0.10, 0.15
                        settings.pieHovR, settings.pieHovG, settings.pieHovB = 0.22, 0.52, 0.96
                        settings.pieTxtR, settings.pieTxtG, settings.pieTxtB = 0.94, 0.96, 1.00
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
                                settings.gradMode = gm
                                applyTheme(); save()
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
                        local gdl = imgui.GetWindowDrawList()
                        drawGradientRect(gdl, gp, imgui.ImVec2(gp.x + gw, gp.y + 14), false, 1.0)
                        imgui.Dummy(imgui.ImVec2(gw, 16))
                    else
                        imgui.TextColored(C_DIM, "Включи Custom Gradient или Rainbow — перелив подхватят и все живые фоны (даже Black Fire!).")
                    end
                    imgui.EndChild()
                    imgui.EndTabItem()
                end

                -- 2.2 ФОНЫ И ГИФКИ
                if imgui.BeginTabItem(ic("FIRE") .. "Фоны и Гифки") then
                    imgui.BeginChild("##uibg", imgui.ImVec2(0, 0), true)
                    imgui.TextColored(C_ACCENT_LT, ic("EYE") .. "Анимированный фон (60 FPS) или своя GIF / картинка")
                    imgui.Separator()
                    imgui.PushItemWidth(260)
                    if imgui.BeginCombo("Режим фона##bgmode", BG_ANIM_MODES[settings.bgAnimMode] or BG_ANIM_MODES[0]) then
                        for _, bm in ipairs({ 0, 1, 2, 3, 4, 5, 7, 6 }) do
                            if imgui.Selectable(BG_ANIM_MODES[bm], settings.bgAnimMode == bm) then
                                settings.bgAnimMode = bm
                                if bm == 6 then
                                    BG.scan()
                                    if (settings.bgCustomFile or "") == "" and #BG.files > 0 then
                                        settings.bgCustomFile = BG.files[1].name
                                        BG.custom.loadedName = nil
                                    end
                                end
                                applyTheme(); save()
                            end
                        end
                        imgui.EndCombo()
                    end
                    imgui.PopItemWidth()

                    -- Быстрые кнопки выбора живых 60 FPS фонов в 1 клик
                    imgui.TextColored(C_DIM, "Быстрый выбор:")
                    for bi, bm in ipairs({ 0, 1, 2, 3, 4, 5, 7, 6 }) do
                        local sel = (settings.bgAnimMode == bm)
                        if sel then imgui.PushStyleColor(imgui.Col.Button, C_ACCENT) end
                        if imgui.SmallButton(BG_ANIM_MODES[bm] .. "##bgchip" .. bm) then
                            settings.bgAnimMode = bm
                            if bm == 6 then BG.scan() end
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
                            if #BG.files == 0 then
                                imgui.TextColored(C_DIM, "Папка пуста (PoliceHelper\\backgrounds\\)")
                            end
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
                        if BG.custom.err then
                            imgui.TextColored(C_BAD, "Ошибка: " .. BG.custom.err)
                        elseif #BG.custom.info > 0 then
                            imgui.TextColored(C_OK, "Загружено: " .. BG.custom.info)
                        else
                            imgui.TextColored(C_DIM, "Кидай .gif/.png/.jpg в moonloader\\PoliceHelper\\backgrounds\\")
                        end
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

                -- 2.3 ОКНА, ИКОНКИ И ВНЕШНИЙ ВИД PIE-МЕНЮ
                if imgui.BeginTabItem(ic("SLIDERS") .. "Окна, Иконки и Pie") then
                    local half = (imgui.GetContentRegionAvail().x - 8) / 2
                    imgui.BeginChild("##uigeom", imgui.ImVec2(half, 0), true)
                    imgui.TextColored(C_ACCENT_LT, ic("SLIDERS") .. "Окна, HUD и иконки")
                    imgui.Separator()
                    local uch = false
                    if imgui.SliderFloat("Прозрачность меню", ui.uiAlpha, 0.55, 1.00) then uch = true end
                    if imgui.SliderFloat("Прозрачность HUD", ui.hudAlpha, 0.35, 1.00) then uch = true end
                    if imgui.SliderInt("Скругление углов", ui.uiRounding, 0, 18) then uch = true end
                    if imgui.SliderFloat("Масштаб шрифта", ui.uiScale, 0.80, 1.35) then uch = true end
                    if imgui.SliderFloat("Толщина рамок", ui.uiBorder, 0.0, 2.5) then uch = true end
                    imgui.TextColored(C_DIM, "Колонок в «Действия»:")
                    imgui.SameLine()
                    if imgui.RadioButtonIntPtr("1", ui.actionCols, 1) then uch = true end
                    imgui.SameLine()
                    if imgui.RadioButtonIntPtr("2", ui.actionCols, 2) then uch = true end
                    imgui.SameLine()
                    if imgui.RadioButtonIntPtr("3", ui.actionCols, 3) then uch = true end
                    imgui.Separator()
                    if imgui.Checkbox("Показывать иконки в Фаст/Pie меню##micons", ui.menuIcons) then uch = true end
                    if imgui.Checkbox("Показывать цифры [1..9] в Фаст меню##fnums", ui.fastNumbers) then uch = true end
                    if uch then
                        settings.uiAlpha, settings.hudAlpha = ui.uiAlpha[0], ui.hudAlpha[0]
                        settings.uiRounding, settings.uiScale = ui.uiRounding[0], ui.uiScale[0]
                        settings.uiBorder, settings.actionCols = ui.uiBorder[0], ui.actionCols[0]
                        settings.menuIcons, settings.fastNumbers = ui.menuIcons[0], ui.fastNumbers[0]
                        applyTheme(); save()
                    end
                    imgui.EndChild()

                    imgui.SameLine()
                    imgui.BeginChild("##uipielook", imgui.ImVec2(0, 0), true)
                    imgui.TextColored(C_ACCENT_LT, ic("COMPASS") .. "Внешний вид Pie-меню")
                    imgui.Separator()
                    local function applyPieStyle(sc, bigF, al, gap, cr, useTh, br, bg, bb, hr, hg, hb, tr, tg, tb)
                        settings.pieScale, settings.pieBigFont, settings.pieAlpha, settings.pieGap, settings.pieCenterR = sc, bigF, al, gap, cr
                        settings.pieUseTheme = useTh
                        settings.pieBgR, settings.pieBgG, settings.pieBgB = br, bg, bb
                        settings.pieHovR, settings.pieHovG, settings.pieHovB = hr, hg, hb
                        settings.pieTxtR, settings.pieTxtG, settings.pieTxtB = tr, tg, tb
                        syncUi(); save()
                    end
                    if imgui.SmallButton("Тёмный##pst1") then
                        applyPieStyle(1.05, true, 0.90, 3, 28, false, 0.07, 0.09, 0.14, 0.22, 0.52, 0.96, 0.94, 0.96, 1.00)
                    end
                    imgui.SameLine(0, 4)
                    if imgui.SmallButton("Огненный##pst2") then
                        applyPieStyle(1.05, true, 0.90, 3, 28, false, 0.09, 0.04, 0.03, 0.92, 0.32, 0.06, 1.00, 0.92, 0.78)
                    end
                    imgui.SameLine(0, 4)
                    if imgui.SmallButton("В цвет темы##pst3") then
                        applyPieStyle(1.05, true, 0.86, 3, 28, true, settings.bgR, settings.bgG, settings.bgB, settings.accentR, settings.accentG, settings.accentB, 0.95, 0.97, 1.00)
                    end
                    imgui.SameLine(0, 4)
                    if imgui.SmallButton("Стекло##pst4") then
                        applyPieStyle(1.00, true, 0.62, 6, 34, false, 0.06, 0.08, 0.12, 0.28, 0.64, 1.00, 0.96, 0.98, 1.00)
                    end
                    imgui.Separator()
                    local pch = false
                    if imgui.SliderFloat("Размер текста и круга##psc", ui.pieScale, 0.70, 1.65) then pch = true end
                    if imgui.Checkbox("Крупный жирный шрифт в Pie##pbf", ui.pieBigFont) then pch = true end
                    if imgui.SliderFloat("Прозрачность Pie##pal", ui.pieAlpha, 0.35, 1.00) then pch = true end
                    if imgui.SliderInt("Зазор секторов##pgap", ui.pieGap, 0, 12) then pch = true end
                    if imgui.SliderInt("Радиус центра##pcr", ui.pieCenterR, 16, 65) then pch = true end
                    if imgui.Checkbox("Брать цвета из текущей темы##puth", ui.pieUseTheme) then pch = true end
                    if not ui.pieUseTheme[0] then
                        if imgui.ColorEdit3("Цвет секторов##pbg", ui.pieBgCol, 0) then pch = true end
                        if imgui.ColorEdit3("Цвет наведения##phv", ui.pieHovCol, 0) then pch = true end
                        if imgui.ColorEdit3("Цвет текста##ptx", ui.pieTxtCol, 0) then pch = true end
                    end
                    if pch then
                        settings.pieScale, settings.pieBigFont, settings.pieAlpha = ui.pieScale[0], ui.pieBigFont[0], ui.pieAlpha[0]
                        settings.pieGap, settings.pieCenterR = ui.pieGap[0], ui.pieCenterR[0]
                        settings.pieUseTheme = ui.pieUseTheme[0]
                        settings.pieBgR, settings.pieBgG, settings.pieBgB = ui.pieBgCol[0], ui.pieBgCol[1], ui.pieBgCol[2]
                        settings.pieHovR, settings.pieHovG, settings.pieHovB = ui.pieHovCol[0], ui.pieHovCol[1], ui.pieHovCol[2]
                        settings.pieTxtR, settings.pieTxtG, settings.pieTxtB = ui.pieTxtCol[0], ui.pieTxtCol[1], ui.pieTxtCol[2]
                        save()
                    end
                    imgui.EndChild()
                    imgui.EndTabItem()
                end
                imgui.EndTabBar()
            end
            imgui.EndTabItem()
        end

        -- ---------- 3. ФУНКЦИИ, НАВОДКА И RP-ЧАТ ----------
        if imgui.BeginTabItem(ic("CROSSHAIRS") .. "Функции и RP-Чат") then
            local half = (imgui.GetContentRegionAvail().x - 8) / 2
            local ch = false
            imgui.BeginChild("##setaim", imgui.ImVec2(half, 0), true)
            imgui.TextColored(C_ACCENT_LT, ic("CROSSHAIRS") .. "Режим наводки (ПКМ)")
            imgui.Separator()
            if imgui.Checkbox("Включить режим наводки (ПКМ)", ui.aimMode) then ch = true end
            if imgui.Checkbox("HUD-карточка цели при ПКМ", ui.aimHud) then ch = true end
            if imgui.Checkbox("Визуальная метка на таргет-игроке", ui.aimMarker) then ch = true end
            if imgui.SliderInt("Дистанция наводки (м)", ui.aimMaxDist, 5, 25) then ch = true end
            if imgui.SliderInt("Удерживать цель (сек)", ui.aimHoldSec, 1, 15) then ch = true end
            imgui.TextColored(C_DIM, "Позиция HUD:")
            imgui.SameLine()
            if imgui.RadioButtonBool("Снизу", settings.aimHudPos == 1) then settings.aimHudPos = 1; save() end
            imgui.SameLine()
            if imgui.RadioButtonBool("Сверху", settings.aimHudPos == 2) then settings.aimHudPos = 2; save() end

            imgui.Separator()
            imgui.TextColored(C_ACCENT_LT, ic("BOLT") .. "Управление и модули")
            if imgui.Checkbox("Pie-меню на колёсико мыши (СКМ)", ui.pieMenu) then ch = true end
            if imgui.Checkbox("Перехват запросов розыска в /r (Alt+Y)", ui.radioIntercept) then ch = true end
            if imgui.Checkbox("Умный штурман /r и /d (Экспериментальная функция)##navcb", SMART.navAlertUi) then
                settings.navAlert = SMART.navAlertUi[0]; save()
            end
            if imgui.Checkbox("Умный контекстный помощник Alt+E (Экспериментальная функция)##ctxcb", SMART.ctxUi) then
                settings.ctxAssist = SMART.ctxUi[0]; save()
                if not settings.ctxAssist then SMART.ctxClear() end
            end
            if imgui.Checkbox("HUD-таймер метки /z (10 мин)", ui.zTimerHud) then ch = true end
            if imgui.Checkbox("Хоткеи (Alt+} меню, Alt+Q быстрое)", ui.hotkeys) then ch = true end
            if imgui.Checkbox("Автовыбор ближайшего при открытии", ui.autoNearest) then ch = true end
            if imgui.Checkbox("Авто Sport режим (/style при посадке)", ui.autoSport) then ch = true end
            imgui.Separator()
            imgui.TextColored(C_ACCENT_LT, ic("LOCATION_DOT") .. "Авто-пробив /find (GPS-трекер)")
            if imgui.SliderInt("Интервал /find (сек)", ui.autoFindSec, 4, 20) then ch = true end
            if imgui.Checkbox("Пауза /find, когда цель рядом (<35м)", ui.autoFindPauseNear) then ch = true end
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
            imgui.TextWrapped("Совет: если нужно отправить фразу без автоформата, поставь в самом начале «\\» (например: \\привет).")
            imgui.EndChild()

            if ch then
                settings.hotkeys, settings.autoNearest = ui.hotkeys[0], ui.autoNearest[0]
                settings.aimMode, settings.aimHud = ui.aimMode[0], ui.aimHud[0]
                settings.aimMarker, settings.aimMaxDist, settings.aimHoldSec = ui.aimMarker[0], ui.aimMaxDist[0], ui.aimHoldSec[0]
                settings.pieMenu, settings.radioIntercept, settings.zTimerHud = ui.pieMenu[0], ui.radioIntercept[0], ui.zTimerHud[0]
                settings.rpChat, settings.rpChatAutoRoute = ui.rpChat[0], ui.rpChatAutoRoute[0]
                settings.rpChatAntiMg, settings.rpChatStripSmiles = ui.rpChatAntiMg[0], ui.rpChatStripSmiles[0]
                settings.autoSport = ui.autoSport[0]
                settings.autoFindSec = ui.autoFindSec[0]
                settings.autoFindPauseNear = ui.autoFindPauseNear[0]
                settings.autoFindHideChat = ui.autoFindHideChat[0]
                save()
            end
            imgui.EndTabItem()
        end

        -- ---------- 4. ФАСТ И PIE МЕНЮ (ИКОНКИ И СОСТАВ) ----------
        local menuTabFlags = 0
        if SMART.focusMenuSetTab then
            menuTabFlags = (imgui.TabItemFlags and imgui.TabItemFlags.SetSelected) or (imgui.lib and imgui.lib.ImGuiTabItemFlags_SetSelected) or 2
            SMART.focusMenuSetTab = false
        end
        if imgui.BeginTabItem(ic("SLIDERS") .. "Фаст и Pie меню", nil, menuTabFlags) then
            SMART.drawMenuSettings()
            imgui.EndTabItem()
        end

        -- ---------- 5. КОНФИГИ / ОБМЕН (LH5:... И .JSON) ----------
        if imgui.BeginTabItem(ic("SHARE_NODES") .. "Конфиги / Обмен") then
            SMART.drawConfigShare()
            imgui.EndTabItem()
        end
        imgui.EndTabBar()
    end
end

-- =====================================================================
-- ГЛАВНОЕ ОКНО (С САЙДБАРОМ)
-- =====================================================================
local NAV_TABS = {
    { id = 1,  icon = "BOLT",          label = "Действия" },
    { id = 2,  icon = "GAVEL",         label = "Розыск (УК)" },
    { id = 3,  icon = "CAR",           label = "Штрафы (ПДД)" },
    { id = 4,  icon = "USERS",         label = "Игроки рядом" },
    { id = 5,  icon = "CLOCK",         label = "Патруль и /z" },
    { id = 6,  icon = "WALKIE_TALKIE", label = "Рация и /d" },
    { id = 11, icon = "BADGE_SHERIFF", label = "Лидер" },
    { id = 7,  icon = "NOTE_STICKY",   label = "Справочник" },
    { id = 8,  icon = "PEN_TO_SQUARE", label = "Редактор" },
    { id = 9,  icon = "GEAR",          label = "Настройки" },
}

imgui.OnFrame(
    function() return menuOpen[0] end,
    function(player)
        player.HideCursor = false
        updateAnimatedAccent(os.clock())
        local sw, sh = getScreenResolution()
        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh / 2), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
        imgui.SetNextWindowSize(imgui.ImVec2(900, 620), imgui.Cond.FirstUseEver)

        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(0, 0))
        local open = imgui.Begin("##PoliceHelperMain", menuOpen, imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.NoCollapse)
        imgui.PopStyleVar(1)

        if open then
            imgui.SetWindowFontScale(settings.uiScale or 1.0)
            local winPos = imgui.GetWindowPos()
            local winSz  = imgui.GetWindowSize()
            local winH   = winSz.y
            local mainDl = imgui.GetWindowDrawList()

            -- Анимированный фон / Гифка (под сайдбаром и контентом)
            BG.draw(mainDl, winPos, winSz)

            -- НАТИВНАЯ ВЕРХНЯЯ ШАПКА ОКНА (перетаскивается в 1 клик как обычное окно Windows)
            local hdrH = 34
            mainDl:AddRectFilled(winPos, imgui.ImVec2(winPos.x + winSz.x, winPos.y + hdrH), imgui.GetColorU32Vec4(C_BG_SIDEBAR), 0)
            mainDl:AddLine(imgui.ImVec2(winPos.x, winPos.y + hdrH), imgui.ImVec2(winPos.x + winSz.x, winPos.y + hdrH), imgui.GetColorU32Vec4(C_BORDER), 1.0)
            if (settings.gradMode or 0) > 0 then
                drawGradientRect(mainDl, winPos, imgui.ImVec2(winPos.x + winSz.x, winPos.y + 2.5), false, 0.95)
            end

            imgui.SetCursorPos(imgui.ImVec2(14, 9))
            imgui.TextColored(C_ACCENT_LT, ic("BADGE_SHERIFF"))
            imgui.SameLine(0, 4)
            imgui.TextColored(C_TEXT, "Luke's Helper")
            imgui.SameLine(0, 8)
            imgui.TextColored(C_DIM, "v" .. SMART.UPD.curVer .. "  •  " .. patrolUnitTag() .. "  •  #" .. serverNumber())

            local updAvail = (SMART.UPD.state == "available")
            local updW = updAvail and 138 or 108
            imgui.SetCursorPos(imgui.ImVec2(math.max(260, winSz.x - updW - 46), 5))
            if updAvail then imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.14, 0.56, 0.34, 0.95)) end
            local updBtnLbl = updAvail
                and (ic("DOWNLOAD") .. "Обновить v" .. tostring(SMART.UPD.remoteVer) .. "##sbupd")
                or (ic("ARROWS_ROTATE") .. (SMART.UPD.busy and "Проверка..." or "Обновить") .. "##sbupd")
            if imgui.Button(updBtnLbl, imgui.ImVec2(updW, 24)) and not SMART.UPD.busy then
                if updAvail then SMART.installUpdate() else SMART.checkUpdate() end
            end
            if updAvail then imgui.PopStyleColor(1) end

            imgui.SameLine(0, 6)
            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0, 0, 0, 0))
            imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.74, 0.20, 0.24, 0.92))
            imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(0.60, 0.16, 0.20, 1.00))
            if imgui.Button((icOnly("XMARK") ~= "" and icOnly("XMARK") or "X") .. "##closemain", imgui.ImVec2(28, 24)) then
                menuOpen[0] = false
            end
            imgui.PopStyleColor(3)

            local bodyH = math.max(120, winH - hdrH)
            imgui.SetCursorPos(imgui.ImVec2(0, hdrH))

            -- ЛЕВЫЙ САЙДБАР
            imgui.PushStyleColor(imgui.Col.ChildBg, C_BG_SIDEBAR)
            imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(10, 10))
            imgui.BeginChild("##ph_sidebar", imgui.ImVec2(198, bodyH), true, imgui.WindowFlags.AlwaysUseWindowPadding + imgui.WindowFlags.NoScrollbar)

            imgui.PushStyleColor(imgui.Col.ChildBg, C_BG_CARD)
            imgui.BeginChild("##ph_officer", imgui.ImVec2(0, 48), true, imgui.WindowFlags.NoScrollbar)
            local nameDisplay = (settings.ruName ~= "" and settings.ruName) or settings.callsign
            imgui.TextColored(C_TEXT, ic("USER_POLICE") .. nameDisplay)
            imgui.TextColored(C_DIM, settings.rank .. "  [" .. settings.tag .. "]")
            imgui.EndChild()
            imgui.PopStyleColor(1)

            imgui.Dummy(imgui.ImVec2(0, 4))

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
                imgui.PushStyleVarVec2(imgui.StyleVar.ButtonTextAlign, imgui.ImVec2(0.05, 0.5))
                if imgui.Button("  " .. ic(t.icon) .. t.label .. "##nav" .. t.id, imgui.ImVec2(-1, 27)) then
                    activeTab = t.id
                end
                imgui.PopStyleVar(1)
                imgui.PopStyleColor(2)

                if active then
                    dl:AddRectFilled(imgui.ImVec2(pos.x, pos.y + 4), imgui.ImVec2(pos.x + 3.5, pos.y + 23), imgui.GetColorU32Vec4(C_ACCENT), 2)
                end
            end

            imgui.SetCursorPosY(math.max(imgui.GetCursorPosY() + 6, bodyH - 108))
            imgui.Separator()
            imgui.Dummy(imgui.ImVec2(0, 2))

            local aimCol = settings.aimMode and imgui.ImVec4(0.14, 0.38, 0.30, 0.90) or C_BTN
            imgui.PushStyleColor(imgui.Col.Button, aimCol)
            if imgui.Button(ic("CROSSHAIRS") .. (settings.aimMode and "Наводка ПКМ: ВКЛ" or "Наводка ПКМ: ВЫКЛ"), imgui.ImVec2(-1, 26)) then
                settings.aimMode = not settings.aimMode
                ui.aimMode[0] = settings.aimMode
                save()
            end
            imgui.PopStyleColor(1)

            if imgui.Button(ic("BOLT") .. "Быстрое меню (Alt+Q)", imgui.ImVec2(-1, 26)) then
                menuOpen[0] = false
                quickOpen[0] = true
            end

            if busy then
                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.58, 0.16, 0.20, 0.95))
                if imgui.Button(ic("STOP") .. "Стоп (Ctrl+Alt)", imgui.ImVec2(-1, 26)) then
                    cancelFlag = true
                end
                imgui.PopStyleColor(1)
            else
                imgui.TextColored(C_DIM, "Alt+} меню • СКМ Pie")
            end

            imgui.EndChild()
            imgui.PopStyleVar(1)
            imgui.PopStyleColor(1)

            -- ПРАВАЯ РАБОЧАЯ ЗОНА (прозрачная, если включён живой фон/гифка)
            imgui.SameLine(0, 0)
            local contentBg = ((settings.bgAnimMode or 0) > 0) and imgui.ImVec4(0, 0, 0, 0) or C_BG_MAIN
            imgui.PushStyleColor(imgui.Col.ChildBg, contentBg)
            imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(14, 10))
            imgui.BeginChild("##ph_content", imgui.ImVec2(0, bodyH), false, imgui.WindowFlags.AlwaysUseWindowPadding)

            drawTopTargetBar()
            imgui.Dummy(imgui.ImVec2(0, 4))

            -- Глобальный поиск по всему хелперу (Ctrl+F)
            local gsQuery = ffi.string(SMART.globalSearchBuf)
            imgui.PushStyleColor(imgui.Col.FrameBg, C_BG_CARD)
            if SMART.focusGlobalSearch then
                imgui.SetKeyboardFocusHere()
                SMART.focusGlobalSearch = false
            end
            imgui.PushItemWidth(#gsQuery > 0 and -34 or -1)
            imgui.InputTextWithHint("##global_search", ic("MAGNIFYING_GLASS") .. "Глобальный поиск (действия, ФБР, УК, ПДД, заметки, настройки)...  [Ctrl+F]", SMART.globalSearchBuf, ffi.sizeof(SMART.globalSearchBuf))
            imgui.PopItemWidth()
            imgui.PopStyleColor(1)
            if #gsQuery > 0 then
                imgui.SameLine(0, 4)
                if imgui.Button("X##gs_clr", imgui.ImVec2(28, 0)) then
                    setString(SMART.globalSearchBuf, "")
                    gsQuery = ""
                end
            end
            imgui.Dummy(imgui.ImVec2(0, 4))

            if #gsQuery > 0 then
                SMART.drawGlobalSearch(gsQuery)
            elseif activeTab == 1 then drawActions()
            elseif activeTab == 2 then drawLaw("UK")
            elseif activeTab == 3 then drawLaw("PDD")
            elseif activeTab == 4 then drawNearby()
            elseif activeTab == 5 then drawPatrol()
            elseif activeTab == 6 then drawRadio()
            elseif activeTab == 7 then drawCheatsheetAndNotes()
            elseif activeTab == 8 then drawEditor()
            elseif activeTab == 9 then drawSettings()
            elseif activeTab == 11 then SMART.drawLeaderTab()
            end

            imgui.EndChild()
            imgui.PopStyleVar(1)
            imgui.PopStyleColor(1)
        end
        imgui.End()
    end
)

-- =====================================================================
-- БЫСТРОЕ МЕНЮ (ПКМ + Alt+Q, выбор цифрами 1-9)
-- =====================================================================
imgui.OnFrame(
    function() return quickOpen[0] end,
    function(player)
        player.HideCursor = false
        updateAnimatedAccent(os.clock())
        local st = getTargetStatus()
        local sw, sh = getScreenResolution()
        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh / 2), imgui.Cond.Appearing, imgui.ImVec2(0.5, 0.5))
        imgui.SetNextWindowSize(imgui.ImVec2(420, 0), imgui.Cond.Always)
        local qRnd = settings.uiRounding or 12
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, qRnd)
        imgui.PushStyleVarFloat(imgui.StyleVar.FrameRounding, math.max(0, qRnd - 3))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(14, 12))
        imgui.PushStyleColor(imgui.Col.Border, (st.status == "offline" or st.status == "swapped") and C_BAD or C_ACCENT)

        if imgui.Begin("##phquick", quickOpen, imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.AlwaysAutoResize) then
            imgui.SetWindowFontScale(settings.uiScale or 1.0)
            local qdl, qwp, qws = imgui.GetWindowDrawList(), imgui.GetWindowPos(), imgui.GetWindowSize()
            if (settings.gradMode or 0) > 0 then
                drawGradientRect(qdl, qwp, imgui.ImVec2(qwp.x + qws.x, qwp.y + 3), false, 0.95)
            end

            if st.canAct then
                local info = st.info
                pushFontBig()
                imgui.TextColored(C_ACCENT_LT, ic("USER_POLICE") .. st.nick .. " [" .. st.id .. "]")
                popFontBig()
                imgui.TextColored(st.status == "online" and C_OK or C_GOLD, "● " .. st.shortBadge)
                if info and info.inStream then
                    imgui.SameLine()
                    imgui.TextColored(C_DIM, string.format("• LVL %d • HP %d • AP %d", info.score, info.hp, info.ap))
                end
            elseif st.status == "offline" then
                pushFontBig()
                imgui.TextColored(C_BAD, "✕ ВЫШЕЛ: " .. (st.lockedNick ~= "" and (st.lockedNick .. " ") or "") .. "[" .. st.id .. "]")
                popFontBig()
                imgui.TextColored(C_WARN, "Действия по цели заблокированы")
            elseif st.status == "swapped" then
                pushFontBig()
                imgui.TextColored(C_BAD, "⚠ ПОДМЕНА ID [" .. st.id .. "]!")
                popFontBig()
                imgui.TextColored(C_WARN, st.lockedNick .. " -> " .. st.nick)
                imgui.SameLine()
                if imgui.SmallButton("Принять##qswap") then setTarget(st.id) end
            else
                imgui.TextColored(C_BAD, ic("CROSSHAIRS") .. "Цель не найдена — наведи ПКМ на игрока")
            end

            imgui.SameLine(imgui.GetWindowWidth() - 36)
            if imgui.SmallButton((icOnly("XMARK") ~= "" and icOnly("XMARK") or "X") .. "##qclose") then
                quickOpen[0] = false
            end

            imgui.Separator()
            imgui.PushStyleColor(imgui.Col.ChildBg, imgui.ImVec4(0, 0, 0, 0))
            imgui.PushStyleVarVec2(imgui.StyleVar.ButtonTextAlign, imgui.ImVec2(0.05, 0.5))
            imgui.BeginChild("##qlist", imgui.ImVec2(0, 365), false)
            local qn = 0
            for i, a in ipairs(actions) do
                if a.fast then
                    qn = qn + 1
                    local numPref = (settings.fastNumbers ~= false and qn <= 9) and ("[" .. qn .. "] ") or ""
                    local needId = (a.args or ""):find("{id}", 1, true) ~= nil
                    local blocked = needId and not st.canAct
                    imgui.PushStyleColor(imgui.Col.Button, blocked and imgui.ImVec4(0.22, 0.23, 0.27, 0.55) or C_BTN)
                    if imgui.Button(" " .. numPref .. SMART.actIconStr(a) .. a.desc .. "##q" .. i, imgui.ImVec2(-1, 34)) then
                        runFromMenu(a)
                        if not blocked then quickOpen[0] = false end
                    end
                    imgui.PopStyleColor(1)
                    if imgui.IsItemHovered() then imgui.SetTooltip("/" .. a.cmd .. (blocked and "\n[Заблокировано: цель не в игре]" or "")) end
                end
            end
            imgui.EndChild()
            imgui.PopStyleVar(1)
            imgui.PopStyleColor(1)

            imgui.Separator()
            local bw = (imgui.GetContentRegionAvail().x - 16) / 3
            if imgui.Button(ic("GAVEL") .. "Розыск (УК)", imgui.ImVec2(bw, 28)) then
                quickOpen[0] = false; activeTab = 2; menuOpen[0] = true
            end
            imgui.SameLine()
            if imgui.Button(ic("CAR") .. "Штраф (ПДД)", imgui.ImVec2(bw, 28)) then
                quickOpen[0] = false; activeTab = 3; menuOpen[0] = true
            end
            imgui.SameLine()
            if imgui.Button(ic("GEAR") .. "Настроить", imgui.ImVec2(bw, 28)) then
                quickOpen[0] = false; activeTab = 9; SMART.focusMenuSetTab = true; menuOpen[0] = true
            end
        end
        imgui.End()
        imgui.PopStyleColor(1)
        imgui.PopStyleVar(3)
    end
)

-- =====================================================================
-- ОВЕРЛЕИ: TARGET HUD (ПКМ), МЕТКА, ПАТРУЛЬ + /z HUD, ПРОГРЕСС RP, ТОСТЫ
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
        aimState.alpha = aimState.alpha + (targetAlpha - aimState.alpha) * math.min(1.0, dt * (show and 16 or 14))
        if aimState.alpha < 0.02 and not show then aimState.alpha = 0.0 return false end
        return true
    end,
    function(player)
        player.HideCursor = not (menuOpen[0] or quickOpen[0]); player.LockPlayer = false
        local info = playerInfo(aimState.id)
        if not info then return end
        local sw, sh = getScreenResolution()
        local cardW = 340
        local posY = (settings.aimHudPos == 2) and 28 or (sh - 135)

        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, posY), imgui.Cond.Always, imgui.ImVec2(0.5, 0.0))
        imgui.SetNextWindowSize(imgui.ImVec2(cardW, 0), imgui.Cond.Always)
        imgui.PushStyleVarFloat(imgui.StyleVar.Alpha, aimState.alpha)
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(14, settings.uiRounding or 11))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(12, 10))
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, settings.hudAlpha or 0.90))
        imgui.PushStyleColor(imgui.Col.Border, C_ACCENT)

        local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoInputs
            + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.AlwaysAutoResize
        if imgui.Begin("##ph_aimhud", nil, flags) then
            imgui.SetWindowFontScale(settings.uiScale or 1.0)
            local dl, wp = imgui.GetWindowDrawList(), imgui.GetWindowPos()
            drawGradientRect(dl, imgui.ImVec2(wp.x + 2, wp.y + 8), imgui.ImVec2(wp.x + 5, wp.y + imgui.GetWindowHeight() - 8), true, 1.0)

            imgui.TextColored(C_ACCENT_LT, ic("CROSSHAIRS") .. info.nick .. " [" .. info.id .. "]")
            local rightText = "LVL " .. info.score .. "  •  " .. (info.dist and string.format("%.0f м", info.dist) or "?")
            imgui.SameLine(cardW - imgui.CalcTextSize(rightText).x - 14)
            imgui.TextColored(C_GOLD, rightText)

            local aimDos = SMART.get(info.nick)
            if aimDos and (aimDos.count or 0) > 0 then
                imgui.TextColored(C_WARN, string.format("%sMDT: Рецидивист (%d наруш.) • %s", ic("GAVEL"), aimDos.count, aimDos.lastDate or ""))
            end

            if info.inStream then
                local p1 = imgui.GetCursorScreenPos()
                local barW = (cardW - 32) / 2
                drawProgressBar(dl, p1, imgui.ImVec2(p1.x + barW, p1.y + 6), info.hp / 100, C_BAD, imgui.ImVec4(0.25, 0.12, 0.14, 0.8))
                local p2 = imgui.ImVec2(p1.x + barW + 8, p1.y)
                drawProgressBar(dl, p2, imgui.ImVec2(p2.x + barW, p2.y + 6), info.ap / 100, C_ACCENT_LT, imgui.ImVec4(0.12, 0.18, 0.28, 0.8))
                imgui.Dummy(imgui.ImVec2(0, 8))
                local stText = (info.inCar and (ic("CAR") .. "В транспорте") or (ic("USERS") .. "Пешком"))
                    .. string.format("   |   HP %d   AP %d   |   %d ms", info.hp, info.ap, info.ping)
                imgui.TextColored(C_DIM, stText)
            end
            imgui.Separator()
            imgui.TextColored(C_DIM, "[Alt+Q] Быстрое меню   •   [Alt+}] Главное меню")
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
        if getDistanceBetweenCoords3d(px, py, pz, tx, ty, tz) > (settings.aimMaxDist or 20) then return false end
        local camX, camY, camZ = getActiveCameraCoordinates()
        local losOk, clear = pcall(isLineOfSightClear, camX, camY, camZ, tx, ty, tz + 0.7, true, false, false, true, false)
        if not (losOk and clear) then return false end
        if not isPointOnScreen(tx, ty, tz + 1.1, 0.5) then return false end
        markerSx, markerSy = convert3DCoordsToScreen(tx, ty, tz + 1.1)
        return markerSx ~= nil and markerSy ~= nil
    end,
    function(player)
        player.HideCursor = not (menuOpen[0] or quickOpen[0]); player.LockPlayer = false
        local id = targetId[0]
        imgui.SetNextWindowPos(imgui.ImVec2(markerSx, markerSy - 16), imgui.Cond.Always, imgui.ImVec2(0.5, 1.0))
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(12, settings.uiRounding or 8))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(8, 4))
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, settings.hudAlpha or 0.86))
        imgui.PushStyleColor(imgui.Col.Border, C_ACCENT)
        local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoInputs
            + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.AlwaysAutoResize
        if imgui.Begin("##ph_marker", nil, flags) then
            imgui.SetWindowFontScale(settings.uiScale or 1.0)
            imgui.TextColored(C_ACCENT_LT, ic("CROSSHAIRS") .. playerName(id) .. " [" .. id .. "]")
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
        local canDrag = menuOpen[0] or sampIsChatInputActive()
        player.HideCursor = not menuOpen[0]
        player.LockPlayer = false

        local sw, sh = getScreenResolution()
        imgui.SetNextWindowPos(imgui.ImVec2(sw - 250, math.floor(sh * 0.42)), imgui.Cond.FirstUseEver)
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(14, settings.uiRounding or 10))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(10, 8))
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, settings.hudAlpha or 0.86))
        imgui.PushStyleColor(imgui.Col.Border, C_BORDER)

        local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.AlwaysAutoResize + imgui.WindowFlags.NoFocusOnAppearing
        if not canDrag then flags = flags + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoInputs end

        if imgui.Begin("##ph_patrolhud", nil, flags) then
            imgui.SetWindowFontScale(settings.uiScale or 1.0)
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

-- Индикатор прогресса длинной отыгровки (скрывается, когда активна интерактивная пауза {pause})
imgui.OnFrame(
    function() return isSampAvailable() and busy and rpTotal > 1 and not SMART.stepPause.active and not sampIsDialogActive() end,
    function(player)
        player.HideCursor = not (menuOpen[0] or quickOpen[0]); player.LockPlayer = false
        local sw, sh = getScreenResolution()
        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh - 60), imgui.Cond.Always, imgui.ImVec2(0.5, 1.0))
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(14, settings.uiRounding or 9))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(12, 7))
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, settings.hudAlpha or 0.90))
        imgui.PushStyleColor(imgui.Col.Border, C_ACCENT)
        local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoInputs
            + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.AlwaysAutoResize
        if imgui.Begin("##ph_rpprog", nil, flags) then
            imgui.SetWindowFontScale(settings.uiScale or 1.0)
            imgui.TextColored(C_ACCENT_LT, string.format("%sОтыгровка: %d / %d", ic("BOLT"), rpStep, rpTotal))
            imgui.SameLine()
            imgui.TextColored(C_DIM, " •  Ctrl+Alt или /phstop — отмена")
        end
        imgui.End()
        imgui.PopStyleColor(2); imgui.PopStyleVar(2)
    end
)

-- Пошаговая пауза {pause} / {pause:Подсказка} (стиль Референса 1: нижняя тёмная капсула)
imgui.OnFrame(
    function() return isSampAvailable() and SMART.stepPause.active end,
    function(player)
        local anyCursor = menuOpen[0] or quickOpen[0] or SMART.leader.interviewOpen[0] or SMART.leader.fastOpen[0] or sampIsChatInputActive()
        player.HideCursor = not anyCursor
        player.LockPlayer = false
        local sp = SMART.stepPause
        local sw, sh = getScreenResolution()
        local pillW = 390
        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh - 54), imgui.Cond.Always, imgui.ImVec2(0.5, 1.0))
        imgui.SetNextWindowSize(imgui.ImVec2(pillW, 0), imgui.Cond.Always)
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(14, settings.uiRounding or 11))
        imgui.PushStyleVarFloat(imgui.StyleVar.FrameRounding, 9)
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(12, 8))
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, 0.92))
        imgui.PushStyleColor(imgui.Col.Border, C_ACCENT)

        local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.AlwaysAutoResize
        if imgui.Begin("##ph_step_pause", nil, flags) then
            imgui.SetWindowFontScale(settings.uiScale or 1.0)
            local titleTxt = ic("BADGE_SHERIFF") .. "Luke's Helper — Пауза" .. ((sp.cmdName and #sp.cmdName > 0) and (" (/" .. sp.cmdName .. ")") or "")
            local tw = imgui.CalcTextSize(titleTxt).x
            imgui.SetCursorPosX(math.max(10, (pillW - tw) * 0.5))
            imgui.TextColored(C_TEXT, titleTxt)

            if sp.hint and #sp.hint > 0 then
                local hw = imgui.CalcTextSize(sp.hint).x
                imgui.SetCursorPosX(math.max(10, (pillW - math.min(pillW - 20, hw)) * 0.5))
                imgui.TextColored(C_ACCENT_LT, sp.hint)
            end

            local bw = math.floor((pillW - 32) / 2)
            local btnBlue = imgui.ImVec4(C_ACCENT.x * 0.44, C_ACCENT.y * 0.54, C_ACCENT.z * 0.72, 0.94)
            local btnBlueHov = imgui.ImVec4(C_ACCENT.x * 0.62, C_ACCENT.y * 0.70, C_ACCENT.z * 0.90, 1.0)
            imgui.PushStyleColor(imgui.Col.Button, btnBlue)
            imgui.PushStyleColor(imgui.Col.ButtonHovered, btnBlueHov)
            if imgui.Button("→ Продолжить [Enter]##sp_go", imgui.ImVec2(bw, 30)) then
                SMART.resumeStepPause()
            end
            imgui.SameLine(0, 8)
            if imgui.Button("✕ Завершить##sp_stop", imgui.ImVec2(bw, 30)) then
                SMART.cancelStepPause()
            end
            imgui.PopStyleColor(2)
        end
        imgui.End()
        imgui.PopStyleColor(2)
        imgui.PopStyleVar(3)
    end
)

-- Умный штурман (/r и /d вызов подкрепления, автоскрытие через 25 сек)
imgui.OnFrame(
    function()
        if not isSampAvailable() or not SMART.nav.active then return false end
        if (os.clock() - (SMART.nav.t or 0)) > (SMART.nav.dur or 25.0) then
            SMART.nav.active = false
            return false
        end
        return true
    end,
    function(player)
        local anyCursor = menuOpen[0] or quickOpen[0] or SMART.leader.interviewOpen[0] or SMART.leader.fastOpen[0] or sampIsChatInputActive()
        player.HideCursor = not anyCursor
        player.LockPlayer = false
        local nv = SMART.nav
        local sw, sh = getScreenResolution()
        local rem = math.max(0, math.ceil((nv.dur or 25) - (os.clock() - (nv.t or 0))))

        imgui.SetNextWindowPos(imgui.ImVec2(sw - 22, 24), imgui.Cond.Always, imgui.ImVec2(1.0, 0.0))
        imgui.SetNextWindowSize(imgui.ImVec2(360, 0), imgui.Cond.Always)
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(14, settings.uiRounding or 10))
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(12, 9))
        imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, 0.94))
        imgui.PushStyleColor(imgui.Col.Border, C_WARN)

        local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.AlwaysAutoResize
        if imgui.Begin("##ph_nav_alert", nil, flags) then
            imgui.SetWindowFontScale(settings.uiScale or 1.0)
            local who = (nv.id >= 0) and (nv.nick .. " [" .. nv.id .. "]") or nv.nick
            imgui.TextColored(C_WARN, ic("BELL") .. "Вызов " .. (nv.channel or "/r") .. " • " .. who)
            imgui.SameLine(360 - 76)
            imgui.TextColored(C_DIM, string.format("(Эксп.) %dс", rem))
            imgui.TextWrapped(nv.text or "")
            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.14, 0.50, 0.34, 0.95))
            if imgui.Button(ic("LOCATION_DOT") .. "Принять + /pfind##nav_ok", imgui.ImVec2(282, 26)) then
                SMART.acceptNavBackup()
            end
            imgui.PopStyleColor(1)
            imgui.SameLine(0, 6)
            if imgui.Button("✕##nav_no", imgui.ImVec2(48, 26)) then
                nv.active = false
            end
        end
        imgui.End()
        imgui.PopStyleColor(2)
        imgui.PopStyleVar(2)
    end
)

-- 3-колоночное окно Собеседования (Лидер / Зам)
imgui.OnFrame(
    function() return SMART.leader.interviewOpen[0] and SMART.isLeaderRank() end,
    function(player)
        player.HideCursor = false
        SMART.drawInterviewWindow()
    end
)

-- Лидер Фаст-меню (Alt+L / /lfast)
imgui.OnFrame(
    function() return SMART.leader.fastOpen[0] and SMART.isLeaderRank() end,
    function(player)
        player.HideCursor = false
        SMART.drawLeaderFastWindow()
    end
)

-- Toast-уведомления (справа снизу)
imgui.OnFrame(
    function() return isSampAvailable() and #toasts > 0 end,
    function(player)
        player.HideCursor = not (menuOpen[0] or quickOpen[0]); player.LockPlayer = false
        local sw, sh = getScreenResolution()
        local now = os.clock()
        local yOff = 26
        for i = #toasts, 1, -1 do
            local t = toasts[i]
            local age = now - t.t
            local alpha = 1.0
            if age < 0.25 then alpha = age / 0.25
            elseif age > t.dur - 0.4 then alpha = math.max(0, (t.dur - age) / 0.4) end
            local col = (t.kind == "ok" and C_OK) or (t.kind == "warn" and C_WARN) or (t.kind == "alert" and C_BAD) or C_ACCENT_LT

            imgui.SetNextWindowPos(imgui.ImVec2(sw - 22, sh - yOff), imgui.Cond.Always, imgui.ImVec2(1.0, 1.0))
            imgui.SetNextWindowSize(imgui.ImVec2(310, 0), imgui.Cond.Always)
            imgui.PushStyleVarFloat(imgui.StyleVar.Alpha, alpha)
            imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, math.min(14, settings.uiRounding or 10))
            imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(12, 8))
            imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, math.min(0.98, (settings.hudAlpha or 0.86) + 0.06)))
            imgui.PushStyleColor(imgui.Col.Border, col)
            local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoInputs
                + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.AlwaysAutoResize
            if imgui.Begin("##ph_toast_" .. i, nil, flags) then
                imgui.SetWindowFontScale(settings.uiScale or 1.0)
                imgui.TextColored(col, ic("BELL") .. t.title)
                if #t.msg > 0 then imgui.TextWrapped(t.msg) end
                yOff = yOff + imgui.GetWindowHeight() + 8
            end
            imgui.End()
            imgui.PopStyleColor(2); imgui.PopStyleVar(3)
        end
    end
)

-- Pie-меню на нажатие колёсика мыши (СКМ)
imgui.OnFrame(
    function()
        return pie ~= nil and isSampAvailable() and settings.pieMenu
            and not menuOpen[0] and not quickOpen[0]
            and not sampIsChatInputActive() and not sampIsDialogActive()
    end,
    function(player)
        player.HideCursor = not (menuOpen[0] or quickOpen[0]); player.LockPlayer = false
        imgui.SetNextWindowPos(imgui.ImVec2(0, 0), imgui.Cond.Always)
        local flags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.NoBackground
            + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoInputs + imgui.WindowFlags.AlwaysAutoResize + imgui.WindowFlags.NoSavedSettings
        if imgui.Begin("##ph_pie_anchor", nil, flags) then
            local pR = math.max(16, math.min(65, settings.pieCenterR or 28))
            if pie.New and (not SMART.pieInst or SMART.pieBuiltR ~= pR) then
                SMART.pieInst = pie.New(8, 12, pR, math.max(20, pR - 4), 3, 3)
                SMART.pieBuiltR = pR
            end
            local pieObj = SMART.pieInst or pie

            if imgui.IsMouseClicked(2) then
                if aimState.id >= 0 and (os.clock() - aimState.lastTime) <= settings.aimHoldSec and sampIsPlayerConnected(aimState.id) then
                    setTarget(aimState.id)
                elseif not getTargetStatus().canAct then
                    setTarget(nearestPlayer(10))
                end
                imgui.OpenPopup("PhPieMenu")
            end
            if pieObj.BeginPiePopup("PhPieMenu", 2) then
                player.HideCursor = false
                local pAl = clamp01(settings.pieAlpha or 0.88)
                local pBg = settings.pieUseTheme
                    and imgui.ImVec4(settings.bgR, settings.bgG, settings.bgB, pAl)
                    or imgui.ImVec4(settings.pieBgR or 0.08, settings.pieBgG or 0.10, settings.pieBgB or 0.15, pAl)
                local pHv = settings.pieUseTheme
                    and imgui.ImVec4(C_ACCENT.x, C_ACCENT.y, C_ACCENT.z, math.min(1.0, pAl + 0.10))
                    or imgui.ImVec4(settings.pieHovR or 0.22, settings.pieHovG or 0.52, settings.pieHovB or 0.96, math.min(1.0, pAl + 0.10))
                local pTx = settings.pieUseTheme
                    and C_TEXT
                    or imgui.ImVec4(settings.pieTxtR or 0.94, settings.pieTxtG or 0.96, settings.pieTxtB or 1.00, 1.0)
                local pGap = math.max(0, math.min(12, settings.pieGap or 3))

                local useBigPie = (settings.pieBigFont ~= false)
                if useBigPie then pushFontBig() end
                imgui.SetWindowFontScale(math.max(0.70, math.min(1.65, settings.pieScale or 1.05)))
                imgui.PushStyleVarVec2(imgui.StyleVar.ItemInnerSpacing, imgui.ImVec2(pGap, pGap))
                imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(0, 0, 0, 0))
                imgui.PushStyleColor(imgui.Col.Border, C_ACCENT)
                imgui.PushStyleColor(imgui.Col.Button, pBg)
                imgui.PushStyleColor(imgui.Col.ButtonHovered, pHv)
                imgui.PushStyleColor(imgui.Col.ButtonActive, pHv)
                imgui.PushStyleColor(imgui.Col.Text, pTx)

                if #SMART.pieConfig == 0 then SMART.resetPieDefaults() end
                for gi, grp in ipairs(SMART.pieConfig) do
                    local grpLabel = SMART.iconPrefix(grp.icon) .. (grp.name or ("Группа " .. gi))
                    if pieObj.BeginPieMenu(grpLabel) then
                        for ii, it in ipairs(grp.items or {}) do
                            local a = (it.kind ~= "builtin" and it.cmd) and findAction(it.cmd) or nil
                            local icName = (it.icon ~= nil) and it.icon or (a and SMART.getActionIcon(a) or "")
                            local label = SMART.iconPrefix(icName) .. (it.label or (a and a.desc) or ("/" .. tostring(it.cmd or "?")))
                            if pieObj.PieMenuItem(label) then
                                SMART.runPieItem(it)
                            end
                        end
                        pieObj.EndPieMenu()
                    end
                end

                if pieObj.PieMenuItem(SMART.iconPrefix("GEAR") .. "Главное меню") then
                    imgui.CloseCurrentPopup()
                    SMART.deferOpenMenu = true
                end

                imgui.PopStyleColor(6)
                imgui.PopStyleVar(1)
                pieObj.EndPiePopup()
                if useBigPie then popFontBig() end
            end
        end
        imgui.End()
    end
)

-- =====================================================================
-- ПЕРЕХВАТ КЛАВИШ ДЛЯ ЗАПИСИ ХОТКЕЯ В РЕДАКТОРЕ И ПОШАГОВОЙ ПАУЗЫ
-- =====================================================================
-- =====================================================================
-- УМНЫЙ КОНТЕКСТНЫЙ ПОМОЩНИК (АВТО-ПОДСКАЗКА СЛЕДУЮЩЕЙ ОТЫГРОВКИ)
-- =====================================================================
imgui.OnFrame(
    function()
        if settings.ctxAssist == false or menuOpen[0] or quickOpen[0] then return false end
        local c = SMART.ctx
        if not c or not c.active then return false end
        if (os.clock() - (c.shownAt or 0)) > (c.ttl or 22.0) then
            c.active = false
            return false
        end
        return true
    end,
    function(player)
        player.HideCursor = true
        local c = SMART.ctx
        local now = os.clock()
        local rem = math.max(0, (c.ttl or 22.0) - (now - (c.shownAt or 0)))
        local frac = math.max(0, math.min(1, rem / (c.ttl or 22.0)))
        local sw, sh = getScreenResolution()
        local bottomOffset = (SMART.stepPause and SMART.stepPause.active) and 146 or 58
        imgui.SetNextWindowPos(imgui.ImVec2(sw / 2, sh - bottomOffset), imgui.Cond.Always, imgui.ImVec2(0.5, 1.0))
        imgui.SetNextWindowBgAlpha(0.92)
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(12, 9))
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, 9)
        if imgui.Begin("##ph_ctx_assist", nil,
            imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.AlwaysAutoResize +
            imgui.WindowFlags.NoMove + imgui.WindowFlags.NoFocusOnAppearing) then
            local dl = imgui.GetWindowDrawList()
            local wp, ws = imgui.GetWindowPos(), imgui.GetWindowSize()
            dl:AddRectFilled(wp, imgui.ImVec2(wp.x + ws.x, wp.y + 2.5), imgui.GetColorU32Vec4(C_ACCENT), 2)
            dl:AddRectFilled(
                imgui.ImVec2(wp.x, wp.y + ws.y - 2.5),
                imgui.ImVec2(wp.x + ws.x * frac, wp.y + ws.y),
                imgui.GetColorU32Vec4(C_ACCENT_LT), 2
            )

            local tgtTag = (c.targetNick and #c.targetNick > 0 and c.targetId >= 0)
                and ("  •  " .. c.targetNick .. " [" .. c.targetId .. "]") or ""
            imgui.TextColored(C_ACCENT_LT, ic("BOLT") .. "Хелпер увидел: ")
            imgui.SameLine(0, 2)
            imgui.TextColored(C_TEXT, (c.headline or "") .. tgtTag)
            imgui.SameLine(0, 12)
            imgui.TextColored(C_DIM, string.format("%.0fс", rem))

            imgui.Dummy(imgui.ImVec2(0, 2))
            for i, opt in ipairs(c.options or {}) do
                if i > 1 then imgui.SameLine(0, 6) end
                local hkLbl = (i == 1) and "[Alt+E] " or ("[Alt+" .. i .. "] ")
                if i == 1 then
                    imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(C_ACCENT.x * 0.45, C_ACCENT.y * 0.45, C_ACCENT.z * 0.45, 0.95))
                else
                    imgui.PushStyleColor(imgui.Col.Button, C_BG_CARD)
                end
                if imgui.Button(hkLbl .. SMART.iconPrefix(opt.icon) .. opt.label .. "##ctxo_" .. i, imgui.ImVec2(0, 26)) then
                    SMART.ctxExecute(i)
                end
                imgui.PopStyleColor(1)
            end
            imgui.SameLine(0, 6)
            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.32, 0.14, 0.16, 0.85))
            if imgui.Button("X [Alt+X]##ctx_x", imgui.ImVec2(0, 26)) then
                SMART.ctxClear()
            end
            imgui.PopStyleColor(1)
        end
        imgui.End()
        imgui.PopStyleVar(2)
    end
)

addEventHandler("onWindowMessage", function(msg, wparam, lparam)
    if msg ~= 0x0100 then return end
    -- Запись хоткея в Редакторе
    if ed.capturingKey and menuOpen[0] then
        -- Игнорируем одиночные модификаторы Shift/Ctrl/Alt
        if wparam == 0x10 or wparam == 0x11 or wparam == 0x12 then return end
        consumeWindowMessage(true, true)
        if wparam == 0x1B then
            ed.capturingKey = false
            return
        end
        ed.hotkey = {
            ctrl  = isKeyDown(0x11),
            alt   = isKeyDown(0x12),
            shift = isKeyDown(0x10),
            key   = wparam
        }
        ed.capturingKey = false
        return
    end
    -- Продолжение пошаговой отыгровки {pause} по Enter (вне чата и диалогов)
    if wparam == 0x0D and SMART.stepPause and SMART.stepPause.active
        and not sampIsChatInputActive() and not sampIsDialogActive()
        and (os.clock() - (SMART.stepPause.openedAt or 0)) > 0.25 then
        consumeWindowMessage(true, true)
        SMART.resumeStepPause()
    end
end)

-- =====================================================================
-- MAIN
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

function main()
    while not isSampAvailable() do wait(100) end
    pcall(load)
    pcall(BG.ensureDir)
    pcall(BG.scan)
    pcall(syncUi)
    pcall(applyTheme)
    pcall(loadVehicles)
    pcall(registerCommands)

    sampRegisterChatCommand("pol", function(arg)
        local id = tonumber(arg)
        if menuOpen[0] and not id then menuOpen[0] = false else openMenu(id) end
    end)
    sampRegisterChatCommand("phstop", function()
        SMART.cancelStepPause()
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
    sampRegisterChatCommand("lfast", function(arg)
        if SMART.leader.fastOpen[0] and not tonumber(arg) then
            SMART.leader.fastOpen[0] = false
        else
            SMART.openLeaderFast(tonumber(arg))
        end
    end)
    sampRegisterChatCommand("interview", function(arg)
        SMART.openInterview(tonumber(arg))
    end)
    sampRegisterChatCommand("sobes", function(arg)
        SMART.openInterview(tonumber(arg))
    end)
    sampRegisterChatCommand("reports", function()
        activeTab = 10; menuOpen[0] = true
    end)

    chat("v5.0 загружен. Меню: {4DA6FF}Alt+}{FFFFFF} или {4DA6FF}/pol{FFFFFF} | Лидер: {4DA6FF}Alt+L")

    local WEAPON_NAMES = {
        [3]  = "дубинку", [22] = "пистолет", [23] = "тайзер", [24] = "пистолет Desert Eagle",
        [25] = "дробовик", [27] = "боевой дробовик", [29] = "пистолет-пулемёт MP5",
        [30] = "автомат АК-47", [31] = "карабин M4", [33] = "винтовку", [34] = "снайперскую винтовку",
    }
    local lastWeapon = PLAYER_PED and getCurrentCharWeapon(PLAYER_PED) or 0
    local lastWeaponRp = 0
    local lastSlowTick = 0
    local lastAimTick = 0
    local lastGradTick = 0

    while true do
        wait(0)
        if SMART.deferOpenMenu then SMART.deferOpenMenu = false; menuOpen[0] = true end
        local now = os.clock()

        -- Плавный градиент на HUD-элементах (троттлинг ~30Hz для оптимизации)
        if (settings.gradMode or 0) > 0 and not menuOpen[0] and not quickOpen[0]
            and (settings.patrolHud or settings.aimHud or settings.aimMarker or #zTimers > 0)
            and (now - lastGradTick) >= 0.033 then
            lastGradTick = now
            updateAnimatedAccent(now)
        end

        -- Фоновые проверки (троттлинг 10Hz — бережёт FPS и не спамит SAMP API)
        if (now - lastSlowTick) >= 0.10 then
            lastSlowTick = now

            -- Мониторинг выбранной цели в реальном времени (резкий выход / подмена ID)
            if targetLock.wasOnline and targetLock.id >= 0 and not targetLock.leftAlerted then
                if not sampIsPlayerConnected(targetLock.id) then
                    targetLock.leftAlerted = true
                    notify("ЦЕЛЬ ВЫШЛА ИЗ ИГРЫ!", targetLock.nick .. " [" .. targetLock.id .. "] оффнулся — выдача розыска и штрафа заблокирована", "alert", 6.0)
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
            if PLAYER_PED and settings.rpGun and settings.rp and not busy and not sampIsChatInputActive() and not sampIsDialogActive() then
                local curW = getCurrentCharWeapon(PLAYER_PED)
                if curW ~= lastWeapon then
                    local prevName = WEAPON_NAMES[lastWeapon]
                    local curName  = WEAPON_NAMES[curW]
                    lastWeapon = curW
                    if (now - lastWeaponRp) >= 3.0 then
                        if curName then
                            lastWeaponRp = now
                            pcall(sampSendChat, u8:decode("/me достал" .. settings.sex .. " " .. curName .. " с тактического пояса"))
                        elseif curW == 0 and prevName then
                            lastWeaponRp = now
                            pcall(sampSendChat, u8:decode("/me убрал" .. settings.sex .. " " .. prevName .. " обратно на тактический пояс"))
                        end
                    end
                end
            elseif PLAYER_PED then
                lastWeapon = getCurrentCharWeapon(PLAYER_PED)
            end

            -- Тик таймера патруля + погоня + Auto-Sport + Auto-Find + загрузки скринов
            pcall(SMART.tickPursuit, now)
            pcall(SMART.tickAutoSport, now)
            pcall(SMART.tickAutoFind, now)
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
        end

        -- Стоп всех отыгровок по Ctrl + Alt
        if busy and isKeyDown(0x11) and isKeyDown(0x12) and not cancelFlag then
            SMART.cancelStepPause()
            notify("Отыгровка остановлена", "Сработала отмена по Ctrl+Alt", "info", 2.5)
        end

        -- Продолжение пошаговой паузы {pause} по Enter (резервный поллинг, если окно не перехватило WM)
        if SMART.stepPause.active and not sampIsChatInputActive() and not sampIsDialogActive()
            and (now - (SMART.stepPause.openedAt or 0)) > 0.25 and wasKeyPressed(0x0D) then
            SMART.resumeStepPause()
        end

        -- Закрытие окон по Esc и выбор 1-9 в быстром меню
        local anyModal = quickOpen[0] or menuOpen[0] or SMART.leader.interviewOpen[0] or SMART.leader.fastOpen[0]
        if not ed.capturingKey and anyModal and wasKeyPressed(0x1B) then
            quickOpen[0] = false
            menuOpen[0] = false
            SMART.leader.interviewOpen[0] = false
            SMART.leader.fastOpen[0] = false
        elseif quickOpen[0] then
            for k = 1, 9 do
                if wasKeyPressed(0x30 + k) then
                    local qn = 0
                    for _, a in ipairs(actions) do
                        if a.fast then
                            qn = qn + 1
                            if qn == k then
                                runFromMenu(a)
                                quickOpen[0] = false
                                break
                            end
                        end
                    end
                    break
                end
            end
        end

        -- Режим наводки ПКМ (троттлинг ~30Hz)
        if settings.aimMode and isKeyDown(0x02) and not sampIsChatInputActive() and not sampIsDialogActive()
            and not menuOpen[0] and not quickOpen[0] and not SMART.leader.interviewOpen[0] and not SMART.leader.fastOpen[0] then
            if (now - lastAimTick) >= 0.033 then
                lastAimTick = now
                local okA, pid, dist, sx, sy = pcall(detectAimedPlayer)
                if okA and pid and pid >= 0 then
                    aimState.id, aimState.active, aimState.lastTime = pid, true, now
                    aimState.dist, aimState.screenX, aimState.screenY = dist, sx, sy
                    setTarget(pid)
                else
                    aimState.active = false
                end
            end
        else
            aimState.active = false
        end

        -- Ctrl+F внутри открытого меню -> мгновенный фокус в Глобальный поиск
        if menuOpen[0] and isKeyDown(0x11) and wasKeyPressed(0x46) and not sampIsChatInputActive() then
            SMART.focusGlobalSearch = true
        end

        -- Системные и пользовательские горячие клавиши (вне чата и диалогов)
        if not sampIsChatInputActive() and not sampIsDialogActive() and not ed.capturingKey then
            -- Хоткеи Умного контекстного помощника (Alt+E / Alt+1..3 / Alt+X)
            if settings.ctxAssist ~= false and SMART.ctx and SMART.ctx.active and isKeyDown(0x12) and not menuOpen[0] then
                if wasKeyPressed(0x45) or wasKeyPressed(0x31) then SMART.ctxExecute(1)
                elseif wasKeyPressed(0x32) then SMART.ctxExecute(2)
                elseif wasKeyPressed(0x33) then SMART.ctxExecute(3)
                elseif wasKeyPressed(0x58) then SMART.ctxClear()
                end
            end

            if settings.hotkeys and isKeyDown(0x12) then
                if wasKeyPressed(0xDD) then -- Alt + }
                    if menuOpen[0] then menuOpen[0] = false else openMenu() end
                elseif wasKeyPressed(0x51) then -- Alt + Q
                    if quickOpen[0] then
                        quickOpen[0] = false
                    else
                        if aimState.id >= 0 and (now - aimState.lastTime) <= settings.aimHoldSec and sampIsPlayerConnected(aimState.id) then
                            setTarget(aimState.id)
                        elseif not getTargetStatus().canAct then
                            setTarget(nearestPlayer(8))
                        end
                        quickOpen[0] = true
                    end
                elseif wasKeyPressed(0x4C) then -- Alt + L : Лидер Фаст-меню (9-10 ранг)
                    if SMART.leader.fastOpen[0] then
                        SMART.leader.fastOpen[0] = false
                    else
                        if SMART.requireLeaderRank() then
                            if aimState.id >= 0 and (now - aimState.lastTime) <= settings.aimHoldSec and sampIsPlayerConnected(aimState.id) then
                                setTarget(aimState.id)
                            end
                            SMART.openLeaderFast()
                        end
                    end
                elseif wasKeyPressed(0x59) and radioReq and (now - radioReq.t) <= 30 then -- Alt + Y : выдать розыск по запросу из /r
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
            end

            -- Персональные хоткеи действий из Редактора
            if not menuOpen[0] and not quickOpen[0] and not SMART.leader.interviewOpen[0] and not SMART.leader.fastOpen[0] then
                for _, a in ipairs(actions) do
                    local hk = a.hotkey
                    if hk and hk.key and hk.key ~= 0 and wasKeyPressed(hk.key) then
                        local okAlt   = (hk.alt   and isKeyDown(0x12)) or (not hk.alt   and not isKeyDown(0x12))
                        local okCtrl  = (hk.ctrl  and isKeyDown(0x11)) or (not hk.ctrl  and not isKeyDown(0x11))
                        local okShift = (hk.shift and isKeyDown(0x10)) or (not hk.shift and not isKeyDown(0x10))
                        if okAlt and okCtrl and okShift then
                            runAction(a, "")
                            break
                        end
                    end
                end
            end
        end
    end
end
