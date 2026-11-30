# Firefox setup

A complete, reproducible copy of the Firefox setup used on this machine:

- **FoxOne** one-line Safari-style theme (`userChrome.css`, `userContent.css`)
- **fx-autoconfig** loader in the profile (`chrome/utils/`)
- **Userscripts** (`chrome/JS/`): scroll/glass toolbar, pinned-extension pill,
  and the one-time move of Bitwarden / Multi-Account Containers into the
  extensions panel
- **`user.js`** pref that enables profile `chrome/` stylesheets
- **Program-side autoconfig** files for Firefox's install directory
- **Bonjourr preset** (`bonjourr-config.json`) with the quick-links / search
  styling used here

The URL bar keeps FoxOne's normal open/suggestion layout. The earlier
experimental result-list restyle is intentionally not part of this package.

## Requirements

- A native Firefox install (tested with Firefox 161 on Linux).
- `sudo` for the program-side files, unless Firefox is installed somewhere
  writable by your user.
- **Not supported:** Snap and Flatpak Firefox. Their program directories are
  read-only or isolated, so the autoconfig files cannot be installed normally.

## Automatic install

From this directory:

```bash
./setup.sh
```

The script:

1. Finds the Firefox install directory and the default profile from
   `profiles.ini`.
2. Backs up any different file it is about to replace, using a
   `.bak-YYYYMMDD-HHMMSS` suffix.
3. Installs `program/config.js` and `program/defaults/pref/config-prefs.js`
   into the Firefox install directory (with `sudo` if needed).
4. Installs `profile/chrome/` and `profile/user.js` into the profile.
5. Prints the Bonjourr import path and the restart steps. The Bonjourr add-on
   itself is installed separately from AMO.

Useful options:

```bash
./setup.sh --profile ~/.config/mozilla/firefox/xxxxxxxx.default-release
./setup.sh --firefox /usr/lib/firefox
./setup.sh --help
```

Environment overrides: `FIREFOX_PROFILE_DIR`, `FIREFOX_BIN`,
`FIREFOX_PROGRAM_DIR`.

After it finishes, **quit Firefox completely and start it again**. Then import
the Bonjourr preset as described below.

## Manual install

Use this if the script cannot find Firefox, if you want to inspect each step, or
if you keep Firefox somewhere unusual.

### 1. Quit Firefox

Make sure no Firefox process is running:

```bash
pkill -x firefox || true
pkill -x firefox-bin || true
```

### 2. Find the Firefox install directory

On most distributions the real binary is under `/usr/lib/firefox`,
`/usr/lib64/firefox`, or `/opt/firefox`:

```bash
readlink -f "$(command -v firefox)"
ls /usr/lib/firefox/application.ini /usr/lib64/firefox/application.ini 2>/dev/null
```

If `readlink` prints something like `/usr/bin/firefox` but that is a small shell
wrapper, follow its `exec` line:

```bash
grep exec "$(readlink -f "$(command -v firefox)")"
```

The directory containing `application.ini` is the install directory. In the
commands below, set it explicitly:

```bash
FIREFOX_DIR=/usr/lib/firefox   # change if yours is elsewhere
```

### 3. Install the program-side autoconfig files

```bash
sudo install -Dm644 program/config.js "$FIREFOX_DIR/config.js"
sudo install -Dm644 program/defaults/pref/config-prefs.js \
  "$FIREFOX_DIR/defaults/pref/config-prefs.js"
```

These files do two things:

- `config-prefs.js` tells Firefox to load `config.js` and disables the
  autoconfig sandbox (required for profile userscripts).
- `config.js` registers `chrome/utils/chrome.manifest` from the profile and
  starts `boot.sys.mjs`, which loads the `.uc.js` files.

This is why Firefox prints the usual "Nightly/Developer Edition" style warning
about custom configuration on startup. It can be dismissed.

### 4. Find the profile directory

Open `about:profiles` in Firefox, or read `profiles.ini`:

```bash
cat ~/.config/mozilla/firefox/profiles.ini 2>/dev/null ||
  cat ~/.mozilla/firefox/profiles.ini
```

Use the **Root Directory** of the profile you actually use (the one containing
`prefs.js`). Example:

```bash
PROFILE="$HOME/.config/mozilla/firefox/nwucrc1e.default-release"
```

### 5. Install the profile files

Back up an existing `chrome/` folder first if you have one:

```bash
[ -d "$PROFILE/chrome" ] &&
  cp -a "$PROFILE/chrome" "$PROFILE/chrome.bak-$(date +%Y%m%d-%H%M%S)"
```

Then copy this package's profile tree:

```bash
mkdir -p "$PROFILE/chrome/JS" "$PROFILE/chrome/utils" \
  "$PROFILE/chrome/CSS" "$PROFILE/chrome/resources"
cp -a profile/chrome/userChrome.css profile/chrome/userContent.css \
  "$PROFILE/chrome/"
cp -a profile/chrome/JS/. "$PROFILE/chrome/JS/"
cp -a profile/chrome/utils/. "$PROFILE/chrome/utils/"
```

