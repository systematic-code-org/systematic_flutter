# qtpi_ui — Shared Design System + Native Storybook

**Date:** 2026-06-20
**Status:** Project 1 shipped; Project 2 design aligned 2026-06-20 (ready to plan)
**Repos touched:** `qtpi_ui` (new), `episutra`, `quanitya`

---

## 1. Why this exists

Two Flutter apps already share a design system — but by *copy-paste-and-rename*, not by dependency:

- **quanitya** (`/Users/aicoder/Documents/openops/project/quanitya/public/quanitya_flutter`) — paused, beta-ready.
- **episutra** (`/Users/aicoder/Documents/episutra/app/episutra_flutter`) — active, UI not locked.

An audit of both `lib/design_system/` folders found **identical token + theme + structure code**, differing only by a `Quanitya`/`Episutra` class-name prefix. That is drift waiting to happen: a `UiScaler` fix in one app never reaches the other.

This project does two things, planned together but **implemented as two separate efforts**:

1. **`qtpi_ui` extraction** — pull the shared "bones" into one local package both apps depend on. Stops the drift.
2. **Storybook Engine** — a native-Flutter design tool (component catalog + live palette editor) built on the clean package.

**Timing rationale:** the extraction touches both apps' foundations. That is cheap now (quanitya paused, episutra unlocked) and expensive later (mid-beta). This is the window.

---

## 2. The shared / per-app boundary (evidence-based)

The split is not a guess — it is what already happened organically between the two apps.

| Layer | Lives in | Reusable? | Examples |
|---|---|---|---|
| **Token mechanism** | `qtpi_ui` | byte-identical today | `UiScaler` (393dp baseline, 0.85–1.15× clamp), `AppSizes` (8dp base), `VSpace`/`HSpace`, `AppPadding` |
| **Theme mechanism** | `qtpi_ui` | identical architecture | `ThemeService extends ChangeNotifier`, `AppColorPalette` wrapper, semantic-getter extension |
| **Structure primitives** | `qtpi_ui` | identical logic, renamed | `DsColumn` / `DsRow` / `DsGroup` (was `Episutra*` / `Quanitya*`) |
| **Storybook Engine** | `qtpi_ui` | 100% app-agnostic | sidebar / stage / tools, palette editor, contrast calc |
| — | — | — | — |
| **Palette *values* + fonts** | each app | brand identity — diverges | episutra navy `#0B152C` + cyan `#00C3FF`, Noto Mono; quanitya teal `#006280` + cream, Atkinson+Noto |
| **Signature widgets** | each app | each app's aesthetic | episutra: `GlowTap`, `MembraneSurface`, `AdaptableSplit`; quanitya: `zen_paper_background`, `notebook_fold`, `post_it_toast` |
| **Stories** | each app | travel with widgets | catalog entries describing each app's widgets |

**Rule of thumb:** the package owns the *machine* (how theming/spacing/scaling work); each app owns the *skin* (which colors, which fonts, which signature widgets).

---

## 3. Project 1 — `qtpi_ui` extraction

### 3.1 Home & consumption

- New repo at `/Users/aicoder/Documents/qtpi_ui` — **local git is sufficient**. Both apps consume it via a path dependency:
  ```yaml
  # episutra & quanitya pubspec.yaml
  dependencies:
    qtpi_ui:
      path: ../../../qtpi_ui   # relative path resolved per app
  ```
- A GitHub remote can be added later with zero code change.

### 3.2 What moves into the package

From each app's `lib/design_system/`:

- `primitives/`: `ui_scaler.dart`, `app_sizes.dart`, `app_spacings.dart`
- `theme/`: `theme_service.dart`, `app_theme.dart` builder, the `AppColorPalette` wrapper + semantic-getter extension
- `structures/`: `column.dart`, `row.dart`, `group.dart` → `DsColumn` / `DsRow` / `DsGroup`

Package exposes a single barrel: `package:qtpi_ui/qtpi_ui.dart`.

### 3.3 What stays per-app (does NOT move)

- **Palette values + fonts** — `episutra_palette.dart` (the `colors:{}` map), `episutra_fonts.dart`. Each app keeps its own.
- **Signature widgets** — everything in `widgets/` that encodes the app's look (`glow_tap.dart`, `membrane_surface.dart`, etc.).
- **Zen-grid / app-specific primitives** — `zen_grid_*`, `zen_grid_constants.dart` stay where used.

### 3.4 The "no rename" strategy — `typedef` aliases

Renaming every `EpisutraColumn(...)` call site is unnecessary churn. Dart class typedefs alias the shared class under each app's existing name:

```dart
// qtpi_ui:                class DsColumn extends StatelessWidget { ... }
// episutra aliases file:  typedef EpisutraColumn = DsColumn;
// quanitya aliases file:  typedef QuanityaColumn = DsColumn;
```

