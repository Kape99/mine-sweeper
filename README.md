# Mine Sweeper

A minimal, touch-friendly minesweeper game built with **Godot 4.7** for mobile devices. Features three distinct board geometries — **square**, **triangular**, and **hexagonal** — each with its own neighbor topology and visual style.

## Table of Contents

- [Game Overview](#game-overview)
- [How to Play](#how-to-play)
- [Setup Flow](#setup-flow)
- [Gameplay Flow](#gameplay-flow)
- [Architecture](#architecture)
  - [Project Structure](#project-structure)
  - [Scene Tree](#scene-tree)
  - [Board System](#board-system)
  - [Board Topology: Wrap vs. Classic](#board-topology-wrap-vs-classic)
  - [Cell State](#cell-state)
  - [Global State](#global-state)
  - [Settings & Persistence](#settings--persistence)
  - [Camera](#camera)
  - [UI](#ui)
- [Design Decisions](#design-decisions)
- [Testing](#testing)

---

## Game Overview

Classic minesweeper rules on non-standard grids:

- **Square board** — 8 neighbors per cell (Chebyshev adjacency)
- **Triangle board** — 12 neighbors per cell (edge + vertex sharing)
- **Hexagonal board** — 6 neighbors per cell (offset coordinates)

Board dimensions and mine density are configurable from the main menu (rows, columns, bomb percentage), so any geometry can be tuned from tiny to large. The game is designed for portrait-mode mobile with touch input, but also supports mouse and scroll wheel on desktop.

## How to Play

1. **Tap** a cell to reveal it
2. **Toggle the flag button**, then tap cells to flag/unflag suspected mines
3. Revealing a cell with **0 adjacent mines** triggers a flood-fill that auto-reveals all connected safe cells in a wave animation
4. Revealing a **mine** ends the game — all remaining mines are shown in a ripple from the explosion point
5. **Win** by revealing every non-mine cell

The first tap is always safe: mines are placed *after* the first click, excluding the tapped cell and its immediate neighbors (`SAFE_ZONE_DISTANCE = 1`). On boards too small or dense for that, the safe zone shrinks down to just the tapped cell so every requested mine still fits — the mine counter and win condition always reflect the mines actually placed.

The **seed** (empty = random, configurable in Settings) seeds the mine-placement RNG and auto-opens the center cell so every player gets the same layout and opening. The **Daily Challenge** uses today's UTC date (`YYYY-MM-DD`) as its seed for board geometry, size, mine density, and layout, with scores submitted to Talo's `"daily"` leaderboard.

---

## Setup Flow

```
┌────────────────────────────────────┐
│     MainMenu (standalone scene)    │
│  [Account]  Mine Sweeper  [⚙]      │
│                                    │
│  DAILY CHALLENGE · <UTC date>      │
│  [ PLAY DAILY ]  [ Leaderboard ]   │
│                                    │
│  [ Hexagon | Square | Triangle ]   │
│  [ Easy    | Medium | Hard     ]   │
│  [ Solid   | Wrap   ]   [ PLAY ]   │
└────────────────────────────────────┘
       │ Play / Daily        │ Settings / Account / Leaderboard
       ▼                     ▼
┌───────────────────────┐  ┌──────────────────────────┐
│ Board loads            │  │ SettingsMenu (via        │
│ board scene            │  │ ScreenManager) or modal  │
│ instantiated, cells    │  │ Account / Leaderboard    │
│ created (reused from   │  │ overlay in               │
│ background build if    │  │ ScreensContainer         │
│ settings match)        │  │                          │
└───────────────────────┘  └──────────────────────────┘
```

1. **MainMenu** (`Scenes/Menu/MainMenu.tscn`, `main_menu.gd`) is shown through `ScreenManager` and uses `SegmentedButton` controls for board type (display order Hexagon / Square / Triangle; canonical indices remain `0=Triangle, 1=Square, 2=Hexagon`), difficulty presets (`Easy`, `Medium`, `Hard`), and topology (`Solid` / `Wrap`). It also hosts the Daily Challenge card, Talo Account button, and Leaderboard button.
2. Player taps **Play** or **Play Daily** → `main_menu.gd` emits `start_requested(board, cols, rows, mine_perc, board_wrap, board_seed, is_daily)` → `base.gd._load_game()` runs:
   - Takes the background-prepared board if it matches, or instantiates from `{0: triangle, 1: square, 2: hexagon}`
   - Computes mine count from `rows * cols * mine_perc`
   - Starts in defuse mode (`GlobalState.is_defusing = true`); the first tap always opens a cell
   - Calls `board.start_game(cols, rows, mines, board_wrap, board_seed)` (seeded/daily games auto-open the center cell immediately)
   - Configures the camera: unconstrained + centered in wrap mode, bounds-clamped in classic mode
3. Player taps **Settings** (from MainMenu or the in-game Pause overlay) → `ScreenManager.push()` shows `SettingsMenu` on top (`dismiss_current=false`); raw rows/cols/bomb%/seed and touch-timing sliders live there.
4. Player taps **Account** or **Leaderboard** → opens `AccountScreen` (Talo login/register/logout) or `LeaderboardScreen` (Talo `"daily"` leaderboard) inside `ScreensContainer`; pressing `Esc` / Android Back dismisses them.


---

## Gameplay Flow

```
First tap
   │
   ▼
_first_move(cell)
   ├── _place_mines(cell)     Fisher-Yates shuffle, O(n)
   │     └── mark_as_mine() / increment_nearby() on affected cells
   └── on_game_started.emit() → UI shows mine counter
   │
   ▼
_on_cell_pressed(cell, nearby)
   │
   ├── [defuse mode ON] → cell.defuse()
   │     State: Unknown ↔ Defused (toggle)
   │     Emits cell_defused → updates counter
   │
   └── [defuse mode OFF] → cell.explore()
         State: Unknown → Explored
         │
         ├── [nearby == -1] → MINE
         │     Emits cell_exploded
         │     → _handle_explosion()
         │       ├─ _is_game_over = true
         │       ├─ on_game_finished(false)
         │       ├─ _reveal_mines_from(cell)  ← tween wave animation
         │       └─ haptic feedback
         │
         ├── [nearby == 0] → EMPTY
         │     Emits cell_explored (+1 explored count)
         │     → _explore_nearby(cell)
         │       BFS flood fill, sorted by distance
         │       Single tween reveals all in wave
         │
         └── [nearby > 0] → NUMBER
               Emits cell_explored (+1 explored count)
               Shows digit on cell
               │
               ▼
         if _explored == _to_be_explored → WIN
               on_game_finished(true)

Game end → Final screen ("Good job!" / "Oh no!")
        → "Back to Menu" frees the board, returns to main menu
```

---

## Architecture

### Project Structure

```
mine-sweeper/
├── Scenes/
│   ├── base.tscn                    Gameplay root scene (camera + GUI + ScreenManager)
│   ├── Board/
│   │   ├── square_board.tscn
│   │   ├── triangle_board.tscn
│   │   └── hexagon_board.tscn
│   ├── Cells/
│   │   ├── square_cell.tscn
│   │   ├── up_triangle_cell.tscn
│   │   ├── down_triangle_cell.tscn
│   │   ├── hexagonal_cell.tscn
│   │   └── hexagonal_cell_variant.tscn
│   ├── Menu/
│   │   ├── MainMenu.tscn             Main menu (daily challenge + board setup)
│   │   ├── SettingsMenu.tscn         Touch tuning + raw board/seed settings
│   │   ├── PauseOverlay.tscn         In-game pause overlay
│   │   ├── AccountScreen.tscn        Talo login / register / logout overlay
│   │   ├── LeaderboardScreen.tscn    Daily leaderboard overlay
│   │   ├── SegmentedButton.tscn      Segmented control widget
│   │   ├── board_gui.tscn            In-game HUD (mine counter, timer, defuse, pause)
│   │   ├── final_screen.tscn         End-of-game recap + daily leaderboard/submit
│   │   └── entry.tscn                Single leaderboard row
│   └── Tests/
│       └── test_*.tscn              One scene per test suite
├── Scripts/
│   ├── base.gd                      Main game controller
│   ├── global_state.gd              Autoload singleton (GlobalState) — session config & color schemes
│   ├── Settings.gd                  Autoload singleton (Settings) — persisted prefs & menu state
│   ├── color_scheme.gd              ColorScheme Resource definition
│   ├── Screen.gd                    Safe-area margin computation
│   ├── Board/
│   │   ├── base_board.gd            Abstract board (game logic, cell pool, incremental build)
│   │   ├── board_copy_renderer.gd   Draws the wrap-mode copies (8×8 chunked Node2Ds)
│   │   ├── square_board.gd          Square grid + Chebyshev neighbors
│   │   ├── hexagon_board.gd         Hex grid + offset-coord neighbors
│   │   └── triangle_board.gd        Triangle grid + 12-neighbor lookup
│   ├── Gameplay/
│   │   └── cell.gd                  Cell base class (CellBase)
│   ├── GUI/
│   │   ├── board_gui.gd             Mine counter, timer, pause button
│   │   ├── camera_controller.gd     Pan/zoom, optional bounds clamping, low-proc optimization
│   │   ├── screen_manager.gd        Screen push/pop stack with transitions
│   │   ├── main_menu.gd             MainMenu logic, daily challenge, account & leaderboard buttons
│   │   ├── settings_menu.gd         SettingsMenu logic (bound to Settings & GlobalState)
│   │   ├── pause_overlay.gd         Pause overlay logic
│   │   ├── final_screen.gd          End screen + Talo score submission & leaderboard
│   │   ├── account_screen.gd        Talo player auth overlay
│   │   ├── leaderboard_screen.gd    Daily leaderboard viewer
│   │   ├── entry.gd                 Leaderboard row formatter
│   │   ├── web_text_input.gd        Mobile-web text input fallback
│   │   └── Widgets/
│   │       └── segmented_button.gd  SegmentedButton widget
│   └── Tests/
│       ├── test_case.gd             Minimal test-case base class
│       ├── test_*.gd                One file per suite (see Testing)
│       └── run_tests.sh             Aggregate test runner (shell script)
└── Asset/
    ├── ColorSchemes/                ColorScheme .tres resources
    ├── Themes/                      Project Theme resource (modern.tres)
    ├── Icons/                       SVG/PNG icons
    └── Font/                        Custom fonts (Anton, OpenSans)
```

### Scene Tree

The main gameplay scene (`base.tscn`) is always loaded:

```
Base (Node)                          ← base.gd — game controller
├── Camera (Camera2D)                ← camera_controller.gd
├── ScreenManager (Control)          ← screen_manager.gd — screen stack logic
└── GUI (CanvasLayer)                ← screen space, unaffected by the camera
    ├── Screen (MarginContainer)     ← safe area margins
    │   ├── MainMenu                  ← instance of Scenes/Menu/MainMenu.tscn
    │   ├── BoardGUI                  ← hidden until game starts
    │   │   ├── DefuseButton
    │   │   ├── PauseButton
    │   │   └── ScoreTracker
    │   └── FinalScreen               ← hidden until game ends
    │       └── BackToMenu
    └── ScreensContainer (Control)    ← %ScreensContainer: MainMenu, Settings and
                                         Pause are shown here, on top of the HUD.
                                         mouse_filter = IGNORE; each screen blocks
                                         input with its own background.
```

Board scenes are instantiated *dynamically* as children of Base when a game starts, and freed on reset. `MainMenu` participates in the `ScreenManager` stack (see [UI](#ui)) even though it lives inline in `base.tscn` — `ScreenManager.show_main_menu()` treats it as the base of the navigation stack.

### Board System

```
BaseBoard (abstract)
├── SquareBoard
├── HexagonBoard
└── TriangleBoard
```

**BaseBoard** (`base_board.gd`) owns all game logic and the tile block (see [Board Topology](#board-topology-wrap-vs-classic) for wrap/classic details):
- Mine placement via Fisher-Yates shuffle — O(n) guaranteed, no retry loops
- BFS flood fill for empty cell expansion — O(n) with visited set
- Tween-based wave animations (overlapping waves allowed; all are stopped on game over / clear)
- Win/lose detection, signal emissions
- `_get_nearby_cells(cell, distance)` — abstract, returns `Dictionary` used as a Set
- `prepare(cols, rows, wrap)` + `build_step(budget_usec)` — builds the interactive tile (cells placed directly on a uniform grid), plus (wrap mode only) a `BoardCopyRenderer` that draws the 8 surrounding copies. The build can run in one go or a few milliseconds per frame; `start_game()` reuses a board already prepared for the same settings and otherwise builds it on the spot
- `recenter_if_needed(camera_offset)` — called every frame in wrap mode only

**Subclasses** only define:
- `_get_cell_type_idx(col, row)` — which cell scene variant to use at a global coordinate (hex/triangle alternate patterns)
- `_get_nearby_cells()` — topology-specific neighbor lookup, wrap-aware via `_wrap_mode`

| Board | Neighbor strategy | Distance > 1 |
|-------|------------------|---------------|
| Square | Chebyshev box (direct iteration) | Expands box range |
| Hexagon | BFS ring expansion with offset-coord neighbor table | Iterative rings |
| Triangle | BFS ring expansion with edge-adjacency (12 total with vertex-sharing) | Iterative rings |

### Board Topology: Wrap vs. Classic

The board supports two topology modes, selectable from the MainMenu or Settings and stored in `GlobalState.board_wrap` / `Settings.board_wrap`:

| | **Wrap** (default) | **Classic** |
|---|---|---|
| Tile block | 3×3 block — 1 interactive center tile + 8 drawn copies | Single tile, no copies |
| Scrolling | Infinite — camera recenters by exactly one board size when it drifts past 50% of a board dimension from center | Bounded — camera clamped to the board's rect via `CameraController.set_board_bounds()` |
| Neighbor lookup | Toroidal — coordinates wrap with `posmod()` | Hard edges — out-of-bounds neighbors are skipped |
| Board size | Rounded up to a valid wrap size (see below) | As chosen |
| Feel | Left edge connects to right edge, top to bottom (like Pac-Man) | Traditional bounded Minesweeper board |

**Why wrap mode needs even dimensions on hex/triangle boards:** hexagon neighbor offsets depend on row parity, and triangle orientation (up/down) on `(col + row)` parity. If the seam joins two rows/columns of the same parity, the neighbor relation becomes asymmetric there (a mine counts toward a cell that doesn't consider the mine its neighbor). `BaseBoard.start_game()` therefore rounds the size up via `_get_wrap_dimension_multiple()` — hexagon: even rows; triangle: even rows and columns — scaling the mine count to keep the requested density.

**How the copies are drawn:** only the center tile has real cell nodes. The 8 copies are drawn by `BoardCopyRenderer` (`Scripts/Board/board_copy_renderer.gd`): each copy is split into 8×8-cell chunks, and each chunk is a single `Node2D` whose `_draw()` paints its cells straight from the logical cells' current fill color, text and icon. A cell change (`_sync_display_to_copies()` on explore/defuse/highlight) only queues a redraw of that cell's chunk in each copy. Taps on copies are mapped back to logical cells mathematically (`_find_display_logical_cell()`), so the copies need no nodes for input either.

**Why snapping by exactly one board size is invisible:** the copies are pixel-identical to the center tile — including Control pixel snapping of the cells' labels and icons, which the renderer replicates (`_snap()`). Shifting the tile block by a full board dimension lands the camera on an identical-looking tile, so the recenter jump is imperceptible. (Checked by screenshotting a windowed run and diffing the center tile against a copy: 0 differing pixels for all three shapes. The old node-based copies drew numbers top-left instead of centered, differing on ~7.5% of pixels.)

### Cell State

Each cell scene contains:
- `Area2D` with `Polygon2D` (shape), `Label` (number), `TextureRect` (icon)
- A `CellState` enum tracking `UNKNOWN`, `DEFUSED`, or `EXPLORED`

```
CellBase
└── visual nodes (Area2D / Polygon2D / Label / TextureRect)
└── CellState enum
```

State transitions are handled directly by `CellBase.defuse()` and `CellBase.explore()`. Both methods update the enum and call `set_display()` to refresh visuals, keeping visual state in one place.

Cell exposes explicit methods instead of magic setters:
- `mark_as_mine()` — permanently marks as mine
- `increment_nearby()` — adds 1 to neighbor count (no-op if mine)
- `is_mine()`, `is_explored()`, `is_defused()` — state queries
- `set_display(bg, content, icon, text)` — visual update API for states

### Global State

`GlobalState` autoload singleton holds:
- **Game config**: `selected_board`, `board_rows`, `board_cols`, `bomb_percentage`, `board_seed` (alphanumeric string, empty = random), `board_wrap`, and difficulty presets (`Easy`, `Medium`, `Hard`)
- **UI state**: `is_defusing` flag
- **Color schemes**: `ColorScheme` resources (`soft_light`, `modern`, `modern_light`), with `selected_scheme` emitting `theme_changed` and updating the clear color

`GlobalState` holds *session* game config; `Settings` (below) persists both touch-tuning preferences and the last menu selections across launches.

### Settings & Persistence

`Settings` autoload singleton (`Scripts/Settings.gd`) is a `ConfigFile`-backed store saved to `user://settings.cfg`:

| Property / Key | Type | Notes |
|---|---|---|
| `tap_threshold` | `float` (1.0–100.0, default `15.0`) | Max finger travel (px) to count as a tap |
| `long_press_threshold_ms` | `int` (50–5000, default `400`) | Hold duration (ms) for long-press flag / neighbor highlight |
| `double_tap_window_ms` | `int` (150–2000, default `350`) | Window (ms) between taps for double-tap open |
| Menu state (`selected_board`, `board_wrap`, `board_cols`, `board_rows`, `bomb_percentage`, `board_seed`) | persisted via `save_menu_state()` | Loaded back into `GlobalState` on startup |
| `settings_version` | `int` | Migration stamp (`SETTINGS_VERSION`) |

Touch-tuning properties use custom `set()` accessors that clamp and call `_persist(key, value)`, writing to the `ConfigFile`, saving to disk, and emitting `setting_changed(key, value)`.

**Naming note:** the internal persistence helpers are named `get_setting()` and `_persist()` rather than `get()` / `_set()` — using the latter names collides with `Object`'s built-in virtual `get(StringName)` / `_set(StringName, Variant)` methods and silently breaks script compilation.

### Camera

`CameraController` supports:
- **Single-finger pan**, always active
- **Two-finger pinch-zoom** with pivot-relative scaling
- **Mouse wheel zoom** for desktop
- **Bounds clamping** — *conditional*: in wrap mode there are no bounds (the board recenters instead, see [Board Topology](#board-topology-wrap-vs-classic)); in classic mode, `set_board_bounds()` clamps offset to the board's rect (with a margin), and small boards are centered automatically.
- **Applies its own view.** Camera2D's built-in per-frame update is turned off: it re-applies the transform every frame, which Godot counts as a change and redraws the whole screen for — defeating low-processor mode (see [below](#why-build-the-next-board-while-the-menu-is-open)). `_process` applies offset/zoom only when they actually change, so code can keep assigning `offset` / `zoom` directly.

### UI

- **MainMenu** (`main_menu.gd`): owns board type / difficulty / wrap-mode selection via `SegmentedButton`, plus the Daily Challenge card (UTC date), Account button, and Leaderboard button; emits `start_requested`, `settings_requested`, `wrap_mode_changed`.
- **ScreenManager** (`screen_manager.gd`): push/pop screen stack with fade transitions (`push`, `pop`, `show_main_menu`, `show_pause`, `hide_pause`).
- **PauseOverlay** (`pause_overlay.gd`): Resume / Restart / Settings / Quit to Menu, built programmatically and shown via `ScreenManager.show_pause()`; also triggered by Android Back / <kbd>Esc</kbd> during gameplay (`base.gd._unhandled_input`).
- **SettingsMenu** (`settings_menu.gd`): scene-authored panel (`Scenes/Menu/SettingsMenu.tscn`) exposing touch-timing sliders (`Settings`) and raw rows/cols/bomb%/seed fields (`GlobalState`).
- **AccountScreen** (`account_screen.gd`) & **LeaderboardScreen** (`leaderboard_screen.gd`): scene-authored overlays backed by **Talo** (`player_auth` and `"daily"` leaderboard), opened inside `ScreensContainer` and dismissible with Back / <kbd>Esc</kbd>.
- **WebTextInput** (`web_text_input.gd`): mounts a transparent positioned HTML `<input>` overlay over `LineEdit`s on touch-only mobile web builds (`web_android` / `web_ios` or `(pointer: coarse) and (hover: none)`), opening the native mobile keyboard with password masking and autofill without any popup dialog or interference on desktop web.
- **BoardGUI**: defuse counter (`flagged/total`), live game timer, defuse toggle button, pause button.
- **Screen.gd**: safe-area margin computation for notched devices, scales relative to 480×800 base resolution.

**Layout rules that keep the UI centered *and* the board tappable:**
- Full-screen containers (`GUI/Screen`, `ScreenManager`, `BoardGUI`, `ScreensContainer`) are anchored to the full rect **and** use `mouse_filter = IGNORE`. A full-screen `STOP` control swallows every tap meant for the board; shrinking the container instead (no anchors) breaks every screen laid out inside it. Only real widgets (buttons, the score bar) and modal backgrounds (pause, settings, menu) use `STOP`.
- In screens built from code (`PauseOverlay`, `SettingsMenu`), use `set_anchors_and_offsets_preset()` after `add_child()`. Assigning `anchors_preset` on a control created in code does nothing in Godot 4, which left those screens stuck in the top-left corner.
- The camera keeps Camera2D's default centered anchor: `offset` is the center of the view, which is what `set_board_bounds()`, the pan clamp and the wrap recenter all assume.

## Design Decisions

### Why place mines after first click?
Guarantees the first tap is always safe and opens a playable area. The safe zone extends to distance 1 around the first click (`SAFE_ZONE_DISTANCE = 1`), shrinking to just the tapped cell on tiny/dense boards.

### Why Fisher-Yates instead of random retry?
The original random-rejection loop degrades as the board fills — approaching O(∞) when mines nearly equal available cells. Shuffling valid indices and picking the first N is always O(n).

### Why BFS instead of recursive flood fill?
GDScript has a call stack limit. Deep recursion on large boards can overflow. Iterative BFS with an array-as-queue is stack-safe and equally efficient.

### Why one Tween per wave instead of per-cell Timers?
Flood fill and mine reveal can touch hundreds of cells. One Tween with sequential callbacks per wave uses a single object. Per-cell Timers would create N concurrent timer nodes — wasteful and harder to cancel. Waves are tracked in `_active_tweens` and may overlap (tapping again mid-wave must not cancel the earlier wave); `explore()` is a no-op on already-revealed or flagged cells, so overlapping waves are safe.

### Why Dictionary-as-Set for neighbors?
GDScript 4 has no native Set type. Dictionary with unused values is the standard workaround — O(1) lookup, O(1) insert, deduplication by key.

### Why explicit mark_as_mine() / increment_nearby()?
The original `nearby` setter silently accumulated on assignment (`cell.nearby = 1` actually did `nearby += 1`). Code reading `cell.nearby = -1` looked like it *set* the value. Explicit methods make intent unambiguous.

### Why draw the wrap-mode copies instead of instancing them?
The copies used to be 8 full tiles of display-only Control nodes — 4 nodes per cell, ~100k nodes on a 50×50 board — and they dominated build, first-frame and teardown time. Drawing them from a few hundred chunk nodes keeps the 3×3 block (so recentering stays a simple one-board shift) at a fraction of the cost. Measured on a 50×50 wrap board (headless, desktop CPU):

| | Node copies | Drawn copies |
|---|---|---|
| `start_game()` | 1,100–1,400 ms | ~150 ms |
| First frame | ~500 ms | ~135 ms |
| `clear()` | ~640 ms | ~120 ms |
| Nodes | ~100k | ~20k |
| Frame after one cell change | — | ~2 ms (one 8×8 chunk redrawn in each copy) |

Chunking (rather than one node drawing everything) keeps a cell change cheap and lets the renderer cull off-screen chunks. Dynamically spawning/freeing tiles as the camera moves was rejected earlier for the same reason it's still unnecessary: the block is built once per game, never per frame.

### Why build the next board while the menu is open?
Even with drawn copies, a 50×50 board's 2,500 interactive cells take a few hundred ms to add to the tree, lay out and draw for the first time. While no game is running, `base.gd` builds the board for the menu's current settings in the background (`PREPARE_BUDGET_USEC` = 4 ms per frame, restarted `PREPARE_SETTLE_MSEC` after the last settings change, including the color scheme since cells take their colors when created). Start then just takes that board.

- The background board is **transparent, not hidden**: a hidden board defers layout and first draw until it's shown — the very cost being avoided (first frame ~250–300 ms vs ~7 ms).
- It is **paused** (`PROCESS_MODE_DISABLED`), and `_on_cell_pressed()` ignores taps on a paused board, so nothing can start a game on it.
- Cells are **positioned directly** rather than by a `GridContainer`: a GridContainer re-lays out every child whenever one is added, which made building in steps quadratic (frames grew to 15–20 ms near the end). All cells of a board have the same size, so the result is identical.
- The copies' chunks are revealed a few per frame (`BoardCopyRenderer.show_step()`), budgeted by a measured per-cell draw cost, because drawing all 8 copies for the first time was a single ~130 ms frame.

Measured through `base.gd` on a 50×50 wrap board (headless, desktop CPU):

| | Built on Start | Built in the background |
|---|---|---|
| Start (`_load_game()`) | ~205 ms | ~12 ms |
| First frame | ~230 ms | ~16 ms |
| Background build | — | ~1.2 s while in the menu, every frame ≤ ~11 ms |

The project also enables **low-processor mode** (`application/run/low_processor_mode`): the screen is only redrawn when something changes, so an idle menu or a board nobody is touching costs almost nothing (measured: 0 redraws per second idle, vs ~145 with a stock Camera2D and ~2,000 uncapped). Animations, input and the background build still redraw as needed.

### Why recenter the board instead of the camera?
Early attempts moved the `Camera2D.offset` directly from inside `BaseBoard.recenter_if_needed()`. This put two different systems (the generic, reusable `CameraController` and the board's own wrap logic) writing to the same property from different call sites (input events vs. `_process`), risking order-dependent bugs — e.g. a pinch-zoom recalculating `offset` in the same frame a recenter snapped it. Moving `_board_node.position` instead keeps a strict single-writer rule: `CameraController` owns `offset` (pan/zoom/touch), `BaseBoard` owns its own transform. The visual result is identical either way since the copies are pixel-identical to the center tile.

### Why is a single tile's collision polygon derived from its fill polygon at runtime?
Each cell scene originally hand-authored two separate hardcoded vertex arrays — one for the visible `Polygon2D` fill, one for the `CollisionPolygon2D` hit area — that had to be kept in sync manually. `CellBase._bind_collision_shape()` now computes the collision polygon by scaling the fill polygon outward from its centroid (`COLLISION_SCALE = 1.1`) at `_ready()`, so there's one source of truth per cell shape and no risk of the two drifting apart when a shape is tweaked.

---

## Testing

The project has no editor dependency (no GUT or other addon) — tests are plain Godot scenes with a ~50-line custom harness (`Scripts/Tests/test_case.gd`), runnable headlessly.

### Running tests

```bash
./Scripts/Tests/run_tests.sh
```

Runs `godot --headless --import` first (a stale `.godot/` class cache makes every `class_name` type unresolvable, so scenes fail to load and hang), then every `Scenes/Tests/test_*.tscn` as its own `godot --headless` process with a per-suite timeout (`SUITE_TIMEOUT`, default 60 s). Prints per-assertion `PASS`/`FAIL` lines and exits non-zero if any suite failed or timed out. Individual suites can also be run directly:

```bash
godot --headless --path . Scenes/Tests/test_board_wrapping.tscn
```

### Suites

| File | Covers |
|---|---|
| `test_account_screen.gd` | AccountScreen login/register mode toggle, password masking, styling, and close behavior |
| `test_board_prepare.gd` | Stepped background build (`prepare` / `build_step`), grid placement, `base.gd` menu pre-building and reuse |
| `test_board_wrapping.gd` | Wrap vs. classic tile coverage, toroidal neighbor symmetry, odd hex/triangle dimension rounding, and wrap neighbor deduplication |
| `test_camera_controller.gd` | Camera2D's per-frame update stays off while offset, zoom, and `reset_view()` still update the viewport |
| `test_cell_binding.gd` | Runtime-derived `CollisionPolygon2D` validity and area across all 5 cell scenes |
| `test_chord_reveal.gd` | Chord reveal when flagged neighbor count matches cell number |
| `test_defuse_double.gd` | Defuse-mode single-tap flagging and double-tap opening |
| `test_display_tap_mapping.gd` | Hit-testing taps on wrap-mode copies back to logical cells |
| `test_final_screen_input.gd` | End-screen leaderboard absorbs scroll/drag/wheel events so the board camera doesn't move behind it |
| `test_leaderboard_screen.gd` | LeaderboardScreen row rendering, error/retry states, Back dismissal, and MainMenu wiring |
| `test_long_press_defuse.gd` | Long-press toggles flag on a hidden cell |
| `test_main_menu_segments.gd` | MainMenu `SegmentedButton` visual order vs. canonical board indices and theme styling |
| `test_mine_color_sync.gd` | Exploded mine styling on logical cell and redraw propagation to wrap-mode copies |
| `test_mine_placement.gd` | Safe zone around first tap, dense-board fallback, and overlapping reveal waves |
| `test_neighbor_highlight.gd` | Holding a revealed number highlights hidden neighbors and releasing clears them |
| `test_pause_overlay.gd` | PauseOverlay resume, screen-space transform, Settings back-stack, Restart, Quit, and overlay Back dismissal |
| `test_segmented_button.gd` | `SegmentedButton` selection, signals, and styling |
| `test_settings_persistence.gd` | `Settings` version migration stamping |
| `test_ui_layout.gd` | Full-viewport layout, centering, HUD tap blocking (<10%), and centered board framing |

### Writing a new test

1. Create `Scripts/Tests/test_my_thing.gd` extending `TestCase`, override `run()`, and call `assert_true` / `assert_eq` / `assert_gt` / `assert_false`
2. Create a matching `Scenes/Tests/test_my_thing.tscn` with a `Node` root and that script attached
3. Add the scene path to `TEST_SCENES` — actually, `run_tests.sh` globs `Scenes/Tests/test_*.tscn` automatically, so no registration step is needed

`TestCase._report()` calls `get_tree().quit()` after printing results, so each test scene is a self-contained, standalone-runnable process — this is why the runner shells out per-scene rather than looping in-process (see the comment in `run_tests.sh`).

### Gotchas this caught (worth knowing before writing more tests)

- **GDScript lambdas capture value-type locals by snapshot, not by reference.** A lambda that reassigns an outer `var received_key: String` won't be visible to the caller. Use a mutable container (`Array`, `Dictionary`) instead — see `test_settings_persistence.gd`'s `_test_signal_emission()`.
- **Use `wait_wall_ms()` for anything timed with `Time.get_ticks_msec()`** (e.g. long-press). `SceneTreeTimer` counts game time, and the large first-frame delta at startup can make a 0.5 s timer fire after ~360 ms of real time.
- **`Object.get()` / `Object._set()` are reserved virtual method names.** Defining a method literally named `get` or `_set` on any `Node`/`Object` subclass with an incompatible signature breaks compilation silently in the editor and only surfaces when the script is actually loaded (e.g. as an autoload at game start).
