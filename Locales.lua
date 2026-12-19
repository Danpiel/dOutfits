-- Localization. Keys are the English texts; missing translations fall back to the key.

local _, ns = ...

local L = setmetatable({}, {
	__index = function(_, key)
		return key
	end,
})
ns.L = L

L.RULES_HELP = "A rule puts an equipment set on while all of its conditions hold and puts back what it replaced when they stop. "
	.. "Rules higher in the list win the slots they share. A set you put on yourself wins until the conditions change."

L.TRANSMOG_HELP = "The transmog outfit that goes on with this set, whether a rule, the list of sets or the game's equipment manager puts the set on. "
	.. "It belongs to the set: every rule with this set shares it. When the rule stops holding, the outfit worn before comes back. Outfits are made at the transmogrifier."

if GetLocale() ~= "ruRU" then
	return
end

local R = {
	RULES_HELP = "Правило надевает комплект, пока выполняются все его условия, и возвращает прежние вещи, когда они перестают выполняться. "
		.. "Правила выше по списку главнее в общих ячейках. Комплект, надетый вами вручную, главнее, пока условия не изменятся.",
	TRANSMOG_HELP = "Наряд трансмогрификации, который надевается вместе с этим комплектом, кто бы комплект ни надел: правило, список комплектов или менеджер экипировки игры. "
		.. "Наряд принадлежит комплекту и общий для всех правил с ним. Когда правило перестаёт выполняться, возвращается прежний наряд. Наряды создаются у трансмогрификатора.",
	["\"%s\""] = "«%s»",
	["%d item(s) not changed: %s."] = "Не удалось сменить предметов: %d — %s.",
	["%d item(s) not moved: %s."] = "Не удалось переложить предметов: %d — %s.",
	["%d of %d worn"] = "надето %d из %d",
	["%s needs %d free bag slots, you have %d: what fits comes out."] =
		"%s: нужно свободных ячеек в сумках — %d, есть %d. Достаётся то, что поместится.",
	["%s: %d item(s) are worn and stay on. Put another set on first to bank them too."] =
		"%s: надетых предметов — %d, они остаются на вас. Чтобы убрать и их, сначала наденьте другой комплект.",
	["%s: %d item(s) put into the bank."] = "%s: убрано в банк предметов — %d.",
	["%s: %d item(s) stay in the bags for the set %s (Shift-click to bank them anyway)."] =
		"%s: %d предм. остаются в сумках для комплекта %s (Shift-клик — убрать и их).",
	["%s: %d item(s) taken from the bank."] = "%s: взято из банка предметов — %d.",
	["%s: nothing in the bank."] = "%s: в банке ничего нет.",
	["%s: nothing to put away, it is in the bank."] = "%s: убирать нечего, комплект уже в банке.",
	["(no set)"] = "(нет комплекта)",
	["(not installed)"] = "(не установлен)",
	["<set>"] = "<комплект>",
	["A line in the chat for every change the rules make, and for items that could not be changed."] =
		"Строка в чате при каждой смене по правилу и о предметах, которые сменить не удалось.",
	["A rule turned off does nothing, but stays in the list."] = "Выключенное правило ничего не делает, но остаётся в списке.",
	["A set puts on the transmog outfit chosen for it in a rule (Transmog), whether a rule, the list or the game's equipment manager puts it on. Outfits are made at the transmogrifier."] =
		"Комплект надевает наряд трансмогрификации, выбранный для него в правиле (Трансмог), кто бы комплект ни надел: правило, список или менеджер экипировки игры. Наряды создаются у трансмогрификатора.",
	["Add a condition"] = "Добавить условие",
	["Add a condition: a rule without conditions never holds."] = "Добавьте условие: правило без условий не срабатывает никогда.",
	["Add the zone you are in"] = "Добавить зону, где вы сейчас",
	["At home (house or plot)"] = "Дома (дом или участок)",
	["At the banker: \"Put on\" swaps sets, \"To bank\" puts a set away, \"Take\" brings it back. Shift-click \"To bank\" for items other sets share."] =
		"У банкира: «Надеть» меняет комплект, «В банк» убирает его, «Взять» достаёт обратно. Shift-клик по «В банк» уберёт и вещи, общие с другими комплектами.",
	["Aura on you"] = "Эффект на вас",
	["Auto"] = "Авто",
	["Automatic changes are off."] = "Автосмена выключена.",
	["Automatic changes are on."] = "Автосмена включена.",
	["Automatic changes"] = "Автосмена комплектов",
	["Choose the set this rule puts on."] = "Выберите комплект, который надевает это правило.",
	["Click a set to put it on, right click for more. At a banker the list can put sets into the bank."] =
		"Клик по комплекту — надеть, правый клик — другие действия. У банкира отсюда можно убирать комплекты в банк.",
	["Click: put on. Drag: to an action bar. Right click: more."] = "Клик — надеть. Перетащить — на панель команд. Правый клик — ещё.",
	["Click: the list of sets"] = "Клик: список комплектов",
	["Commands:"] = "Команды:",
	["Conditions (all of them must hold):"] = "Условия (должны выполняться все):",
	["Delete"] = "Удалить",
	["EllesmereUI is not installed."] = "EllesmereUI не установлен.",
	["Equipment sets that go on by themselves: on a mount, with a fishing pole, in water, in a dungeon."] =
		"Комплекты экипировки, которые надеваются сами: верхом, с удочкой, в воде, в подземелье.",
	["Fishing pole in hand"] = "Удочка в руках",
	["Fishing"] = "Рыбалка",
	["Shared window"] = "Общее окно",
	["Flying"] = "В полёте",
	["Form or stance"] = "Облик или стойка",
	["From the first cast of Fishing until 90 seconds after the last one, or until you mount."] =
		"С первого заброса удочки и до 90 секунд после последнего или пока вы не сядете верхом.",
	["Group"] = "Группа",
	["Higher priority"] = "Выше приоритет",
	["Indoors"] = "В помещении",
	["List of sets"] = "Список комплектов",
	["Location type"] = "Тип местности",
	["Look"] = "Стиль",
	["Lower priority"] = "Ниже приоритет",
	["Mounted"] = "Верхом",
	["Moves the set's items from the bank into your bags."] = "Перекладывает вещи комплекта из банка в сумки.",
	["Moves the set's items from your bags into the bank. Worn items stay on, and so do items that sets you carry need; Shift-click to bank those too."] =
		"Перекладывает вещи комплекта из сумок в банк. Надетые вещи остаются на вас, как и вещи, нужные комплектам, которые вы носите с собой; Shift-клик уберёт и их.",
	["Negate"] = "Отрицание",
	["New rule for this set"] = "Новое правило для комплекта",
	["New rule"] = "Новое правило",
	["No equipment set called \"%s\"."] = "Нет комплекта с названием «%s».",
	["No equipment sets yet. Make them in the game's equipment manager (on the character sheet) or with another addon."] =
		"Комплектов пока нет. Создайте их в управлении экипировкой игры (в окне персонажа) или другим аддоном.",
	["No rules yet: /dof rules."] = "Правил пока нет: /dof rules.",
	["No rules yet: press \"New rule\"."] = "Правил пока нет: нажмите «Новое правило».",
	["Not in combat."] = "Не в бою.",
	["Now:"] = "Сейчас:",
	["On a flight path"] = "В перелёте",
	["On"] = "Вкл.",
	["Open the rules"] = "Открыть правила",
	["Open your bank first: talk to a banker."] = "Сначала откройте банк: поговорите с банкиром.",
	["Outfits"] = "Комплекты",
	["Profession window open"] = "Открыто окно профессии",
	["Put into the bank"] = "Убрать в банк",
	["Put on"] = "Надеть",
	["Puts the set on; then the set you took off can go into the bank."] = "Надевает комплект: снятый после этого можно убрать в банк.",
	["Put the old items back when the conditions stop holding"] = "Возвращать прежние вещи, когда условия перестают выполняться",
	["Put the old items back"] = "Возвращать прежние вещи",
	["PvP flag on"] = "Включён режим PvP",
	["Remove this condition"] = "Убрать это условие",
	["Resting (city or inn)"] = "Отдых (город или таверна)",
	["Right click: rules"] = "Правый клик: правила",
	["Rule on"] = "Правило включено",
	["Rule:"] = "Правило:",
	["Rules higher in the list win the slots they share with the rules below."] =
		"Правила выше по списку главнее правил ниже в ячейках, которые у них общие.",
	["Rules put sets on and take them off by themselves. Also /dof on and /dof off."] =
		"Правила сами надевают и снимают комплекты. То же: /dof on и /dof off.",
	["Rules put sets on and take them off by themselves."] = "Правила сами надевают и снимают комплекты.",
	["Rules"] = "Правила",
	["Say it in the chat"] = "Писать в чат",
	["Set"] = "Комплект",
	["Show them here"] = "Показывать здесь",
	["Slots to put back later: %d."] = "Ячеек, которые потом вернутся: %d.",
	["Slots you changed by hand in the meantime are left alone. Turned off, the set stays on until another rule or you change it."] =
		"Ячейки, которые вы тем временем сменили вручную, не трогаются. Если выключено, комплект остаётся на вас, пока его не сменит другое правило или вы сами.",
	["Specialization"] = "Специализация",
	["Stealthed"] = "В незаметности",
	["Still moving items, a moment please."] = "Предметы ещё перекладываются, подождите немного.",
	["Swimming"] = "В воде",
	["Take from the bank"] = "Взять из банка",
	["Take"] = "Взять",
	["That set is gone."] = "Этого комплекта больше нет.",
	["The addon was updated while the game was running. Restart the game to finish: /reload does not load new files."] =
		"Аддон обновился, пока игра была запущена. Перезапустите игру: /reload не загружает новые файлы.",
	["The game does not let addons change the transmog outfit, so sets leave it alone until the next /reload."] =
		"Игра не даёт аддонам менять наряд трансмогрификации, поэтому до следующего /reload комплекты его не трогают.",
	["The list at the banker"] = "Список у банкира",
	["The list of sets opens by itself when you talk to a banker, to put sets away or take them."] =
		"Список комплектов сам открывается у банкира, чтобы убрать комплекты в банк или забрать их.",
	["The name or spell ID of a buff or debuff."] = "Название или ID заклинания положительного или отрицательного эффекта.",
	["The rule needs this condition NOT to hold."] = "Правилу нужно, чтобы это условие НЕ выполнялось.",
	["The rules have the %s look and open in a place of their own: /dof rules."] =
		"Правила в стиле «%s» открываются в своём окне: /dof rules.",
	["The rules keep changing the gear back and forth, so they rest for 30 seconds. Look for a rule whose set changes what its own conditions look at (a fishing pole, a form)."] =
		"Правила меняют экипировку туда-сюда, поэтому они отдыхают 30 секунд. Поищите правило, чей комплект меняет то, на что смотрят его же условия (удочку, облик).",
	["The set goes on after combat."] = "Комплект наденется после боя.",
	["The set's transmog"] = "Трансмог комплекта",
	["The transmog did not change to %s."] = "Трансмог не сменился на %s.",
	["To bank"] = "В банк",
	["Transmog"] = "Трансмог",
	["Transmog with sets"] = "Трансмог с комплектами",
	["Transmog: %s."] = "Трансмог: %s.",
	["When to put which set on by itself."] = "Когда какой комплект надевать самому.",
	["Worn %d, in the bags %d, in the bank %d, missing %d."] = "Надето %d, в сумках %d, в банке %d, нет %d.",
	["Zone or subzone names, separated by commas."] = "Названия зон или подзон через запятую.",
	["Zone"] = "Зона",
	["alone"] = "один",
	["any form or stance"] = "любой облик или стойка",
	["arena"] = "арена",
	["battleground"] = "поле боя",
	["choose..."] = "выбрать...",
	["combat started"] = "начался бой",
	["does not hold"] = "не выполняется",
	["dungeon"] = "подземелье",
	["error, please report it:"] = "ошибка, сообщите о ней:",
	["holds"] = "выполняется",
	["holds, resting: you put a set on yourself"] = "выполняется, но ждёт: вы надели комплект сами",
	["in a party"] = "в группе",
	["in a raid"] = "в рейде",
	["in the bags"] = "в сумках",
	["in the bank"] = "в банке",
	["in the bank: %d of %d"] = "в банке: %d из %d",
	["it binds when worn: put it on yourself once"] = "предмет становится персональным при надевании — наденьте его один раз сами",
	["it does not fit that slot"] = "не подходит для этой ячейки",
	["it is worn"] = "надет",
	["its set is gone"] = "его комплекта больше нет",
	["missing: %d"] = "нет: %d",
	["no change"] = "не менять",
	["no conditions yet"] = "условий пока нет",
	["no equipment sets"] = "нет комплектов",
	["no outfits yet: make them at the transmogrifier"] = "нарядов нет: создайте их у трансмогрификатора",
	["not"] = "не",
	["off in the settings below"] = "выключено в настройках ниже",
	["on by a rule"] = "надет по правилу",
	["open the rules"] = "открыть правила",
	["open world"] = "открытый мир",
	["priority"] = "приоритет",
	["put a set into the open bank"] = "убрать комплект в открытый банк",
	["put a set on"] = "надеть комплект",
	["putting back what the rules replaced"] = "возвращаю то, что заменили правила",
	["raid"] = "рейд",
	["rules: %d"] = "правил: %d",
	["scenario"] = "сценарий",
	["show the list of sets"] = "показать список комплектов",
	["stopped"] = "остановлено",
	["take a set out of the open bank"] = "забрать комплект из открытого банка",
	["the bags are full"] = "сумки полны",
	["the bank is closed"] = "банк закрыт",
	["the bank is full"] = "банк полон",
	["the game did not finish in time"] = "игра не успела",
	["the game did not move it"] = "игра его не переложила",
	["the game does not let addons change it"] = "игра не даёт аддонам его менять",
	["the item is not in the bags"] = "предмета нет в сумках",
	["transmog is not available"] = "трансмог недоступен",
	["turn the automatic changes on or off"] = "включить или выключить автосмену",
	["turned off"] = "выключено",
	["which rules hold now"] = "какие правила выполняются сейчас",
	["worn"] = "надет",
	["you are dead"] = "вы мертвы",
	["your own gear"] = "свои вещи",
	["your own gear (no transmog)"] = "свои вещи (без трансмога)",
}

for key, value in pairs(R) do
	L[key] = value
end
