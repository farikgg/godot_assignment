# Kazakh listing: phrases to check with a native speaker

The Kazakh text was written by the assistant, not by a native speaker. Game terms match
`localization/strings.csv` (Зындан сақшысы, 1-деңгей — Жоғарғы залдар, Баптаулар, Құпиялылық, Соққы).
Phrases the assistant is **unsure** about:

| Phrase | Meaning intended | Doubt |
|---|---|---|
| айналып тұрған аралар | spinning saws | «ара» (saw) can be confused with «ара» (bee); maybe «айналмалы ара» |
| садақшы қаңқа | skeleton archer | word order / whether «қаңқа-садақшы» reads better |
| шабуылға ұмтылатын зомби | charging zombie | literal; may sound bookish |
| емдік сусын | healing potion | «емдік дәрі» may be more natural for a game potion |
| от шарларын желпуіш тәрізді лақтырады | throws a fan of fireballs | «желпуіш тәрізді» (fan-shaped) is a calque |
| от жаңбырын жаудырады | calls down fire rain | idiom check |
| от шарлары мен тамшылар көбейеді | more fireballs and drops | «тамшы» (drop) for a fire-rain drop |
| соққыдағы кідіріс | hit-stop | technical term with no settled Kazakh form |
| 3 минутта бір реттен жиі емес | no more than once every 3 minutes | word order |
| өз қалауыңмен көретін жарнама | ad you watch if you want | natural phrasing? |
| ойығы бар 19.5:9 экрандар | notched 19.5:9 screens | «ойық» for a display notch |
| Зынданның үш деңгейінен өт, алтын жина да Зындан сақшысын жең. | short description | «да» vs «және» after an imperative |

## In-game strings: Settings tabs (feature/settings, stage 2)

Added at the end of `localization/strings.csv`; written by the assistant, to check with a native
speaker. Each is a short tab caption in the Settings sidebar.

| Key | Kazakh | Meaning intended | Doubt |
|---|---|---|---|
| SETTINGS_TAB_SOUND | Дыбыс | Sound (music and effects volume) | matches «Дыбыс қаттылығы»; «Дыбыс және музыка» may read better if it fits |
| SETTINGS_TAB_GAME | Ойын | Game (effects switch, reset progress) | as a settings section, «Ойын баптаулары» may be clearer but is longer |
| SETTINGS_TAB_LANGUAGE | Тіл | Language | same word as SETTINGS_LANGUAGE; should be fine |

## In-game strings: Controls (feature/settings, stage 3)

Appended to `localization/strings.csv` as one block; written by the assistant. Slot labels must stay
short (they sit on a button next to two others).

| Key | Kazakh | Meaning intended | Doubt |
|---|---|---|---|
| CONTROLS_NOT_SET | Берілмеген | slot has no key | «Тағайындалмаған» is more exact but long |
| CONTROLS_OR | немесе | "or" between two keys in the sword hint | should be fine |
| CONTROLS_KEY_CODE | Перне {code} | "Key 123" for a key without a name | should be fine |
| CONTROLS_MOUSE_LEFT | Тышқан сол | left mouse button | telegraphic; full form «тышқанның сол жақ батырмасы» is too long for a slot |
| CONTROLS_MOUSE_RIGHT | Тышқан оң | right mouse button | same |
| CONTROLS_MOUSE_MIDDLE | Тышқан орта | middle mouse button | same |
| CONTROLS_MOUSE_BACK | Тышқан артқа | mouse "back" side button | same |
| CONTROLS_MOUSE_FORWARD | Тышқан алға | mouse "forward" side button | same |
