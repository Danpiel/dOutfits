# Changelog

## 1.2.2

- **Set names in Russian on an English client.** They came out as rows of empty boxes in the flat look: the game's
  western font file has no Cyrillic. Every text now has the letters of every alphabet.

Only existing files changed: `/reload` after updating is enough.

## 1.2.1

- The parts of a set's line ("in the bags", "on by a rule") are divided by a slash: the game's Russian font does not
  have the dot that stood there and shows an empty box for it.

Only existing files changed: `/reload` after updating is enough.

## 1.2.0

- **Export and import of the rules.** The "Export / import" button under the rules (or `/dof share`) shows
  them as a text to copy for another character or another player. A text pasted there is added under your
  rules or takes their place, after a question. Sets go by name: the page says which ones you do not have.
- **German and French.** The addon speaks both, besides English and Russian.
- **The settings window remembers its place.** `/daddons` opens where you left it, after `/reload` and on
  your other characters too, and has one size on every page.

The `.toc` changed: restart the game after updating, `/reload` is not enough.

## 1.1.0

- **The rules in the shared settings window.** `/dof` opens the
  rules as a page of the settings window Danpiel's addons share (`/daddons`), in EllesmereUI's
  colours. It is the default look; EllesmereUI's own panel is the other choice. In combat, where
  neither opens, `/dof` shows the addon's own window. The page in the game's AddOns settings is gone.

The `.toc` lists a new file, `LibDanpielUI.lua`: restart the game after updating, `/reload` is not enough.

## 1.0.1

- The list of sets opens from a dOutfits tab in the character window's own row of tabs, after its
  last tab and beside other addons' tabs: the game's side tab on WoW Forever, a flat tab with a
  label in EllesmereUI's bottom row, a tab beside the window on Retail. Left click: the list; right
  click: the rules. It replaces the small button on the character model.
- The list beside the character window no longer covers the window's side tabs.
- A new icon in the game's own painted style.

## 1.0.0

First release.

- Rules put equipment sets on by themselves and put back what they replaced: mounted, flying, in
  water, on a flight path, fishing pole in hand, fishing, resting, location type, zone, indoors,
  form or stance, stealth, aura, specialization, group, PvP flag, profession window, at home. Every
  condition can be negated; a rule needs all of its conditions.
- Rules higher in the list win shared slots; slots you change yourself are left alone; a set you
  put on yourself wins until the conditions change; nothing changes in combat or while casting.
- The list of sets on the character sheet: put on, drag to an action bar, where each set is.
- Sets to the bank and back with one click at the banker; worn items and items of the sets you
  carry stay with you unless you Shift-click.
- EllesmereUI: the rules are a section of its settings panel and the list takes its colors. Also a
  flat window of its own or the game's options page.
- English and Russian.
