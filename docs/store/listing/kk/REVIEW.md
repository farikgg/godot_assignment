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

## In-game strings: Settings (feature/settings)

Every Kazakh string the settings branch added to `localization/strings.csv` (one block at the end of
the file) plus the one it changed (MSG_SWORD_KEYS, marked "changed"). Written by the assistant, to
check with a native speaker. Tab captions and slot / button labels must stay short: they sit on
buttons next to others.

| Where | Key | Kazakh | Meaning intended | Doubt |
|---|---|---|---|---|
| Settings tabs | SETTINGS_TAB_SOUND | Дыбыс | Sound (music and effects volume) | matches «Дыбыс қаттылығы»; «Дыбыс және музыка» may read better if it fits |
| Settings tabs | SETTINGS_TAB_GAME | Ойын | Game (effects switch, reset progress) | as a settings section, «Ойын баптаулары» may be clearer but is longer |
| Settings tabs | SETTINGS_TAB_LANGUAGE | Тіл | Language | same word as SETTINGS_LANGUAGE; should be fine |
| Settings tabs | SETTINGS_TAB_CONTROLS | Басқару | Settings tab "Controls" | should be fine |
| Controls page | CONTROLS_NOT_SET | Берілмеген | slot has no key | «Тағайындалмаған» is more exact but long |
| Controls page | CONTROLS_OR | немесе | "or" between two keys in the sword hint | should be fine |
| Controls page | CONTROLS_KEY_CODE | Перне {code} | "Key 123" for a key without a name | should be fine |
| Controls page | CONTROLS_MOUSE_LEFT | Тышқан сол | left mouse button | telegraphic; full form «тышқанның сол жақ батырмасы» is too long for a slot |
| Controls page | CONTROLS_MOUSE_RIGHT | Тышқан оң | right mouse button | same |
| Controls page | CONTROLS_MOUSE_MIDDLE | Тышқан орта | middle mouse button | same |
| Controls page | CONTROLS_MOUSE_BACK | Тышқан артқа | mouse "back" side button | same |
| Controls page | CONTROLS_MOUSE_FORWARD | Тышқан алға | mouse "forward" side button | same |
| Controls page | CONTROLS_ACTION_MOVE_FORWARD | Алға | action name: move forward | short form chosen for the row |
| Controls page | CONTROLS_ACTION_MOVE_BACK | Артқа | action name: move back | same word as the Back button; acceptable? |
| Controls page | CONTROLS_ACTION_MOVE_LEFT | Солға | action name: move left | |
| Controls page | CONTROLS_ACTION_MOVE_RIGHT | Оңға | action name: move right | |
| Controls page | CONTROLS_ACTION_JUMP | Секіру | action name: jump | |
| Controls page | CONTROLS_ACTION_ATTACK | Соққы | action name: attack (sword strike) | |
| Controls page | CONTROLS_ACTION_CAMERA_LEFT | Камераны солға бұру | turn the camera left | |
| Controls page | CONTROLS_ACTION_CAMERA_RIGHT | Камераны оңға бұру | turn the camera right | |
| Controls page | CONTROLS_RESET_ACTION | Әдепкі | per-row reset button ("back to default") | a verb («Қалпына келтіру») is too long for the button |
| Controls page | CONTROLS_RESTORE_ALL | Әдепкі басқаруды қайтару | "Restore default controls" button | |
| Controls page | CONTROLS_RESTORE_QUESTION | Әдепкі басқаруды қайтару керек пе? Өзгерткен барлық пернелер бастапқы күйіне оралады. | confirm question | |
| Controls page | CONTROLS_PRESS_KEY | Пернені басыңыз… | slot while waiting for a key | |
| Controls page | CONTROLS_CAPTURE_HINT | Пернені не тышқан батырмасын басыңыз. Esc — бас тарту, Backspace — тазалау. | status line during the capture | |
| Controls page | CONTROLS_MSG_BOUND | «{action}»: {key} | "Jump: K" after binding | |
| Controls page | CONTROLS_MSG_SWAPPED | Пернелер алмасты: «{action}» және «{other}» | two actions swapped keys | |
| Controls page | CONTROLS_MSG_RESERVED | Бұл перне ойынға бекітілген | key reserved by the game (Esc, P, F-keys) | literal "fixed to the game"; better word? |
| Controls page | CONTROLS_MSG_INVALID | Бұл батырманы тағайындауға болмайды | that button can't be assigned | |
| Controls page | CONTROLS_MSG_LAST_BINDING | Әр әрекетке кемінде бір перне керек | every action needs at least one key | |
| Controls page | CONTROLS_MSG_CLEARED | «{action}»: перне алынды | slot cleared | |
| Controls page | CONTROLS_MSG_RESET_ACTION | «{action}»: әдепкі пернелер қайтарылды | row reset | |
| Controls page | CONTROLS_MSG_TAKEN_BACK | «{action}»: әдепкі пернелер қайтарылды, мына әрекеттерден алынды: {others} | row reset that took keys back from other actions | |
| Controls page | CONTROLS_MSG_RESTORED | Әдепкі басқару қайтарылды | all defaults restored | |
| Controls page | CONTROLS_MSG_SAVE_FAILED | Басқару өзгерді, бірақ сақталмады | changed but the save failed | |
| Controls page | CONTROLS_SECTION_KEYS | Пернетақта мен тышқан | Controls page section title: keyboard and mouse | |
| Controls page | CONTROLS_SECTION_TOUCH | Сенсорлық батырмалар | Controls page section title: on-screen touch buttons | |
| Controls page | CONTROLS_EDIT_LAYOUT | Батырмалар орнын баптау | button that opens the touch layout editor | |
| Level hint | MSG_SWORD_KEYS (changed) | Қылыш табылды. Соққы: {keys} | sword pickup hint; {keys} becomes the attack keys joined with CONTROLS_OR, e.g. «J немесе Тышқан сол» | word order "Strike: J or …" chosen so any key list fits after the colon |
| Touch layout editor | LAYOUT_HINT | Жылжыту үшін батырманы сүйреңіз. Таңдап, өлшемін өзгерту үшін басыңыз. | how the editor works | |
| Touch layout editor | LAYOUT_SIZE | Өлшемі | size slider label | |
| Touch layout editor | LAYOUT_OPACITY | Мөлдір еместігі | opacity slider label | «Көрінуі» (visibility) may read more naturally |
| Touch layout editor | LAYOUT_LEFT_HANDED | Солақайға | left-handed preset toggle | |
| Touch layout editor | LAYOUT_RESET_SELECTED | Таңдалғанды қайтару | put the selected button back | |
| Touch layout editor | LAYOUT_RESET_ALL | Барлығын қайтару | put every button back | |
| Touch layout editor | LAYOUT_DONE | Дайын | save and close | |
| Touch layout editor | LAYOUT_NO_OVERLAP | Батырмалар бір-бірін жаппауы керек | buttons can't overlap (refused move / resize) | |
| Touch layout editor | LAYOUT_OVERLAPS_HERE | Бұл экранда батырмалар бір-бірін жабады, сондықтан ойын әдепкі орналасуды қолданады | layout overlaps on this screen shape | long; fits in two lines |
| Touch layout editor | LAYOUT_DISCARD_QUESTION | Батырмалар орналасуындағы өзгерістерден бас тарту керек пе? | confirm discarding changes | |
| Touch layout editor | LAYOUT_SAVE_FAILED | Орналасу сақталмады, қайталап көріңіз | save refused | |
| Level hint | MSG_EXIT_OPEN | Шығу порталы ашылды! | exit portal unlocked toast | |
| HUD camera | HUD_CAM_FPS | 1-жақ | 1st-person toggle button caption | short form for compact button |
| HUD camera | HUD_CAM_BACK | Сырттан | 3rd-person / exit FPS button caption | |
| Level hint | MSG_CAM_FPS | 1-жақтан көрініс (V — шығу) | first-person view toast | |
| Level hint | MSG_CAM_DEFAULT | Тарау камерасы қосылды | default chapter camera toast | |
| Store short | short_description.txt | Зындан, Орман мен Қамалдағы 9 деңгейден өтіп, алтын жина да 3 басшыны жең! | 3-chapter store short blurb | «басшы» vs «босс» |
| Level story | STORY_CH1 | {name}, зындан күтіп тұр. Алтын жина да Сақшыны жең. | Chapter 1 intro story toast | «да» vs «және» after imperative |
| Level story | STORY_CH2 | {name}, Сыбырлаған орманға келдің. Садақшылардан сақтан. | Chapter 2 intro story toast | «Сыбырлаған орман» for Whispering Forest |
| Level story | STORY_CH3 | {name}, алда Түнгі қамал тұр. Әміршіні жең. | Chapter 3 intro story toast | «Әмірші» matches BOSS_CASTLE_NAME |
| Win screen | WIN_HERO_LINE | Батыр: {name} | Hero name line on WinScreen | |
| Hero select | HERO_MALE_A..F, HERO_FEMALE_A..F | Алрик, Борин, Вигго, Гаррет, Дорн, Эйнар, Айра, Бриса, Вельма, Гвен, Дара, Эльза | Transliterated fantasy hero names | |