Enable profile stylesheets in `user.js`. If you do not have a `user.js` yet:

```bash
cp profile/user.js "$PROFILE/user.js"
```

If you already have one, append the pref instead of replacing the file:

```bash
printf '\n' >> "$PROFILE/user.js"
cat profile/user.js >> "$PROFILE/user.js"
```

Equivalent line, if you prefer to add it by hand:

```js
user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);
```

If your `user.js` already contains that pref, skip this step.

### 6. Restart and clear the startup cache

1. Start Firefox.
2. If the theme or userscripts do not load, open `about:support`.
3. Click **Clear startup cache** and restart Firefox again.

### 7. Install and import Bonjourr

1. Install **Bonjourr** from <https://addons.mozilla.org/firefox/addon/bonjourr/>.
2. Open a new tab and open Bonjourr's settings.
3. Scroll to **Settings management**.
4. Click **Import** and choose `bonjourr-config.json` from this folder.
5. Apply the imported settings.

The preset includes the search bar and quick-link CSS, the wallpaper settings,
and the hidden greeting / link-group choices used here. The light toolbar on the
Bonjourr page is expected: the wallpaper tint and Adaptive Tab Bar Colour feed
the toolbar colour.

### 8. Optional: pinned extension pill

- The first run moves **Bitwarden** and **Firefox Multi-Account Containers**
  into the extensions panel. This is one-time; pinning them again later is not
  undone on restart.
- Extensions pinned directly to the toolbar join the puzzle + hamburger capsule
  on the right. Tabs reserve space for them automatically.
- Enter toolbar customize mode to see the native flow; leaving it restores the
  pill layout.

## What gets installed

| Package path | Destination |
|---|---|
| `program/config.js` | `<firefox install>/config.js` |
| `program/defaults/pref/config-prefs.js` | `<firefox install>/defaults/pref/config-prefs.js` |
| `profile/chrome/userChrome.css` | `<profile>/chrome/userChrome.css` |
| `profile/chrome/userContent.css` | `<profile>/chrome/userContent.css` |
| `profile/chrome/JS/*.uc.js` | `<profile>/chrome/JS/` |
| `profile/chrome/utils/*` | `<profile>/chrome/utils/` |
| `profile/user.js` | `<profile>/user.js` (merged if it already exists) |
| `bonjourr-config.json` | imported manually through Bonjourr |

## Verify it worked

- Firefox starts with the dark one-line toolbar and centered URL bar.
- Scrolling a page switches the toolbar to the glass state.
- On the Bonjourr new tab, the toolbar takes the colour of the wallpaper's top
  edge.
- `about:support` → **Clear startup cache** is available if scripts do not
  appear after a restart.
- The Browser Console should show `[uc] userChrome.js loaded` after startup.

## Troubleshooting

**Custom configuration warning on every start**
That is the autoconfig loader. It is expected. Remove the two program files
above if you do not want the theme anymore.

**Theme loads but userscripts do not**
Check that `chrome/utils/chrome.manifest` exists in the profile, that the
program-side `config.js` points at the profile's `chrome/utils/`, and clear the
startup cache in `about:support`.

**Wrong profile**
`profiles.ini` can list more than one profile. Pass the one containing your
bookmarks/settings with `./setup.sh --profile PATH`.

**Firefox update removed the program files**
Package updates may replace the Firefox install directory. Re-run `./setup.sh`
after a major Firefox update.

**Flatpak or Snap**
Use a native Firefox build for this setup. For Flatpak, copy the two program
files into the sandbox's Firefox install path and make the profile's `chrome/`
folder available inside the sandbox; Snap is effectively not supported.

## Uninstall

Remove the program-side autoconfig files:

```bash
sudo rm /usr/lib/firefox/config.js \
  /usr/lib/firefox/defaults/pref/config-prefs.js
```

Then remove the profile files:

```bash
rm -rf "$PROFILE/chrome"
rm -f "$PROFILE/user.js"   # or remove only the stylesheet pref
```

The theme also relies on the `toolkit.legacyUserProfileCustomizations.stylesheets`
pref; leaving it enabled without a `chrome/` folder is harmless.

## Credits

- [FoxOne](https://github.com/Firnschnee/FoxOne) — one-line
  Firefox theme, based on [Cascade](https://github.com/andreasgrafen/cascade).
  FoxOne is MIT-licensed; the repository copy is at
  [../../licenses/MIT.txt](../../licenses/MIT.txt).
- [fx-autoconfig](https://github.com/MrOtherGuy/fx-autoconfig) — profile
  userscript loader.
- [Bonjourr](https://bonjourr.fr/) — new tab page.
