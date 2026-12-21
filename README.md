# dOutfits

**English** · [Русский](#русский)

Puts your equipment sets on by itself when something happens in the game, and takes them off again
afterwards. A travel set on a mount, the fishing set with a fishing pole in your hands, anything you
make a rule for. Sets you do not need on the road go to the bank and come back with one click.

dOutfits only uses sets. You make them in the game's equipment manager (on the character sheet) or
with another addon; dOutfits puts them on, takes them off and carries them to the bank.

For **World of Warcraft: Forever** (1.60) and **Retail** (12.x). On [CurseForge](https://www.curseforge.com/wow/addons/doutfits) and [GitHub releases](https://github.com/Danpiel/dOutfits/releases).

## The list of sets

The **dOutfits** tab of the character window opens the list next to the window. The tab joins the
end of the window's own row of tabs, beside other addons' tabs (GearSetImprover's, say): the
game's side tab on WoW Forever, a flat tab when EllesmereUI lays the tabs along the bottom. Also
`/dof` or the addon compartment of the minimap.

- **Click** a set to put it on, **drag** it to an action bar, **right click** for more: put on, to
  the bank, take from the bank, a new rule for this set.
- Each set says where it is: worn, in the bags, in the bank, items missing, and whether a rule
  wears it now.
- **At a banker** the list opens by itself with **Put on**, **To bank** and **Take** on every set,
  so you can swap sets and put the one you took off away. To bank moves the set's items from the
  bags into the bank. Worn items stay on, and so do items that the sets you still carry need (a
  trinket two sets share); Shift-click takes those too.

## Rules

`/dof rules`, right click on the dOutfits tab of the character window, or the **Rules** button of the list. A rule is a set
and its conditions: while **all** of them hold, the set is worn. When they stop holding, what the
set replaced comes back. Slots you changed yourself in the meantime are left alone.

Conditions (each can be negated with **not**):

| Condition | Holds while |
|---|---|
| Mounted | you ride a mount |
| Flying | you fly |
| In water | you swim or are under water |
| On a flight path | you travel by flight master |
| Fishing pole in hand | a fishing pole is in the main hand |
| Fishing | from the first cast of Fishing until 90 seconds after the last one, or until you mount |
| Resting | in a city or an inn |
| Location type | open world, dungeon, raid, battleground, arena, scenario |
| Zone | in one of the zones or subzones you list (the **+** button adds the one you are in) |
| Indoors | inside a building or a cave |
| Form or stance | a druid form, a stance, ghost wolf... (or any form) |
| Stealthed | stealth, prowl, shadowmeld |
| Aura on you | a buff or debuff by name or spell ID |
| Specialization | one of your specializations (on clients that have them) |
| Group | alone, in a party, in a raid |
| PvP flag on | your PvP flag is on |
| Profession window open | a profession window is open |
| At home | in your house or on your plot (on clients with housing) |

Combine them: *Mounted* and *not Location type: dungeon* puts the travel set on outside dungeons
only; *Zone: Stormwind* and *Resting* dresses you up in town.

How rules work together:

- **Priority.** Rules higher in the list win the slots their sets share with the rules below. A set
  that ignores a slot leaves it to the next rule.
- **Your choice wins.** A set you put on yourself (the game's equipment manager, the list, a
  specialization change) becomes the new starting point: the rules that hold at that moment rest
  until their conditions stop holding.
- **Combat.** Nothing is changed in combat or while you cast; the change happens right after.
- **/reload** in the saddle is fine: what the rules replaced is saved and still comes back.
- A rule whose set changes what its own conditions look at (*not Fishing pole in hand* with a set
  that holds a fishing pole) would swap gear forever: the rules then rest for 30 seconds and the
  chat says why.
- **Put the old items back** can be turned off per rule: the set then stays on.

## Transmog

A set can bring a transmog outfit along: pick it under **Transmog** in the rule, below the set.
The choices are the outfits you made at the transmogrifier and *your own gear (no transmog)*. The
outfit belongs to the set, so every rule with that set shares it, and it also goes on when you put
the set on from the list or with the game's equipment manager.

- When the rule stops holding, the outfit you wore before comes back (unless the rule does not put
  the old items back). An outfit you change yourself in the meantime is left alone.
- Two rules with outfits: the higher one wins.
- The game changes outfits like a spell with a short cooldown and not in combat: the change comes
  as soon as it can.
- Needs the game's transmog outfits: WoW Forever 1.60 and Retail 12.x. **Transmog with sets** under
  the rules turns it all off.

## Settings

Under the rules: automatic changes on or off (also `/dof on`, `/dof off`), a chat line for every
change, the list at the banker, transmog with sets, the look, and **Export / import** (`/dof share`): the
rules as a text to copy for another character or player, or to paste. Pasted rules are added under yours
or take their place. Sets go by name; the page names the ones you do not have. Outfits stay behind.

The look: **Shared window** (the default: the rules are a page of the settings window Danpiel's
addons share, `/daddons`, in EllesmereUI's colors), **EllesmereUI** (a section of
[EllesmereUI](https://www.curseforge.com/wow/addons/ellesmereui)'s settings panel). In combat neither
opens, so `/dof` shows the addon's own window. The list of sets follows the look; with EllesmereUI it
takes EllesmereUI's accent color and font.

## Commands

| Command | |
|---|---|
| `/dof` | show the list of sets |
| `/dof rules` | open the rules |
| `/dof share` | copy the rules as text or paste them |
| `/dof on` · `/dof off` | turn the automatic changes on or off |
| `/dof equip <set>` | put a set on |
| `/dof bank <set>` · `/dof unbank <set>` | put a set into the open bank or take it out |
| `/dof status` | which rules hold now |

---

## Русский

Сам надевает ваши комплекты экипировки, когда в игре что-то происходит, и снимает их потом.
Дорожный комплект верхом, рыбацкий — с удочкой в руках, и всё, для чего вы заведёте правило.
Комплекты, ненужные в дороге, одним кликом уходят в банк и возвращаются обратно.

dOutfits работает только с комплектами. Создаёте и наполняете их вы сами в управлении экипировкой
игры (в окне персонажа) или другим аддоном; dOutfits их надевает, снимает и носит в банк.

Для **World of Warcraft: Forever** (1.60) и **Retail** (12.x).

### Список комплектов

Вкладка **dOutfits** окна персонажа открывает список рядом с окном. Вкладка встаёт в конец ряда
вкладок самого окна, рядом с вкладками других аддонов (например, GearSetImprover): родная боковая
вкладка в WoW Forever, плоская — когда EllesmereUI выстраивает вкладки внизу. Ещё — `/dof` или
меню аддонов у миникарты.

- **Клик** по комплекту — надеть, **перетащить** — на панель команд, **правый клик** — ещё:
  надеть, в банк, из банка, новое правило для комплекта.
- У каждого комплекта видно, где он: надет, в сумках, в банке, каких вещей нет, и надет ли он
  сейчас по правилу.
- **У банкира** список открывается сам, с кнопками **Надеть**, **В банк** и **Взять** у каждого
  комплекта: можно сменить комплект и сразу убрать снятый. «В банк» перекладывает вещи комплекта
  из сумок в банк. Надетые вещи остаются на вас, как и вещи, нужные комплектам, которые вы носите
  с собой (общий аксессуар); Shift-клик уберёт и их.

### Правила

`/dof rules`, правый клик по вкладке dOutfits в окне персонажа или кнопка **Правила** в списке. Правило —
это комплект и условия: пока выполняются **все** условия, комплект надет. Когда перестают —
возвращается то, что комплект заменил. Ячейки, которые вы тем временем сменили сами, не трогаются.

Условия (любое можно обратить галочкой **не**): верхом, в полёте, в воде, в перелёте, удочка в
руках, рыбалка (с первого заброса до 90 секунд после последнего или пока не сядете верхом), отдых
(город или таверна), тип местности (открытый мир, подземелье, рейд, поле боя, арена, сценарий),
зона (список зон и подзон; кнопка **+** добавляет текущую), в помещении, облик или стойка, в
незаметности, эффект на вас (по названию или ID), специализация, группа (один, в группе, в рейде),
режим PvP, открыто окно профессии, дома (дом или участок).

Как правила работают вместе:

- **Приоритет.** Правила выше по списку главнее в ячейках, общих с правилами ниже. Ячейку, которую
  комплект игнорирует, берёт следующее правило.
- **Ваш выбор главнее.** Комплект, надетый вами (управлением экипировкой, из списка, сменой
  специализации), становится новой точкой отсчёта: правила, которые выполняются в этот момент,
  ждут, пока их условия не перестанут выполняться.
- **Бой.** В бою и во время произнесения заклинаний ничего не меняется — смена произойдёт сразу
  после.
- **/reload** верхом не страшен: заменённое правилами сохраняется и всё равно вернётся.
- Правило, чей комплект меняет то, на что смотрят его же условия, меняло бы вещи бесконечно: тогда
  правила отдыхают 30 секунд, а в чате объясняется почему.
- **Возвращать прежние вещи** можно выключить у каждого правила: тогда комплект остаётся надетым.

### Трансмог

Комплект может надевать и наряд трансмогрификации: выберите его в строке **Трансмог** правила, под
комплектом. На выбор — наряды, созданные у трансмогрификатора, и *свои вещи (без трансмога)*. Наряд
принадлежит комплекту, поэтому он общий для всех правил с этим комплектом и надевается, даже если
вы надели комплект из списка или менеджером экипировки игры.

- Когда правило перестаёт выполняться, возвращается прежний наряд (если правило возвращает прежние
  вещи). Наряд, который вы тем временем сменили сами, не трогается.
- Если у двух правил есть наряды, главнее то, что выше.
- Игра меняет наряд как заклинание с коротким откатом и не в бою: смена произойдёт, как только
  станет возможна.
- Нужны наряды трансмогрификации игры: WoW Forever 1.60 и Retail 12.x. Флажок **Трансмог с
  комплектами** под правилами выключает всё это.

### Настройки и команды

Под правилами: автосмена (также `/dof on`, `/dof off`), строка в чате при каждой смене, список у
банкира, трансмог с комплектами и стиль: **Общее окно** (по умолчанию: страница в общем окне настроек аддонов
Danpiel, `/daddons`, в цветах EllesmereUI), **EllesmereUI** (раздел в панели настроек EllesmereUI). В бою ни то,
ни другое не открывается, поэтому `/dof` покажет собственное окно аддона. Список комплектов следует стилю и с
EllesmereUI берёт его цвет и шрифт.

**Экспорт / импорт** там же (или `/dof share`): правила текстом, чтобы перенести их другому персонажу или
игроку. Вставленные правила добавляются к вашим или заменяют их. Комплекты ищутся по названию, и страница
назовёт те, которых у вас нет. Наряды трансмогрификации не переносятся.

Команды: `/dof` — список, `/dof rules` — правила, `/dof share` — правила текстом, `/dof on` · `/dof off`, `/dof equip <комплект>`,
`/dof bank <комплект>` · `/dof unbank <комплект>` (при открытом банке), `/dof status`.

---

By Danpiel. MIT licence, see [LICENSE](LICENSE).
