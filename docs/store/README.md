# Store kit — Dungeon Delver (Google Play)

| File | What |
|---|---|
| `listing/<locale>/title.txt`, `short_description.txt`, `full_description.txt` | Store texts for `en-US`, `ru-RU`, `kk` (Play / fastlane layout) |
| `listing/kk/REVIEW.md` | Kazakh phrases to check with a native speaker |
| `icon_512.png` | App icon, 512 × 512, opaque |
| `feature_graphic.png` | Feature graphic, 1024 × 500 |
| `screenshots/<lang>_<n>_<screen>.jpg` | 5 phone screenshots per language, 1920 × 1080: menu, heroes, levels, level 1, boss |
| `store_page_draft.pdf` | The whole store page as a PDF draft |

Rebuild:

```bash
# art and screenshots (with a window, Mobile renderer)
godot --path . --rendering-method mobile -s res://tools/capture_store.gd -- --out=$PWD/docs/store
# PDF (Python standard library + WeasyPrint: brew install weasyprint)
python3 tools/build_store_pdf.py
# length / size checks
godot --headless --path . -s res://tests/test_store.gd
```

How the pictures are made: `tools/capture_store.gd` composes the icon and the feature graphic from
the game's own assets (Kenney CC0 character, enemy, sword and coin models; the menu background
`assets/ui_gen/bg_menu.jpg`, the title sign `assets/ui_gen/sign.png` and the Rubik font), and
takes the screenshots from the running game with a throwaway save. Enemy debug labels and vision
lines (debug builds only) are hidden; the boss screenshot is staged (the hero is placed in front of
the boss, made invincible for the picture, and the boss fires on cue).

## Needs a human decision

1. **Kazakh texts**: written by the assistant; `listing/kk/REVIEW.md` lists the doubtful phrases.
2. **Rights to the menu art**: `bg_menu.jpg` and `sign.png` come from generated renders kept in
   `assets/UI/` (see `docs/ai_log.md`). Confirm they may be used in a public store listing.
3. **Hero names in Cyrillic**: hero names are not translated by design, so the English hero-select
   screenshot shows «Алрик». Keep, transliterate (Alrik), or drop that screenshot.
4. **Title**: only "Dungeon Delver" (14 of 30 characters). A subtitle such as "Dungeon Delver:
   Sword & Gold" is possible but changes the game's name in the store.
5. **Play Console forms** not covered here: category (Action or Arcade), content rating
   questionnaire (fantasy violence), target age (the privacy policy says not for under 13),
   "Contains ads" = yes, Data safety form (AdMob collects device identifiers), contact e-mail.
6. **Privacy policy URL**: `docs/PRIVACY.md` has to be published (e.g. GitHub Pages) and the URL
   entered in Play Console and in the AdMob account.
7. **Staged boss screenshot**: a real frame of the game, but arranged; decide whether that is fine.
