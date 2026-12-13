# Dungeon Delver

Изометрический 3D-платформер с элементами экшена: спуститься через два яруса подземелья,
собрать золото, найти меч и ключ, перепрыгнуть пропасти и одолеть Стража подземелья на арене.

- **Движок:** Godot 4.7.2 (GDScript со строгой типизацией)
- **Платформы:** ПК (Windows) и Android (сенсорное управление, экраны с вырезом)
- **Рендерер:** Forward+ на ПК, Mobile на телефоне

## Как запустить

1. Установить Godot 4.7.2.
2. Открыть `project.godot` в редакторе и нажать **F5** (главная сцена — `scenes/main_menu.tscn`).

Или из командной строки:

```bash
godot --path .
```

## Структура игры

Три главы, в выборе уровня между ними переключают стрелки ◄ ►:

- **Глава 1 «Подземелье»:** Уровень 1 «Верхние залы» → Уровень 2 «Обвальные шахты» → Уровень 3 «Арена стража» → экран победы.
- **Глава 2 «Лес»** (открывается победой над Стражем): Уровень 4 «Лесная опушка» → Уровень 5 «Лагерь лучников» →
  Уровень 6 «Поляна вожака» (босс) → экран победы. Подробности — в разделе [Глава 2: Лес](#глава-2-лес).
- **Глава 3 «Замок»** (открывается победой над Лесным вожаком): Уровень 7 «Крепостные ворота» →
  Уровень 8 «Двор под осадой» → Уровень 9 «Тронный двор» (босс) → экран победы.
  Подробности — в разделе [Глава 3: Замок](#глава-3-замок).

Пауза: «Продолжить путь», «Начать заново», «Покинуть подземелье»; на паузе время стоит.

## Управление

| Действие | Клавиатура / мышь | Геймпад | Сенсорный экран |
|---|---|---|---|
| Движение | W A S D, стрелки | левый стик | стик в левом нижнем углу |
| Прыжок | Пробел | A (Cross) | кнопка-стрелка справа внизу |
| Удар мечом | J, левая кнопка мыши | X (Square) | «Удар» в правом нижнем углу |
| Поворот камеры | Q / E | LB / RB | стрелки ◄ ► у правого края |
| Пауза | Esc, P | Start | «II» вверху справа |

## Controls and settings

Settings (main menu or pause menu) has four tabs: Sound, Game, Controls, Language.
- **Controls → Keyboard and mouse** (desktop only): two keys or mouse buttons per action. Taking a
  key that is already used swaps it, and Restore default controls brings back the table above.
  Esc and P stay fixed, and gamepad buttons can't be changed.
- **Controls → Touch layout** (wherever the on-screen controls are shown) opens an editor:
  - drag a control to move it, or tap to select it and change its size;
  - set the opacity of all controls;
  - use the left-handed preset, Reset selected or Reset all;
  - controls can't overlap, and nothing is saved until Done.

Architecture, save format v4, adding an action and running the tests: [`docs/SETTINGS.md`](docs/SETTINGS.md).

## Мобильный интерфейс

Всё интерактивное и весь текст лежат внутри `SafeArea` (`scripts/ui/safe_area.gd`): контейнер берёт
безопасную область экрана (`DisplayServer.get_display_safe_area()`), переводит её из пикселей окна
в координаты UI (stretch `canvas_items` / `expand`, база 1920 × 1080) и отступает от выреза,
скруглённых углов и полоски «домой». Фоны и затемнения — на весь экран.
Текст не меньше 36 px, кнопки не меньше 120 × 120 px при базе 1920 × 1080.

### Предпросмотр устройств (только debug-сборка)

Автозагрузка `DevicePreview` (`scripts/debug/device_preview.gd`) — аналог Unity Device Simulator:
окно получает пропорции устройства (уменьшенные под монитор), а все `SafeArea` — его безопасную область.
Поверх рисуются тёмная плашка выреза, полоска «домой» и жёлтая пунктирная рамка безопасной области.

| Пресет | Разрешение | Вырез (px) |
|---|---|---|
| `phone_16_9` | 1920 × 1080 | нет |
| `notch_19_5_9` | 2532 × 1170 | слева 141, справа 141, снизу 63 |
| `tablet_4_3` | 2048 × 1536 | нет |

- **F8** — следующий пресет (выкл → phone → notch → tablet → выкл).
- **F9** — показать / скрыть рамку и вырез.
- Запуск сразу с пресетом:

```bash
godot --path . -- --device=notch_19_5_9
```

### Счётчик FPS и профилирование на телефоне

Автозагрузка `FpsOverlay` (`scripts/debug/fps_overlay.gd`): FPS, время кадра (среднее и худшее),
время CPU / физики, draw calls, объекты, примитивы, узлы, активные частицы, память и `time_scale`.
Есть в debug-сборке и в release-APK, только если в пресете экспорта в **Features → Custom** указано
`fps_overlay` (сборка для тестеров). По умолчанию скрыт:

- **F3** — показать / скрыть;
- на телефоне — **долгое нажатие (1.2 с) в левом верхнем углу** (касание не перехватывается);
- запуск сразу с счётчиком: `godot --path . -- --fps-overlay`.

**Переключатель «Эффекты»** (Настройки → «Эффекты: вкл / выкл», в debug-сборке и сборке с
`fps_overlay` ещё **F4** в любой момент игры) включает и выключает всё, что добавил «juice pass»:
частицы событий, хит-стоп (и далее тряску, вспышку, постобработку). Выключение посреди игры сразу
возвращает `time_scale` к 1.0 и прячет частицы. Значение хранится в сохранении (`effects_enabled`)
и служит также настройкой доступности. Частицы, которые были до этого этапа (искры удара, взрывы,
пыль камней), переключатель не трогает.

Те же данные (и `juice/time_scale`, `juice/particles_emitting`) видны в **Debugger → Monitors** при
удалённой отладке: на телефоне включить «Для разработчиков» → «Отладка по USB», в
Editor Settings указать Android SDK, подключить телефон и нажать кнопку Android (Remote Deploy) справа
вверху при включённом **Debug → Deploy with Remote Debug**; Profiler и Visual Profiler работают так же.

Замер на компьютере с мобильным рендерером (окно, без v-sync):

```bash
godot --path . --rendering-method mobile --resolution 1920x1080 -s res://tools/measure_fps.gd -- --level=0 [--stress] [--effects=off]
```

### Эффекты: до и после

Один и тот же замороженный кадр уровня 1 (`tools/capture_juice.gd`, мобильный рендерер): Шутер целится
лазером, метка огненного дождя со взрывом, искры подбора, дым смерти, удар по герою. «Выкл» —
вид до этого задания. Тонмаппинг оставлен Linear: Filmic высветлял светлый пол и гасил лазер
(сравнение: `docs/screenshots/juice/desktop_tm2_*.jpg`).

| | Эффекты выкл | Эффекты вкл |
|---|---|---|
| 16:9 | ![](docs/screenshots/juice/phone_16_9_tm0_off.jpg) | ![](docs/screenshots/juice/phone_16_9_tm0_on.jpg) |
| 19.5:9 с вырезом | ![](docs/screenshots/juice/notch_19_5_9_tm0_off.jpg) | ![](docs/screenshots/juice/notch_19_5_9_tm0_on.jpg) |
| 4:3 | ![](docs/screenshots/juice/tablet_4_3_tm0_off.jpg) | ![](docs/screenshots/juice/tablet_4_3_tm0_on.jpg) |

Оверлей врага (нет / замах / замах + удар / удар): ![](docs/screenshots/juice/overlay_states.png)

```bash
godot --path . --rendering-method mobile -s res://tools/capture_juice.gd -- --out=<папка> [--device=notch_19_5_9] [--tonemap=2]
```

### Скриншоты

Нужен обычный запуск с окном (не `--headless`):

```bash
godot --path . -s dev/capture_screens.gd
```

Скрипт проходит по всем пресетам и сохраняет в `screenshots/` (папка в `.gitignore`)
главное меню, выбор героя, HUD, паузу, арену и экран победы. Параметры: `-- --out=<папка> --presets=notch_19_5_9,tablet_4_3`.
В репозиторий закоммичены скриншоты эффектов (`docs/screenshots/juice/`, см. выше) и локализации
(`docs/screenshots/l10n/`, см. ниже).

## Локализация (en / ru / kk)

- Все тексты интерфейса — ключи (`MENU_START`, `HUD_GOLD`, …) в `localization/strings.csv`
  (столбцы `keys,en,ru,kk`; казахский — код `kk`). Godot импортирует CSV в `*.translation`
  (сгенерированные файлы в `.gitignore`, редактор создаёт их при импорте; для тестов без редактора:
  `godot --headless --path . --import`).
- В сценах `text` — это ключ, Control переводит его сам. Текст, собранный в скрипте (`Золото: %d / %d`),
  проходит через `tr()` при показе и обновляется по `NOTIFICATION_TRANSLATION_CHANGED`; `tr()` в `const` нет.
- Язык по умолчанию — язык системы, если это en, ru или kk, иначе en; запасной (fallback) — en.
  Переключатель в «Настройках» меняет язык сразу и сохраняет его в сейв (версия 3; сейв версии 2
  без языка получает язык системы).
- Не переводятся: «Dungeon Delver», имена героев, имя игрока.
- Подсказка про меч зависит от платформы: на телефоне — кнопка «Удар», на компьютере — J, X или ЛКМ.

Проверка длины строк на 16:9 и 19.5:9 во всех трёх языках (с окном, не `--headless`):

```bash
godot --path . --rendering-method mobile -s res://tools/capture_l10n.gd -- --out=<папка> --sheets=<абсолютный путь>/docs/screenshots/l10n
```

Скрипт снимает меню, настройки, подтверждение сброса, героев, уровни, HUD с самыми длинными
подсказками и полосой босса, паузу и экран победы; проверяет, что все элементы внутри безопасной зоны
и текст каждой кнопки помещается в кнопку («layout problems: 0»).

| | en | ru | kk |
|---|---|---|---|
| 16:9 | ![](docs/screenshots/l10n/phone_16_9_en.jpg) | ![](docs/screenshots/l10n/phone_16_9_ru.jpg) | ![](docs/screenshots/l10n/phone_16_9_kk.jpg) |
| 19.5:9 с вырезом | ![](docs/screenshots/l10n/notch_19_5_9_en.jpg) | ![](docs/screenshots/l10n/notch_19_5_9_ru.jpg) | ![](docs/screenshots/l10n/notch_19_5_9_kk.jpg) |

Тесты: `godot --headless --path . -s res://tests/test_localization.gd` (ключи во всех трёх столбцах,
нет пустых ячеек, нет кириллицы в строках скриптов и сцен кроме отладочного оверлея, смена языка на лету,
подсказка по платформе) и `tests/test_save_game.gd` (миграция сейва v2 → v3).

## Реклама (AdMob)

- Плагин [poingstudios/godot-admob-plugin](https://github.com/poingstudios/godot-admob-plugin) **v5.1.0**
  (зафиксирован; в `addons/admob`, Android-библиотеки шаблона v4.7.2 закоммичены в `addons/admob/android/bin`).
  Включён в `project.godot`, iOS-экспорт выключен (`admob/general/ios/enabled=false`).
- Все id и числа — в одном файле `resources/ads/ad_config.tres` (`AdConfig`): только **тестовые id Google**
  (`ca-app-pub-3940256099942544…`), интервал межстраничной рекламы 180 с.
- Правила — `scripts/ads/ad_policy.gd` (`AdPolicy`, чистая логика, без плагина):
  межстраничная — только при переходе на следующий уровень и перед экраном победы, не раньше чем через 180 с
  после запуска и после прошлой (монотонные часы), никогда после смерти/рестарта и при выходе в меню;
  отладочное сокращение интервала работает только в debug-сборке (`OS.is_debug_build()`);
  баннер — только главное меню, выбор уровня, выбор героя, экран победы; награда — одноразовый флаг.
- `AdService` (автозагрузка) — единственная точка входа. Плагин трогает только `scripts/ads/admob_backend.gd`,
  и он загружается **только на Android** с нативным синглтоном `PoingGodotAdMob`. На компьютере и в редакторе
  рекламы нет совсем (кнопка награды скрыта, баннера нет, никаких «фейковых» объявлений).
- Порядок запуска: UMP (запрос статуса согласия → форма, если нужна) → реклама только при статусе
  OBTAINED / NOT_REQUIRED → `MobileAds.initialize` → загрузка. «Настройки → Конфиденциальность» открывает
  форму UMP и видна только там, где она обязательна.
- Пока открыта полноэкранная реклама, дерево сцены на паузе и шина Master заглушена; после закрытия
  (или если показать не удалось) игра продолжает переход.
- Кнопка «Реклама: +1 сердце на следующий уровень» — в выборе уровня и на экране победы; сердце даётся
  только в колбэке `on_user_earned_reward` и снимается `Player` при старте следующего уровня (`Health.setup`).
  Закрыть рекламу раньше или ошибка показа — ничего не дают. Бонус не сохраняется между запусками.
- Баннер не перекрывает меню: `SafeArea` резервирует его высоту снизу. Проверка с худшим случаем
  (баннер 20 % высоты экрана — максимум, который Google называет для якорных адаптивных баннеров):

```bash
godot --path . --rendering-method mobile -s res://tools/capture_l10n.gd -- --out=<папка> --sheets=<абсолютный путь>/docs/screenshots/ads --banner=0.2
```

Серый прямоугольник «AdMob banner (layout preview)» рисует только этот инструмент; кнопки награды и
конфиденциальности он показывает принудительно, чтобы проверить и их.

| | en | ru | kk |
|---|---|---|---|
| 16:9 | ![](docs/screenshots/ads/phone_16_9_en.jpg) | ![](docs/screenshots/ads/phone_16_9_ru.jpg) | ![](docs/screenshots/ads/phone_16_9_kk.jpg) |
| 19.5:9 с вырезом | ![](docs/screenshots/ads/notch_19_5_9_en.jpg) | ![](docs/screenshots/ads/notch_19_5_9_ru.jpg) | ![](docs/screenshots/ads/notch_19_5_9_kk.jpg) |

Тесты: `godot --headless --path . -s res://tests/test_ads.gd` (правила 180 с, рестарт, баннер по экранам,
одноразовая награда, тестовые id; `AdService` с подменным бэкендом из самого теста: согласие, пауза и звук,
продолжение после закрытия/ошибки, награда только из колбэка; GameFlow и экраны игры).

**Не проверено без телефона:** форма согласия, реальная загрузка и показ рекламы, высота и место баннера
(в т.ч. относительно выреза), сборка Gradle/AAB с плагином.

## Пулинг снарядов

- `NodePool` (`scripts/pooling/node_pool.gd`) — один на уровень, его добавляет `level.gd` (как FxDirector).
  Через него идут кость скелета-стрелка (`bone_bolt`), огненные шары босса, капли огненного дождя и
  круги-предупреждения (`telegraph_marker`: у дождя и у обвала). Вместо `instantiate()` — `NodePool.take()`,
  вместо `queue_free()` — `NodePool.give_back()`.
- Снаряд возвращается в пул при попадании, по истечении `lifetime` (таймер с паузой) и когда он побывал
  на экране и улетел за край больше чем на 25 % ширины экрана (дождь падает сверху из-за кадра — для него
  это выключено). Снаряд, ни разу не бывший на экране, летит дальше: он ещё может попасть в кадр.
- Запаркованный узел инертен: скрыт, `process_mode = DISABLED`, `monitoring = false`, таймер остановлен,
  у маркера убит tween и сняты все обработчики `finished`, стоит на (0, −1000, 0). При повторном взятии
  `pool_reuse()` возвращает все поля к значениям только что созданного узла (скорость, урон, направление,
  флаги, таймер на полный срок, перезапуск следов-частиц).
- Узлы пула — дети пула (не сироты), освобождаются вместе с уровнем; больше 48 запаркованных на сцену
  не держится.

Замер: `godot --path . --rendering-method mobile -s res://tools/measure_pooling.gd` — 300 выстрелов
(кость / шар по очереди, каждый пятый — капля дождя со своим кругом) в арене со стенами, пулинг выключен
и включён, по 3 прогона, после отброшенного прогрева. Apple M1, Mobile renderer, v-sync выключен:

| сценарий | пулинг | instantiate / free | узлы: до → пик → после | объекты: до → пик → после | сироты | MEMORY_STATIC после | `take()` на выстрел | шаг физики, среднее |
|---|---|---|---|---|---|---|---|---|
| плотный (6 за кадр) | выкл | 360 / 360 | 37 → 1269 → 37 | 2440 → 3912 → 2440 | 0 | +0,03 МБ | ~47 мкс | 3,4–5,0 мс |
| плотный (6 за кадр) | вкл | 276 / 84 (84 повторно) | 37 → 1297 → 901 | 2440 → 3940 → 3400 | 0 | +8,6 МБ | ~46 мкс | 3,4–4,2 мс |
| ровный (1 раз в 3 кадра) | выкл | 360 / 360 | 37 → 141 → 37 | 2440 → 2566 → 2440 | 0 | +0,03 МБ | ~177 мкс | 2,0–2,05 мс |
| ровный (1 раз в 3 кадра) | вкл | 24 / 0 (336 повторно) | 37 → 145 → 145 | 2440 → 2570 → 2560 | 0 | +1,2 МБ | ~58 мкс | 1,25–1,37 мс |

Честно: выигрыш небольшой. В ровном темпе (ближе к игре: веер босса и два стрелка) пул убирает 93 %
созданий и удалений узлов, `take()` дешевле в 3 раза, средний шаг физики ниже на ~0,7 мс — но и без пула
это 0,2–0,3 мс на выстрел на M1; p95 шага (5–8 мс) шумный и одинаков в обоих режимах. В плотном залпе
почти всё живо одновременно, пулу нечего переиспользовать, а после залпа он держит ~860 узлов и +8,6 МБ
до конца уровня. Сирот и утечек нет ни в одном режиме. На телефоне не мерилось.

Тесты: `godot --headless --path . -s res://tests/test_pooling.gd` (повторное использование сбрасывает
состояние, возврат по попаданию / по времени / за краем экрана, нет «старого» падения дождя и старых
обработчиков у круга, 200 циклов без роста, пулинг выключен = как раньше, Shooter на уровне 1 стреляет
из пула).

## Страница магазина (Google Play)

Всё в [`docs/store/`](docs/store/README.md): тексты en-US / ru-RU / kk (`listing/`; казахские фразы,
в которых нет уверенности, — в `listing/kk/REVIEW.md`), иконка 512 × 512, баннер 1024 × 500,
по 5 скриншотов на язык (1920 × 1080) и черновик страницы `store_page_draft.pdf`.

- Картинки и скриншоты: `godot --path . --rendering-method mobile -s res://tools/capture_store.gd -- --out=$PWD/docs/store`
  (только ассеты игры: модели Kenney CC0, фон и вывеска меню, шрифт Rubik; скриншоты — из запущенной игры).
- PDF: `python3 tools/build_store_pdf.py` (стандартная библиотека Python + [WeasyPrint](https://weasyprint.org)).
- Проверка длины текстов (заголовок ≤ 30, краткое ≤ 80, полное ≤ 4000) и размеров картинок:
  `godot --headless --path . -s res://tests/test_store.gd`.

Что решает человек — список в [`docs/store/README.md`](docs/store/README.md#needs-a-human-decision).

## Audio sources

Every audio file in the project (44.1 kHz, 16-bit mono WAV, 100% original procedural audio generated for the Design + Audio pass).

| File | Where used | Source | License |
|---|---|---|---|
| `assets/Audio/menu_music.wav` | menu and win screen music (MusicPlayer.MENU_TRACK) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/levels_music.wav` | Chapter 1 Dungeon levels music (MusicPlayer.LEVEL_TRACK) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/forest_music.wav` | Chapter 2 Forest levels music (MusicPlayer.FOREST_TRACK) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/castle_music.wav` | Chapter 3 Castle levels music (MusicPlayer.CASTLE_TRACK) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/final_round_music.wav` | boss arena music in all chapters (MusicPlayer.BOSS_TRACK) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/coin.wav`, `generated/coin_2.wav`, `generated/coin_3.wav` | pickup: coin, key, sword (via randomizers/pickup.tres) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/jump.wav`, `generated/jump_2.wav`, `generated/jump_3.wav` | hero jump (via randomizers/jump.tres) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/hurt.wav`, `generated/hurt_2.wav`, `generated/hurt_3.wav` | hero takes damage (via randomizers/hurt.tres) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/death.wav` | hero death (player.tscn) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/heal.wav` | potion pickup (scenes/hazards/potion.tscn) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/gate_open.wav` | locked gate opens (locked_gate.tscn) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/explosion.wav` | bomb explosion, 3D (bomb.tscn) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/sword_swing.wav`, `generated/sword_swing_2.wav`, `generated/sword_swing_3.wav` | hero sword swing (via randomizers/sword_swing.tres) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/sword_hits/sword_hit_1.wav`, `sword_hit_2.wav`, `sword_hit_3.wav` | sword hits an enemy (via randomizers/sword_hit.tres) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/boss_sound/boss_roar.wav`, `roar_2.wav`, `roar_3.wav` | boss wakes up and telegraph, 3D (via randomizers/boss_roar.tres) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/boss_sound/angry.wav` | boss enrage at half HP, 3D (boss.tscn) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/enemy_windup.wav`, `generated/enemy_windup_2.wav`, `generated/enemy_windup_3.wav` | wind-up of Minion, Charger, Shooter aim, 3D (via randomizers/enemy_windup.tres) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/generated/enemy_death.wav`, `enemy_death_2.wav`, `enemy_death_3.wav` | enemy death, 3D (via randomizers/enemy_death.tres) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/generated/footstep_1.wav`, `footstep_2.wav`, `footstep_3.wav` | hero running footsteps (via randomizers/footstep.tres) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/generated/land.wav` | hero heavy landing impact (player.tscn) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/generated/ui_click.wav` | click on every button (scenes/systems/ui_sounds.tscn) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/generated/win.wav` | exit reached / boss defeated (level scenes, win_sound) | generated by tools/generate_audio_kit.py (own code). | License: own work. |
| `assets/Audio/generated/lose.wav` | hero died, before the restart (level scenes, lose_sound) | generated by tools/generate_audio_kit.py (own code). | License: own work. |

`assets/Audio/randomizers/*.tres` are `AudioStreamRandomizer` sets (`random_pitch` 1.08, i.e. pitch in 0.926..1.08) across 3 variants per event. All levels, music crossfades, 3D falloff and pause softening are tuned in `resources/audio_mix.tres`.

## Оформление по главам (Design + Audio)

- **Музыка по главам**: меню (`menu_music.wav`), подземелье (`levels_music.wav`), лес (`forest_music.wav`), замок (`castle_music.wav`) и арена боссов (`final_round_music.wav`); `MusicPlayer.play_level(boss, chapter)` выбирает трек автоматически с равной по мощности кросс-фэйд склейкой.
- **UI-темы глав (`scripts/ui/chapter_theme.gd`)**: глава 1 использует базовую каменную тему (`assets/ui_gen/ui_theme.tres`), глава 2 («Лес») — изумрудно-дубовые рамки и кнопки (`forest_*.png`), глава 3 («Замок») — бордово-золотые рамки и кнопки (`castle_*.png`). Тема автоматически применяется в выборе уровня, HUD, полосе босса, паузе и на экране победы (`tools/generate_chapter_ui.py`).
- **Шейдеры, свет и читаемость**: мировые процедурные материалы полов/мостов (`shaders/dungeon_floor.gdshader`, `forest_grass.gdshader`, `wood_planks.gdshader`, `castle_stone.gdshader`), сбалансированная глубина тумана и контровой свет в `scenes/systems/lighting*.tscn`, вертикальный луч портала выхода (янтарный -> изумрудный при сборе золота и открытии ворот), подсветка ключа, общий шейдер полоски HP у врагов (`enemy_hp_bar.gdshader`) без выделений памяти при ударе и скрытие отладочных конусов (`show_debug = false`).

## Глава 2: Лес

Три уровня на ассетах [Kenney Mini Forest](https://kenney.nl) 1.0 (CC0, лицензия лежит рядом:
`assets/Forest/License.txt`), устроены так же, как уровни 1–3: геометрия, монеты и предметы — в сцене,
враги, цель и камнепад — в `resources/levels/level_4.tres`, `level_5.tres`, `level_6_boss.tres`.

| Уровень | Что в нём | Золото для выхода |
|---|---|---|
| 4 «Лесная опушка» | лесной орк в патруле, мост, лучник у смотровой площадки (монета наверху), три травяных столба над пропастью, таран у выхода | 6 из 9 |
| 5 «Лагерь лучников» | движущаяся платформа, лагерь (орк, лучник, ключ на деревянном помосте), ворота на узкой тропе, поляна с камнепадом (лучник, зомби), мост к выходу | 9 из 13 |
| 6 «Поляна вожака» | арена 16 × 16, четыре каменные глыбы — укрытие от огненных шаров; босс «Лесной вожак» | — |

- Пропы с коллизиями — `scenes/props/forest/` (деревья, скалы, палатка, забор, мишень, деревянный помост,
  травяной пол `grass_slab` / столб `grass_pillar`, дощатый мост `plank_slab`, скалы под островами `cliff_rock`,
  пропасть `forest_chasm`); свет и туман — `scenes/systems/lighting_forest.tscn`.
- Враги: лесной орк (`resources/enemies/forest_orc.tres`, сцена Minion), лесной лучник
  (`scenes/enemies/forest_archer.tscn` — Shooter с моделью лучника и стрелами `scenes/projectiles/arrow.tscn`
  из пула), босс `scenes/enemies/forest_boss.tscn` (тот же Boss, свои числа в `forest_boss.tres`, зелёная аура,
  имя на полосе — ключ `BOSS_FOREST_NAME` через `Boss.display_name_key`).
- Главы: `LevelData.chapter` и `LevelCatalog.chapter_titles` (ключи `CHAPTER_1_TITLE`, `CHAPTER_2_TITLE`).
  У `level_3_boss` теперь `next_level_id = level_4`: победа над Стражем открывает лес, но забег, как и раньше,
  заканчивается экраном победы — `LevelCatalog.ends_run()` считает конец главы концом забега.
  Сохранение не менялось (версия 3): открытые уровни — по id.
- Старые сейвы, где Страж уже побеждён, лес не открывают: его откроет следующая победа над Стражем.
  Для проверки уровня без прохождения — открыть сцену в редакторе и нажать F6.
- Тесты: `godot --headless --path . -s res://tests/test_chapter_2.gd` (главы в каталоге и в выборе уровня,
  открытие леса, загрузка трёх уровней, все прыжки уровней 4–5 и движущаяся платформа — настоящим вводом,
  ворота держат героя без ключа); уровни 4–6 добавлены в `test_balance_data.gd` и `test_level_flow.gd`.

## Глава 3: Замок

Три уровня на ассетах [Kenney Castle Kit](https://kenney.nl) 2.0 (CC0, `assets/Castle/License.txt`), устроены
так же, как лес: геометрия, монеты и предметы — в сцене, враги, цель и обстрел — в
`resources/levels/level_7.tres`, `level_8.tres`, `level_9_boss.tres`. Освещение — закат
(`scenes/systems/lighting_castle.tscn`), под островами — каменные основания, внизу — ров (`castle_moat`).

| Уровень | Что в нём | Золото для выхода |
|---|---|---|
| 7 «Крепостные ворота» | берег, каменный мост через ров, двор за стеной (два стражника, баллиста), ступень на террасу (таран), три столба над рвом | 7 из 10 |
| 8 «Двор под осадой» | движущаяся платформа, двор под обстрелом катапульт (бомбы и камни), стражник, вампир, баллиста, ключ на каменном блоке, ворота в северной стене, внутренний двор (стражник, вампир), мост к выходу | 10 из 14 |
| 9 «Тронный двор» | арена 16 × 16 в стенах замка, четыре зубчатые колонны — укрытие; босс «Владыка замка» | — |

- Пропы с коллизиями — `scenes/props/castle/` (стена, угол, колонна, квадратная башня, сторожевая башня,
  каменный блок-ступень, катапульта, таран, камни, деревья; каменный пол `stone_slab`, столб `stone_pillar`,
  мост `stone_bridge` с арками `bridge_arch`, основания `castle_foundation`).
- Враги: стражник замка (`castle_guard.tres`, скелет, 3 сердца), баллиста (`scenes/enemies/castle_ballista.tscn` —
  Shooter без отступления: стоит на месте, поворачивается и стреляет стрелами из пула), вампиры
  (`vampire.tres`), таран (`charger.tres`); босс `scenes/enemies/castle_boss.tscn` — Boss с моделью вампира,
  фиолетовой аурой и своими числами (`castle_boss.tres`), имя — ключ `BOSS_CASTLE_NAME`.
- `level_6_boss.next_level_id = level_7`: победа над Лесным вожаком открывает замок, забег заканчивается экраном
  победы. Сейв не менялся.
- Тесты: `godot --headless --path . -s res://tests/test_chapter_3.gd` (глава в каталоге и выборе уровня, открытие
  замка, загрузка трёх уровней, баллиста не сходит с места, все прыжки уровня 7 и все пути уровня 8 — настоящим
  вводом). Общий код прохождения уровней для тестов глав — `tests/level_walker.gd`.

## Ассеты и журнал ИИ

Модели: Kenney (CC0) — `assets/Map`, `assets/Characters`, `assets/Enemies`, `assets/Forest` (Mini Forest),
`assets/Castle` (Castle Kit).
Источники и лицензии звуков — в разделе [Audio sources](#audio-sources) выше.
Подробный журнал работы ИИ-ассистентов — в [`docs/ai_log.md`](docs/ai_log.md).