Every existing call site keeps compiling unchanged and constructs the shared `DsColumn`. Each app holds one small `lib/design_system/qtpi_aliases.dart`.

**Tokens need no aliasing at all** — `UiScaler`, `AppSizes`, `VSpace`, `AppPadding` are already neutral names; only their *import path* changes (one barrel import per file). `context.colors.primaryColor` is likewise untouched — the semantic-getter extension re-homes to the package, call sites don't move.

Net per-app churn: move files out → add barrel import → add one aliases file → fix import lines. **Mechanical, no logic edits, fully reviewable.**

### 3.5 Per-app palette injection

The package provides the *mechanism*; each app supplies its *values* at bootstrap:

```dart
// qtpi_ui: ThemeService holds a light + dark base palette and a color override
// map (override map is empty in normal app runs; the Storybook populates it for
// live editing). Dark mode is already a first-class concept here.
class ThemeService extends ChangeNotifier {
  ThemeService({required IColorPalette lightPalette, IColorPalette? darkPalette});
  final Map<String, Color> _overrides = {};        // empty in production
  bool _isDarkMode = false;                         // dark/light lives here, not in ThemeData
  IColorPalette get currentPalette => /* (dark?dark:light).colors + overrides */;
  void setOverride(String key, Color value);        // live palette editing
  void clearOverrides();
  void setDarkMode(bool isDark); void toggleDarkMode();
}

// Each app is a thin @singleton subclass supplying its own values:
//   class ThemeService extends qtpi.ThemeService {
//     ThemeService() : super(lightPalette: EpisutraPalette.primary,
//                            darkPalette: EpisutraPalette.dark);
//   }
//   getIt.registerSingleton<ThemeService>(ThemeService());
```

This override-map + dark-mode hook is what makes Project 2's live palette editing
free — **both are already built and shipped in Project 1.** (Note: episutra is
currently *dark-only* — its light and dark palettes are the same object — so the
dark toggle is inert there today; quanitya has a real dark palette via
`symmetricPalette`.)

### 3.6 Migration order (both apps, while quanitya is paused)

1. Scaffold `qtpi_ui` Flutter **package** (`flutter create --template=package`), move the bones in, expose barrel.
2. Migrate **episutra** first (active app, faster feedback): add path dep, aliases file, fix imports, delete moved files, `flutter analyze` + run.
3. Migrate **quanitya**: same steps. Verify it still builds/runs in its paused state.
4. Commit each repo independently.

### 3.7 Dependencies & version reconciliation (own-libs)

Both apps depend on several libs the author owns (`github.com/systematic-code-org/`). The
extraction only intersects **one** of them, but it forces a reconciliation.

**`qtpi_ui` runtime dependencies are deliberately minimal: `flutter` + `flutter_color_palette` only.**
Nothing else from the apps moves with the bones.

