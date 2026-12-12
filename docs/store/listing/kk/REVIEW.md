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
| SETTINGS_TAB_CONTROLS | Басқару | Settings tab "Controls" | should be fine |
| CONTROLS_ACTION_MOVE_FORWARD | Алға | action name: move forward | short form chosen for the row |
| CONTROLS_ACTION_MOVE_BACK | Артқа | action name: move back | same word as the Back button; acceptable? |
| CONTROLS_ACTION_MOVE_LEFT | Солға | action name: move left | |
| CONTROLS_ACTION_MOVE_RIGHT | Оңға | action name: move right | |
| CONTROLS_ACTION_JUMP | Секіру | action name: jump | |
| CONTROLS_ACTION_ATTACK | Соққы | action name: attack (sword strike) | |
| CONTROLS_ACTION_CAMERA_LEFT | Камераны солға бұру | turn the camera left | |
| CONTROLS_ACTION_CAMERA_RIGHT | Камераны оңға бұру | turn the camera right | |
| CONTROLS_RESET_ACTION | Әдепкі | per-row reset button ("back to default") | a verb («Қалпына келтіру») is too long for the button |
| CONTROLS_RESTORE_ALL | Әдепкі басқаруды қайтару | "Restore default controls" button | |
| CONTROLS_RESTORE_QUESTION | Әдепкі басқаруды қайтару керек пе? Өзгерткен барлық пернелер бастапқы күйіне оралады. | confirm question | |
| CONTROLS_PRESS_KEY | Пернені басыңыз… | slot while waiting for a key | |
| CONTROLS_CAPTURE_HINT | Пернені не тышқан батырмасын басыңыз. Esc — бас тарту, Backspace — тазалау. | status line during the capture | |
| CONTROLS_MSG_BOUND | «{action}»: {key} | "Jump: K" after binding | |
| CONTROLS_MSG_SWAPPED | Пернелер алмасты: «{action}» және «{other}» | two actions swapped keys | |
| CONTROLS_MSG_RESERVED | Бұл перне ойынға бекітілген | key reserved by the game (Esc, P, F-keys) | literal "fixed to the game"; better word? |
| CONTROLS_MSG_INVALID | Бұл батырманы тағайындауға болмайды | that button can't be assigned | |
| CONTROLS_MSG_LAST_BINDING | Әр әрекетке кемінде бір перне керек | every action needs at least one key | |
| CONTROLS_MSG_CLEARED | «{action}»: перне алынды | slot cleared | |
| CONTROLS_MSG_RESET_ACTION | «{action}»: әдепкі пернелер қайтарылды | row reset | |
| CONTROLS_MSG_TAKEN_BACK | «{action}»: әдепкі пернелер қайтарылды, мына әрекеттерден алынды: {others} | row reset that took keys back from other actions | |
| CONTROLS_MSG_RESTORED | Әдепкі басқару қайтарылды | all defaults restored | |
| CONTROLS_MSG_SAVE_FAILED | Басқару өзгерді, бірақ сақталмады | changed but the save failed | |
| MSG_SWORD_KEYS (changed) | Қылыш табылды. Соққы: {keys} | sword pickup hint; {keys} becomes the attack keys joined with CONTROLS_OR, e.g. «J немесе Тышқан сол» | word order "Strike: J or …" chosen so any key list fits after the colon |

## In-game strings: Touch layout editor (feature/settings, stage 4)

| Key | Kazakh | Meaning intended | Doubt |
|---|---|---|---|
| LAYOUT_HINT | Жылжыту үшін батырманы сүйреңіз. Таңдап, өлшемін өзгерту үшін басыңыз. | how the editor works | |
| LAYOUT_SIZE | Өлшемі | size slider label | |
| LAYOUT_OPACITY | Мөлдір еместігі | opacity slider label | «Көрінуі» (visibility) may read more naturally |
| LAYOUT_LEFT_HANDED | Солақайға | left-handed preset toggle | |
| LAYOUT_RESET_SELECTED | Таңдалғанды қайтару | put the selected button back | |
| LAYOUT_RESET_ALL | Барлығын қайтару | put every button back | |
| LAYOUT_DONE | Дайын | save and close | |
| LAYOUT_NO_OVERLAP | Батырмалар бір-бірін жаппауы керек | buttons can't overlap (refused move / resize) | |
| LAYOUT_OVERLAPS_HERE | Бұл экранда батырмалар бір-бірін жабады, сондықтан ойын әдепкі орналасуды қолданады | layout overlaps on this screen shape | long; fits in two lines |
| LAYOUT_DISCARD_QUESTION | Батырмалар орналасуындағы өзгерістерден бас тарту керек пе? | confirm discarding changes | |
| LAYOUT_SAVE_FAILED | Орналасу сақталмады, қайталап көріңіз | save refused | |
| CONTROLS_SECTION_KEYS | Пернетақта мен тышқан | Controls page section title: keyboard and mouse | |
| CONTROLS_SECTION_TOUCH | Сенсорлық батырмалар | Controls page section title: on-screen touch buttons | |
| CONTROLS_EDIT_LAYOUT | Батырмалар орнын баптау | button that opens the touch layout editor | |
