# CaptureAge for Mac (unofficial)

Run [CaptureAge](https://captureage.com) (CA:DE), the Age of Empires II: Definitive Edition
spectator/caster tool, on macOS.

CaptureAge only ships for Windows. This project installs it into the **same Wine bottle that
runs AoE2: DE** on your Mac, so CaptureAge can see the game exactly like on Windows. It is a macOS
port of the Linux approach from [Kjir's gist](https://gist.github.com/Kjir/dadb0a2bc1a71aa265cfdbecaf7569b8)
and [cade-linux-installer](https://github.com/aoe2ct/cade-linux-installer).

> Unofficial and provided AS IS. Not affiliated with CaptureAge, Microsoft or Valve.
> By installing CaptureAge you accept the [CaptureAge terms](https://captureage.com/terms).

## Requirements

You need AoE2: DE running in Windows Steam inside a Wine bottle on your Mac. Pick one:

| Option | Cost | How |
|---|---|---|
| **Free Setup** (built in) | Free | Apple Silicon, macOS 14+. The app downloads a [Sikarugir](https://github.com/Sikarugir-App/Sikarugir) Wine wrapper with D3DMetal, installs Windows Steam into it and opens Steam. You log in and install AoE2. About 15 GB of disk. |
| [CrossOver](https://www.codeweavers.com/crossover) | Paid (free trial) | Install Steam + AoE2 in a bottle as usual. Most polished option. |
| Existing Sikarugir/Kegworks wrapper, [Whisky](https://getwhisky.app) (no longer maintained) or Homebrew `wine-stable` | Free | Install Steam + AoE2 there; the app detects it. |

Launch AoE2 at least once before installing CaptureAge. On Apple Silicon, Wine needs Rosetta 2; Free Setup installs it for you.

## Install

1. Download `CaptureAge-for-Mac.zip` from the [Releases](../../releases) page and unzip it.
2. Move **CaptureAge for Mac.app** to your Applications folder.
3. The app is not notarized, so the first time **right-click it → Open → Open**
   (or run `xattr -dr com.apple.quarantine "/Applications/CaptureAge for Mac.app"`).
4. If no AoE2 bottle is found, the app offers **Free Setup** (see above). Follow the Terminal
   window: click through the Steam installer (keep the default folder), log in to Steam, install
   AoE2 and start it once. Then open **CaptureAge for Mac** again.
5. The app finds your AoE2 bottle and asks you to accept the CaptureAge terms.
   Click **Accept & Install**. A Terminal window shows the progress; close it when it says done.

## Use

1. Start AoE2: DE from your Wine app as usual.
2. Open **CaptureAge for Mac**. CaptureAge starts inside the same bottle.
   - Or, in-game, use **Spectate with CA** on a match/replay (reported not to work under CrossOver yet; open the app instead).
3. `aoe2de://` links (e.g. from [aoe2recs.com](https://aoe2recs.com) or the spectator dashboard)
   now open in AoE2 automatically through the app.

The first time, CaptureAge may show errors until AoE2 has been running once. Start AoE2, launch a
replay with "Spectate with CA", and later launches work normally.

## Command line (optional)

Everything the app does is in [`captureage-macos.sh`](captureage-macos.sh), which also works on its own:

```sh
./captureage-macos.sh setup             # free Wine + Windows Steam (Apple Silicon)
./captureage-macos.sh steam             # start Steam in the detected bottle
./captureage-macos.sh doctor            # show detected Wine, bottle, AoE2 and CaptureAge paths
./captureage-macos.sh install           # install CaptureAge (+ ~/.local/bin/captureage, aoe2url)
./captureage-macos.sh run               # launch CaptureAge
./captureage-macos.sh url aoe2de://123  # open a game link in AoE2
```

If you have several bottles or an unusual setup, point it at the right one:

```sh
CX_BOTTLE="Steam" ./captureage-macos.sh doctor                       # CrossOver bottle name
WINEPREFIX="$HOME/path/to/bottle" CA_WINE_FLAVOR=whisky ./captureage-macos.sh doctor
WINE=/path/to/wine WINEPREFIX=/path/to/prefix ./captureage-macos.sh doctor
```

The detected setup is saved to `~/.config/captureage-macos/env` on install; edit or delete it to change bottles.

## Troubleshooting

| Problem | Fix |
|---|---|
| "No Wine bottle with Age of Empires II was found" | Install Steam + AoE2 in a Wine app first, or set `WINEPREFIX`/`CX_BOTTLE` (see above). Run `./captureage-macos.sh doctor` to see what was detected. |
| "App is damaged / can't be opened" | Remove quarantine: `xattr -dr com.apple.quarantine "/Applications/CaptureAge for Mac.app"`. |
| CaptureAge window is blank or crash-loops | The app starts CaptureAge with `--in-process-gpu` (required under Wine). With CrossOver DXMT 0.72, CaptureAge also needs a patched DXMT: see [Trebuchet's captureage-dxmt fix](https://github.com/kyrios/TrebuchetApp/tree/main/fixes/captureage-dxmt). |
| CaptureAge doesn't see the game | It must run in the same bottle as AoE2. Check `doctor` shows the bottle that contains AoE2. |
| `aoe2de://` links don't open | Open the app once so macOS registers it, then retry. |

| Steam window is black/blank (Free Setup) | In Steam > Settings > Interface turn off GPU accelerated rendering in web views. If you can't reach the setting, see [steam-wine-webhelper-fix](https://github.com/riverbii/steam-wine-webhelper-fix). |

Logs: `~/Library/Logs/captureage-macos.log`.

## Performance (AoE2 is slow on Mac)

Since the AoE2 patch of 2 June 2026 the game is slow on Apple Silicon under CrossOver/Wine:
big selections crawl, menus lag, and there is a short freeze every 30–40 s. The game's
anti-tamper code now triggers thousands of CPU exceptions per second, which are cheap on Windows
but expensive under Rosetta + Wine ([analysis](https://www.codeweavers.com/compatibility/crossover/forum/age-of-empires-ii-definitive-edition?msg=353618)).
CaptureAge runs in the same bottle and adds its own load, so fix the game first:

- **Health bars: classic** (in-game Options). The biggest single improvement.
- **Graphics backend: D3DMetal or DXMT**, not DXVK. Free Setup uses D3DMetal. In CrossOver: bottle settings > Graphics.
- **MSync on** (CrossOver bottle settings; Free Setup turns it on). Quit Steam after changing it.
- Turn off the three in-game anti-aliasing options if the screen freezes.

[**Trebuchet**](https://trebuchetapp.com) ([source](https://github.com/kyrios/TrebuchetApp)) is a free,
open-source launcher for CrossOver 26.3 that patches the slow exception path in Rosetta/Wine
(reported 22 → 150 FPS with many units selected). It also launches CaptureAge with a patched
DXMT that CaptureAge needs under CrossOver's DXMT 0.72. The game's developer, World's Edge,
recommends against using it; offline use (replays, AI, campaigns) is the safe choice. If you use
CrossOver and CaptureAge crashes or stays white with this app, try Trebuchet's **Launch CaptureAge**.

## What it does

- Downloads the official installer from `captureage.com/api/cade/download/prod/latest-setup`.
- Sets the bottle to Windows 10 and prefers CaptureAge's bundled `d3dcompiler_47.dll`.
- Runs the CaptureAge installer inside the AoE2 bottle.
- Registers `captureage://` inside Wine so **Spectate with CA** works (registry entries from
  [TeknoHamster](https://gist.github.com/TeknoHamster/d8b2f90a1cd618074aa1e35c81e7bc4b)).
- Registers the app with macOS as the `aoe2de://` handler, which runs AoE2's `AOEURLHelper.exe`.
- Starts CaptureAge with `--in-process-gpu` (its Chromium GPU process can't draw under Wine) and
  restarts it with that flag if a CaptureAge self-update relaunches it without it.
- Free Setup only: builds `~/Applications/Sikarugir/AoE2 Steam.app` from Sikarugir's
  `Template-1.0.11` and engine `WS12WineSikarugir10.0_6` (the combination
  [known to run current Steam](https://github.com/mirpo/windows-steam-on-apple-silicon)),
  enables D3DMetal + MSync, and installs Windows Steam into it.

Uninstall: delete the app, `~/.config/captureage-macos`, `~/Library/Caches/captureage-macos`,
`~/Applications/Sikarugir/AoE2 Steam.app` (Free Setup, includes Steam and AoE2), and CaptureAge from the bottle
(`drive_c/users/*/AppData/Local/Programs/CaptureAge`).

## Building the app

On macOS:

```sh
./build-app.sh   # -> dist/CaptureAge for Mac.app and dist/CaptureAge-for-Mac.zip
```

Upload `dist/CaptureAge-for-Mac.zip` to a GitHub release. The app is an AppleScript applet
(`app/main.applescript`) that bundles `captureage-macos.sh` in `Contents/Resources`.

## License

[MIT](LICENSE)