- **`flutter_color_palette` (required).** The `ThemeService` / `AppColorPalette` bone is built on
  it, so `qtpi_ui` must depend on it. The apps currently disagree:
  - episutra: `git@github.com:…/flutter_color_palette.git`, **no ref** (floats HEAD), SSH.
  - quanitya: `https://github.com/…/flutter_color_palette.git`, ref `e8755f5…`, HTTPS.

  Once `qtpi_ui` is in both trees, each app resolves *two* references to this package (its own +
  `qtpi_ui`'s). pub treats differing **URL or ref** as conflicting git sources, so all three must
  agree. **Good news (verified 2026-06-20):** both apps already resolve to the *same* commit
  `e8755f5993cb66c6dfd4696df87bf6ef64229756`, which is also the repo's current HEAD — they differ
  only in transport (episutra SSH, quanitya HTTPS) and the fact that episutra doesn't pin it.
  **Plan step:** pin `qtpi_ui` to HTTPS + `e8755f5`; episutra switches SSH→HTTPS and adds the
  explicit `ref`; quanitya is already canonical (no change). No version bump, no API risk.

**`qtpi_ui` must NOT depend on (would import version skew):**

- **`injectable` / `get_it`** — episutra is on injectable **v3**, quanitya on **v2** (major
  conflict). So `qtpi_ui` stays annotation-free: `ThemeService` drops `@singleton`; each app
  registers it manually (`getIt.registerSingleton(ThemeService(palette))`, per §3.5). The token
  classes are static — no DI involved.
- **`cubit_ui_flow`** — different refs *and* transports between apps. Its only `design_system/`
  dependent is `UiFlowListener`, which **stays per-app** (it is app/framework glue, not a visual
  bone). The bones don't need it.

**Not bones (stay per-app, no action):** `l10n_key_resolver` (codegen), `flutter_colorable`.

**`flutter_adaptable_group` — author-owned, decision pending.** A clean flutter-only package
(`/Users/aicoder/Documents/my-libs/flutter_adaptable_group`, no external deps) providing declarative
adaptive **row/col/grid** groups + a responsive-spacing module. It conceptually overlaps the
structure-primitive bone (`DsColumn`/`DsRow`/`DsGroup`) and the spacing tokens. quanitya depends on
it; episutra does not. Because it is flutter-only there is **no skew risk** if `qtpi_ui` adopts it —
but its API differs from episutra's `EpisutraColumn`/`Row`, so routing episutra through it is an
**API migration, not a typedef alias**, and would break the zero-churn property. **Decision (this
pass): keep separate** — `qtpi_ui` owns the simple `DsColumn`/`DsRow`/`DsGroup` extracted from the
apps' identical code; `flutter_adaptable_group` stays quanitya's orthogonal dependency. Flagged as a
**candidate canonical layout home** for a later, deliberate convergence pass (see §5).

### 3.8 Risks

- **Two-repo + new-repo blast radius.** Plan touches three repos; quanitya has its own git history. Named explicitly so it's not a surprise.
- **`flutter_color_palette` reconciliation** (see §3.7) — the main coupling risk. Mitigated by anchoring on quanitya's tested ref and verifying episutra builds on it before locking.
- **Const constructors / default params** that reference moved tokens — verify const-ness survives the move (typedef preserves it; spot-check `AppPadding` defaults).

---

## 4. Project 2 — Storybook Engine

Built **after** Project 1, on the clean package. The **engine** is app-agnostic and
lives in `qtpi_ui`; each app contributes its own story set. v1 is a **visual catalog**:
see every widget, every token, every state; edit colors live; preview at different
device sizes.

### 4.0 Delivery model — standalone web apps, no mounted route

The engine ships as a library in `qtpi_ui`. It is **hosted** as a standalone Flutter
**web** app (resizable browser canvas — the natural home for a design tool; macOS
desktop is the fallback for the few platform-coupled widgets). Two hosts, because of
the dependency direction — **`qtpi_ui` must never import an app** (the apps depend on
`qtpi_ui`; importing back is a pub-rejected cycle):

| Story set | Hosted by | Sees |
|---|---|---|
| Tokens + `DsColumn/Row/Group` structures | `qtpi_ui`'s own `example/` app | engine + `qtpi_ui` only |
| episutra signature widgets | a **thin storybook entrypoint in the episutra repo** | engine (imported) + episutra's widgets |

The episutra entrypoint is a small dev app that imports the shared engine plus
episutra's story list, and registers whatever those widgets need (a `ThemeService`
+ light mocks for any DI-backed widget). The *tool* is shared and lives here; an
app's *widget stories* are hosted from that app.

**The mounted `/storybook` dev route is cut from v1.** The standalone catalog covers
the stated goal (see widgets / colors / states). A mounted route only earns its keep
for on-device platform rendering or deeply DI-entangled widgets — neither is a v1
need. Left as a one-line "possible later" (see §5).

### 4.1 Interface-driven core (never imports an app)

```dart
class Story { final String category, name; final WidgetBuilder builder; }

// Thin adapter the engine owns. Color + dark are backed 1:1 by the EXISTING
// qtpi_ui ThemeService (built in Project 1); only `scale` needs new plumbing
// in UiScaler (see §4.4).
abstract interface class ThemeController {
  Map<String, Color> get tokens;                 // -> ThemeService.currentPalette.colors
  void setToken(String key, Color value);        // -> ThemeService.setOverride
  void reset();                                  // -> ThemeService.clearOverrides
  bool get isDark; set isDark(bool v);           // -> ThemeService isDarkMode / setDarkMode
  String? get devicePreset; set devicePreset(String? v);  // drives UiScaler via ScreenMetrics
}
```

The Engine renders a `List<Story>` against a `ThemeController`. It knows nothing about
`GlowTap` or `EpisutraPalette`.

### 4.2 Layout

- **Left sidebar** — categories → stories (Tokens / Widgets / Structures).
- **Center stage** — selected story rendered live inside a **device frame** (see §4.4),
  on the real background, through the real `UiScaler`. Widgets shown in a **states grid**
  (default · focused · disabled · error · loading where relevant).
- **Right tools panel** — global controls (below).

**The chrome (sidebar / tools / device frame) is built in plain Flutter — it does NOT
use `UiScaler`.** This is what lets a device preset rescale *only the stage*, not the
tool itself, while keeping every app call site (`UiScaler.instance.px(...)`) unchanged.

### 4.3 Token galleries (the "Tokens" category)

- **Colors** — every semantic token as a labeled swatch.
- **Typography** — each named text style (`displayLarge`…`labelSmall`) as a **specimen**
  with one shared sample sentence, to compare weight/size. **Browse-only:** fonts and
  sizes are changed in code (e.g. ask the agent to edit the palette/fonts file) and
  hot-reloaded — the specimens (and every widget) redraw instantly. No live font
  controls; colors are the only live-edited tokens (see §4.4). Rationale: colors are
  tweaked constantly and benefit from drag-to-re-theme; fonts are set once and rarely
  revisited, so a code-edit + hot-reload loop is tight enough and needs zero new
  mechanism.
