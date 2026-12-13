# Settings: controls and touch layout

One settings screen (`scenes/ui/settings/settings_menu.tscn`) serves the main menu and the pause
menu. Its Controls tab rebinds keyboard / mouse keys and opens the touch layout editor.

| Controls page | Capturing a key | Swap message and touch section |
|---|---|---|
| ![](settings/controls_keys.png) | ![](settings/controls_capture.png) | ![](settings/controls_swap_touch.png) |

| Editor, control moved (4:3) | Editor, control selected (19.5:9) | Editor, overlap refused (16:9) |
|---|---|---|
| ![](settings/editor_moved.png) | ![](settings/editor_selected.png) | ![](settings/editor_overlap.png) |

## Architecture

```mermaid
flowchart LR
    subgraph UI
        CP[ControlsPage<br>scripts/ui/settings/controls_page.gd]
        LE[LayoutEditor<br>scripts/ui/settings/layout_editor.gd]
    end
    BM[BindingModel<br>pure rules]
    IB[InputBindings<br>autoload]
    SG[SaveGame<br>save.json v4]
    IM[InputMap]
    TLM[TouchLayoutModel<br>pure rules]
    TC[touch_controls.gd<br>in-game layer]

    CP -- set_binding / reset --> IB
    IB -- checks with --> BM
    IB -- set_key_bindings --> SG
    SG -- key_bindings_changed --> IB
    IB -- physical keycodes, mouse buttons --> IM
    LE -- edits a working copy of --> TLM
    LE -- Done: set_touch_layout --> SG
    SG -- touch_layout_changed --> TC
    TC -- layout per safe area --> TLM
```

- **BindingModel** (`scripts/settings/binding_model.gd`) holds the rules and touches no InputMap:
  - two slots per action, keyboard and mouse only, stored by physical keycode;
  - a key is held by at most one slot; assigning a key that another slot holds swaps the two;
  - every action keeps at least one binding;
  - Esc, F3, F4, F8, F9, pause's P and every `ui_*` / `debug_*` action are reserved.
- **InputBindings** (autoload, `scripts/autoload/input_bindings.gd`):
  - takes the defaults from `project.godot` once (`BindingDefaults`);
  - writes the bindings to InputMap, replacing only key and mouse events (gamepad events stay);
  - saves through SaveGame.
- **TouchLayoutModel** (`scripts/settings/touch_layout_model.gd`) holds the layout of the six on-screen controls:
  - a control you haven't moved sits at its classic corner position;
  - a moved one keeps its centre as a fraction of the safe area, so it adapts to any screen shape;
  - scale 0.6–1.6 per control, one opacity 0.3–1.0, and a left-handed (mirror) preset;
  - edits that would overlap another control are refused;
  - a saved layout that overlaps on the current screen shape is drawn as the default layout.
- **touch_controls.gd** draws the in-game controls from the saved layout:
  - it lays them out again when the safe area or the saved layout changes;
  - touches are ignored while the tree is paused.
  - **TouchSupport.controls_visible()** decides whether the layer is shown; the Controls page uses the
    same function for its Touch layout section.
- **LayoutEditor** works on a copy:
  - it shows preview copies of the controls without their scripts, so it never sends input;
  - it writes once, on Done; Cancel with changes asks first;
  - it runs while the tree is paused, and from the main menu it shows no banner, so its area equals
    the in-game area.

## Save format (version 4)

`user://save.json` gains two fields; a version-3 save gets their defaults. Each entry is checked by
its model on load: a bad entry falls back to its default with a warning.

```json
{
  "version": 4,
  "key_bindings": {
    "move_forward": [{"type": "key", "code": 87}, {"type": "key", "code": 4194320}],
    "jump":         [{"type": "key", "code": 32}, {"type": "key", "code": 75}],
    "attack":       [{"type": "key", "code": 74}, {"type": "mouse", "code": 1}],
    "camera_left":  [{"type": "key", "code": 81}, null]
  },
  "touch_layout": {
    "opacity": 0.8,
    "mirrored": false,
    "controls": {
      "attack": {"x": 0.78125, "y": 0.648, "scale": 1.0},
      "jump":   {"scale": 1.2},
      "stick":  {"scale": 1.0}
    }
  }
}
```

The example is trimmed: the real save lists every rebindable action and all six controls.

- **Key bindings:**
  - every action has exactly two slots, and `null` is an empty slot;
  - `code` is a physical keycode (`InputEventKey.physical_keycode`; 4194320 is the Up arrow) or a
    `MouseButton` (1 = left);
  - modifiers aren't stored.
- **Touch layout:**
  - `x` / `y` appear only for a control you moved, as a fraction (0–1) of the safe area;
  - without them, the control uses its default position.

## Adding a rebindable action

1. **Input Map:** add the action in Project Settings → Input Map with one or two key / mouse-button
   events, which become its defaults. Use physical keycodes. A third key / mouse event would be
   dropped with an error; gamepad events are fine and aren't touched. An action named `ui_*`,
   `debug_*` or `pause` is never rebindable.
2. **Label:** add `CONTROLS_ACTION_<NAME>` in the block at the end of `localization/strings.csv`
   (en, ru, kk) and the Kazakh line to `docs/store/listing/kk/REVIEW.md`.
3. **Controls page:** add the action to `ACTION_ORDER` and `ACTION_NAMES` in
   `scripts/ui/settings/controls_page.gd`. A rebindable action without a row is logged at start.
4. **Saves and tests:** nothing to migrate. A save without the new action gets its defaults (with a
   warning). Run the tests: `test_binding_model`, `test_input_bindings` and `test_controls_page`
   check the defaults and rows against InputMap.

## Tests

Every suite is a headless script that prints `ok` / `FAIL` per check and exits non-zero on any
failure. Each one uses its own scratch save, so your `save.json` is untouched.

```sh
godot --headless --path . -s res://tests/test_binding_model.gd
```

| Suite | Covers |
|---|---|
| `test_binding_model.gd` | slots, swap, reserved keys, last binding, from_dict / to_dict |
| `test_binding_labels.gd` | key and mouse names, layout-aware labels |
| `test_input_bindings.gd` | InputMap follows the bindings, save and reload, gamepad events kept |
| `test_save_game.gd` | v3 → v4 migration, round trip, refused bindings / layouts |
| `test_settings_menu.gd` | tabs, both menus, pause context, focus, no banner in Settings and in the editor |
| `test_controls_page.gd` | capture, swap, reset, restore, status line, opening the editor |
| `test_touch_layout_model.gd` | default layout = the classic one at 16:9 / 19.5:9 / 4:3, fractions, overlap |
| `test_touch_controls.gd` | saved layout drawn at three aspects, scale, opacity, paused tree ignores touches |
| `test_touch_editor.gd` | drag, refusal, size, opacity, left-handed, reset, Done / Cancel, no input sent |

After adding a class or editing `strings.csv`, run `godot --headless --path . --import` once, so the
class cache and translations are rebuilt. The capture tools that check text fit need a window:
`godot --path . --rendering-method mobile -s res://tools/capture_l10n.gd -- --out=<folder>`.
