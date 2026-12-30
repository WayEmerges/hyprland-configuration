# app-grid — Omarchy-style app launcher (Quickshell DIY)

A standalone replica of Omarchy's app grid: a dark centered card with a
"Go..." search bar and a 7-column grid of every installed app's icon and
name, over a dimmed desktop. Ported from Omarchy's own Quickshell code
(`shell/plugins/dock/AppGrid.qml`, MIT license, omacom/omarchy) and adapted
to run on a plain Arch + Hyprland setup.

Bound to **SUPER + ALT + SPACE** — the same keybind Omarchy uses for its
apps grid.

---

## Quick start

1. Install the runtime (one time, needs your sudo password):

       sudo pacman -S --needed quickshell

   Only `quickshell` is required; pacman pulls its deps (cpptrace,
   libdwarf, qt6-* — most already present on this system).

2. Press **SUPER + ALT + SPACE**.

3. Use it:
   - **Type** to filter (fuzzy match on name, generic name and keywords)
   - **Arrow keys** move the selection (Left/Right ±1, Up/Down ±1 row)
   - **Enter** launches the selected app
   - **Esc** clears the filter; press again to close
   - **Backspace** edits the filter
   - **Click** an icon to launch; **hover** selects; click the dimmed
     area outside the card to close; touchpad wheel scrolls long lists
   - Press **SUPER + ALT + SPACE** again to toggle it closed

If quickshell is not installed yet, the keybind does nothing visible and
the wrapper prints the install hint when run from a terminal:

    ~/.local/bin/app-grid

---

## Files

| Path | Role |
|---|---|
| `~/.config/quickshell/appgrid/shell.qml` | Entry point: the fullscreen layer-shell window |
| `~/.config/quickshell/appgrid/AppGrid.qml` | The grid UI, search state, launch logic |
| `~/.config/quickshell/appgrid/AppSearch.js` | Search scoring/sorting — copied verbatim from Omarchy |
| `~/.local/bin/app-grid` | Toggle wrapper used by the keybind |
| `~/.config/hypr/hyprland.lua` | The `SUPER + ALT + SPACE` bind (after the pkg-menu lines) |

---

## How it works

### Window stack (quickshell 0.3.2 specifics)

Omarchy's original uses `OverlayWindow`, an API that does not exist in the
Arch `quickshell` 0.3.2 package. The 0.3.2 equivalent used here:

- `PanelWindow` anchored on all four sides (`exclusiveZone: 0`,
  `aboveWindows: true`, `focusable: true`, `color: "transparent"`)
- plus the `WlrLayershell` attached properties:
  `layer: WlrLayer.Overlay`, `keyboardFocus: WlrKeyboardFocus.OnDemand`,
  `namespace: "app-grid"`

This produces a fullscreen overlay surface above every window, with its
own keyboard focus, no reserved screen space.

### App list

The `DesktopEntries` singleton (built into quickshell) provides every
installed `.desktop` application. `NoDisplay` and non-application entries
are filtered out by quickshell itself. A `Connections` block on
`DesktopEntries.applications.onValuesChanged` keeps the grid live: install
or remove an app while the grid is open and it updates without closing.

### Search

`AppSearch.js` is Omarchy's scoring algorithm, copied byte-for-byte:
substring > word-boundary > prefix > subsequence ranking over each app's
name, generic name and keywords. Typed characters are appended to the
filter by the key handler; the grid re-sorts on every keystroke and keeps
the selection on the first result.

### Launching

Per-app launch chain in `AppGrid.qml:spawn()`:

- **Terminal apps** (`Terminal=true` in their `.desktop`): the app's
  command (with `%u`/`%U`-style field codes stripped) is run as
  `kitty -e <command>` — kitty matches the `terminal = "kitty"` setting
  in `hyprland.lua`. Override with `APPGRID_TERMINAL`.
- **Everything else**: `gtk-launch -- <entry-id>.desktop` (the `.desktop`
  suffix is kept for ids like `org.telegram.desktop`, exactly as Omarchy
  does), so the XDG portal/activation handles environment setup.
- If `uwsm` is on the system (it is — SDDM+uwsm session), the command is
  prefixed with `uwsm app --` so apps are session-managed. Checked at
  startup; falls back to plain `gtk-launch` without it.
- Transport: `Quickshell.execDetached({ command: [...] })` — the
  structured `ProcessContext` overload. (Verified empirically: the plain
  string overload does NOT execute anything on 0.3.2.)

The grid closes itself just before launching, so the new window appears
unobstructed.

### Icons — and the magenta checkerboard trap