- **Spacing / radii / icon sizes** — visual rulers/blocks.

### 4.4 Global tools (right panel)

1. **Full palette editor** — one picker per palette token, bound to the `ThemeService`
   override map. Edit any token → whole stage re-themes live. Already-built hook.
2. **Contrast calculator** — pick two tokens → WCAG ratio + AA/AAA pass-fail badge.
3. **Copy palette as Dart** — serialize the current (edited) palette back into source.
   It iterates `currentPalette.colors`, so it is app-agnostic across both apps' key
   sets — but it must emit the full **`AppColorPalette(colors:{ 'k': const Color(0x…) },
   name: '…')` wrapper**, not a bare map (both episutra and quanitya palette files use
   this identical shape — verified 2026-06-20). *Caveat:* the source files carry
   hand-written `// comments` per color; the serializer cannot reproduce those, so
   round-trip output is comment-less. Closes the human/agent tweak → code loop.
4. **Dark toggle** — flips `ThemeService` dark mode (meaningful for quanitya; inert for
   the currently dark-only episutra).
5. **Device-preview presets** (replaces the old "scale slider") — a selector of target
   widths (`iPhone SE 375 · iPhone 16 393 · Pro Max 430 · iPad 820 · Desktop 1200`) that
   frames the stage at that width *and* drives `UiScaler` to the matching factor, so you
   see a widget as it renders on a phone vs. an iPad. Mechanism below.

#### 4.4.1 The `ScreenMetrics` seam (how device presets work)

`UiScaler` derives its factor (`(width/393).clamp(0.85, 1.15)`) from the screen width it
reads **once** at `init()` — today straight from `MediaQuery`. Mocking `MediaQuery` alone
is insufficient: `UiScaler` caches the factor, so token-sized widgets wouldn't follow the
mock. The fix is a small seam:

```dart
abstract interface class ScreenMetrics { double get width; }
// production:  UiScaler reads MediaQueryMetrics(context)   — behavior unchanged
// storybook:   UiScaler reads StorybookMetrics(width: 820) — driven by the preset selector
```

Picking a preset sets the mock's width and re-derives the factor; the stage (and only the
stage — the chrome is plain Flutter, §4.2) redraws at that device size.

**Honest boundary:** `UiScaler.instance` is a single process-global. In the standalone
host (the storybook *is* the whole app) that's harmless — the only `UiScaler` reader is
the stage. This global nature is exactly why the mounted `/storybook` route was cut
(§4.0): there it would flip the live host app's scaling. Fully isolating per-subtree
scalers would force `context`-based scaling at every call site — the churn Project 1
deliberately avoided — so it stays out of scope.

### 4.5 What's reused vs. new

- **Reused, already shipped (Project 1):** the color override map, `setOverride` /
  `clearOverrides`, dark mode on `ThemeService`, `UiScaler`, the `Ds*` structures.
- **New in Project 2:** the engine (Story registry, sidebar/stage/tools, states grid),
  the `ScreenMetrics` seam + a `setSimulatedWidth`-style hook on `UiScaler`, the contrast
  calculator, the "Copy as Dart" serializer, `qtpi_ui`'s own story set + `example/` web
  host, and (in the episutra repo) episutra's story set + a thin storybook entrypoint.

---

## 5. Explicitly out of scope (YAGNI)

Deferred; the Story registry / seams leave room but we build none of it now:

- **Mounted `/storybook` dev route inside a live app** — possible later for on-device
  platform rendering or DI-entangled widgets; the standalone web catalog covers v1.
- **Live font / size editing** — fonts and sizes change in code + hot-reload (§4.3); no
  runtime typography controls.
- **Per-subtree isolated scalers** — would require `context`-based scaling at every call
  site; the single global `UiScaler` + standalone host is sufficient.
- Drag-and-drop canvas / screen composition (the full Figma/Claude-Design replacement).
- Theme persistence / export beyond "copy as Dart".
- quanitya's story set, and migrating either app's *signature* widgets / rebranding.

---

## 6. Build order

1. **Project 1 — `qtpi_ui` extraction** ✅ *shipped.* Both apps on one package; tokens,
   theme (incl. override map + dark mode), and `Ds*` structures extracted with tests.
2. **Project 2 — Storybook Engine** (next, on the clean package). Scope this pass:
   engine + `qtpi_ui` story set + `example/` web host (here), and episutra's story set +
   thin storybook entrypoint (in the episutra repo). quanitya's stories deferred.

Each project gets its own implementation plan and its own build cycle.