`Quickshell.iconPath(name)` always returns an `image://icon/<name>` URL,
even for icons the active theme does not have — Qt then paints its
magenta/black checkerboard placeholder. The real existence check is
`Quickshell.hasThemeIcon(name)`. `iconSource()` therefore:

1. passes absolute paths / `file://` URLs through,
2. uses `iconPath` only when `hasThemeIcon` says the name resolves,
3. falls back to `application-x-executable`,
4. otherwise leaves the cell blank (never a checkerboard).

By default Qt only sees the bare `hicolor` icon theme (which on this
system holds only app-specific icons), so generic theme icons like
`system-software-update` or `preferences-desktop-theme` would not resolve
even though they exist in the installed `breeze`/`Adwaita` themes. The
wrapper therefore launches quickshell with
`QT_QPA_PLATFORMTHEME=gtk3`, which makes Qt resolve the full system icon
set (verified: all previously-missing icons resolve with it). The
environment variable is scoped to the quickshell process only — nothing
else on the desktop is affected — and an existing `QT_QPA_PLATFORMTHEME`
setting wins over the default.

### Look (palette, fonts, geometry)

- **Palette** — Omarchy's token structure (`menu.background`, `menu.text`,
  scrim, selection) with values sampled from the reference screenshot:
  card `#1e2125`, text `#cacccc`, scrim = background @ 50%, search bar =
  text @ 6%, selection = text @ 8%, subtle card border = text @ 10%.
  (Stock Omarchy defaults are background `#101315` / foreground
  `#cacccc`; the screenshot's theme runs slightly lighter.) All six
  colors are the first property block in `AppGrid.qml` — edit those lines
  to retheme the whole grid.
- **Font** — DejaVu Sans Mono, the family `fc-match monospace` resolves
  to on this system (the same runtime-resolution approach Omarchy uses).
  Override with `APPGRID_FONT`.
- **Geometry** — Omarchy's constants verbatim: 56 px icons, 123 px cells,
  7 columns max, 4 visible rows, card radius 6 (Omarchy's shipped
  `rounding = 6`), header 36 px, 40 px screen margin, fade in 150 ms /
  out 100 ms (OutCubic). Long app names wrap to two lines and elide —
  same as the original.
- One deliberate deviation: the original reserves a line under the
  focused app's name for version info (via Omarchy's
  `omarchy-launch-versions`, not available here), so that term is dropped
  from the cell height.

---

## Verification performed (2026-12-24)

- Config loads and renders on the live Hyprland session (tested with the
  quickshell 0.3.2-1 package extracted locally, before system install).
- Screenshot-verified: 7-column grid, "Go..." placeholder, scrim dimming,
  selection highlight on first cell, all app icons resolving (including
  the five that needed the icon-theme fix), no visual glitches.
- `SUPER + ALT + SPACE` bind registered in `hyprctl binds` (modmask
  72 = SUPER+ALT, key SPACE); `hyprland.lua` passes `luac -p`.
- Launch transport verified end-to-end earlier in the session
  (`execDetached` ProcessContext creates the process; the string
  overload does not).

---

## Troubleshooting

- **Keybind does nothing**: quickshell is not installed yet —
  `sudo pacman -S --needed quickshell`. Check the bind:
  `hyprctl binds | grep -A6 'key: SPACE'`.
- **Blank icon in a cell**: that app's icon name resolves to nothing in
  the active icon theme. Cosmetic only; the name still shows. Installing
  or activating a fuller icon theme system-wide fixes it.
- **"Qt 6.12.0 but system has 6.12.1" warning** in the quickshell log:
  benign package-rebuild notice, not a failure.
- **Stuck instance**: `pkill -f 'quickshell.*appgrid'` (or press Esc).
- **Run it manually**: `quickshell -c appgrid` (add `-d` to daemonize,
  `-n` to refuse a second instance). Logs:
  `/run/user/1000/quickshell/by-id/*/log.qslog`.
- **Test runtime left over**: `~/qs-prefix` holds the quickshell 0.3.2
  package extracted locally (used for testing before the system install).
  Once `sudo pacman -S quickshell` is done and the grid works, it can be
  removed: `rm -rf ~/qs-prefix`.

---

## Uninstall

1. Remove the bind line from `~/.config/hypr/hyprland.lua` (the
   `SUPER + ALT + SPACE` / `app-grid` pair, marked with a comment).
2. `rm -rf ~/.config/quickshell/appgrid ~/.local/bin/app-grid`
3. `pkill -f 'quickshell.*appgrid'`
4. Optionally `sudo pacman -Rns quickshell` (check nothing else needs it
   first — pacman will tell you).