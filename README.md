![XM6 Bar — Sony WH-1000XM6 controls for the Mac menu bar](docs/media/xm6-bar.png)

[Install](#install) · [Watch the 26-second demo](#demo) · [Why I built it](#why-i-built-it) · [Ask your agent](#ask-your-agent) · [Uninstall](#uninstall)

**XM6 Bar** lets you switch noise cancellation, hear ten-band EQ changes as you drag and check your battery without reaching for your phone. If music keeps playing when you take your headphones off, open the [wear log](#why-i-built-it) to see what the sensor reported.

Free and open source for Intel and Apple silicon Macs running macOS 13 or later. Uses native Liquid Glass on macOS 26 and later.

## Install

With Homebrew, run

```sh
brew install --cask umrndem/tap/xm6bar
```

The [Homebrew tap](https://github.com/umrndem/homebrew-tap) builds the app locally from verified source. You’ll need Xcode or Apple’s Command Line Tools. If needed, run `xcode-select --install` first. The initial build can take a few minutes.

### Direct download

Homebrew builds locally. The prebuilt app is ad hoc signed and lacks Apple notarization, so Gatekeeper may block it. If that happens, use the Homebrew build and leave macOS security settings enabled.

Without developer tools, paste this block into Terminal. It checks the versioned installer before running it. The installer verifies the ZIP before extraction.

```sh
(
  set -e
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  cd "$tmp"
  curl -q -fsSL --proto '=https' --proto-redir '=https' https://github.com/umrndem/XM6Bar/releases/download/v2.6/get.sh -o get.sh
  echo 'ae591eba2aec7515b2ce9cd7e57c91da83a33d22fab9f10622ed2234ab84df44  get.sh' | shasum -a 256 -c -
  /bin/zsh -f get.sh
)
```

[Inspect the installer](package.sh) · [Download the ZIP](https://github.com/umrndem/XM6Bar/releases/download/v2.6/XM6Bar.zip)

### Ask your agent

Copy this into a coding assistant with Terminal access on your Mac.

```text
Install XM6 Bar from https://github.com/umrndem/XM6Bar using its AGENTS.md. Prefer Homebrew if available. Verify login startup and the wear reading if my headphones are connected. Leave headphone settings unchanged and tell me how to uninstall.
```

### First connection

Pair the headphones in **System Settings → Bluetooth** and allow XM6 Bar to use Bluetooth when prompted. You can close Terminal. The app starts at login, appears when the headphones connect and hides when they disconnect.

**Renamed your headphones?** XM6 Bar recognizes the Bluetooth product ID even with a custom name. If macOS has no product ID cached, it falls back to the names `WH-1000XM6` or `XM6`. Reopen XM6 Bar for connection help. If access is denied, enable XM6 Bar in **System Settings → Privacy & Security → Bluetooth**.

Both methods install into `~/Applications` without sudo. Setup retrieves [six Sony photos](ASSETS.md) automatically, using a headphones symbol for any missing or unverified image. The app works offline. The Terminal viewer reads only the current wear or connection state.

**Headphone color** is automatic. Black is the default photo until a recognized [finish code](ASSETS.md#how-automatic-selection-works) arrives. Choose **Settings → Headphone Photo** to override it.

## Demo

<p align="center">
  <a href="docs/media/controls.png"><img src="docs/media/controls.png" width="32%" alt="XM6 Bar in dark mode showing wear, battery, noise cancellation and sound controls"></a>
  <a href="docs/media/ambient.png"><img src="docs/media/ambient.png" width="32%" alt="Ambient level 16 of 20 and Focus on Voice enabled"></a>
  <a href="docs/media/equalizer.png"><img src="docs/media/equalizer.png" width="32%" alt="Ten-band EQ preview with Jazz playing and Heavy as the original preset"></a>
</p>

<details>
<summary>Play the silent demo here · 26 seconds</summary>

![XM6 Bar switches between light and dark Liquid Glass, shows the Wear Log, adjusts ambient sound and previews EQ changes before asking whether to save](docs/media/demo.webp)

</details>

[Download the full HD video (MP4)](https://github.com/umrndem/XM6Bar/releases/download/v2.5.1/XM6Bar-demo.mp4) · [View on GitHub](docs/media/XM6Bar-demo.mp4)

The screenshots and video show the native AppKit panel with sample readings. The menu bar, profile menu and pointer are simulated. The app follows your Mac’s appearance and Reduce Motion settings.

## Why I built it

My XM6s were on my desk, both earcups facing up, and the music was still playing. Had my Mac missed a pause command, or did the headphones still think I was wearing them?

I wrote a Terminal tool to read the sensor. It said **WORN**. I added timestamps to see how long it took to change, then moved the readout to the menu bar. That became XM6 Bar.

Click the wear timer for the **Wear Log** or the battery percentage for the **Battery Log**. Both open inside the same panel and show the latest 50 changes, grouped by day. The wear label shows what the headphones report, including false detections.

Click the **gear** or right-click the menu bar icon to open **Settings**. Use **Back** or **Escape** to return.

<p align="center">
  <a href="docs/media/settings.png"><img src="docs/media/settings.png" width="32%" alt="Settings inside the XM6 Bar panel"></a>
  <a href="docs/media/wear-log.png"><img src="docs/media/wear-log.png" width="32%" alt="Wear Log showing headset removal and wear times"></a>
  <a href="docs/media/battery-log.png"><img src="docs/media/battery-log.png" width="32%" alt="Battery Log with charge levels and times in light mode"></a>
</p>

## Tuning the sound

- Choose **Ambient** to adjust how much you hear around you or enable **Focus on Voice**.
- In **Standard** listening mode, turn on **Equalizer** and open **Edit EQ**. Choose a starting point like Rock or Jazz, then drag any of the ten bands to hear the change live.
- **Apply** keeps the confirmed EQ immediately. **Revert** restores your starting sound and keeps the editor open. **Save on Mac** stores a separate copy in one of five local slots.
- With unsaved changes, **Back** or **Escape** offers **Save**, **Discard** or **Cancel**. Check **Don’t ask again** to remember Save or Discard on this Mac. Cancel keeps you in the editor. To bring back the question, choose **Settings → Ask Before Leaving EQ**.

<details>
<summary>See the save prompt</summary>

<img src="docs/media/save-eq.png" alt="Save EQ changes with an unchecked Don’t ask again checkbox and Discard, Cancel and Save buttons" width="360">

</details>

<details>
<summary>What happens if I close the panel or Bluetooth drops?</summary>

Clicking outside the panel rolls back an unapplied preview. Keep the headphones connected until the original sound returns.

Live edits use the headphones’ Custom slot. A disconnect can leave a preview on the headset. If **Previous Custom** appears after reconnecting, choose it and click **Apply** to recover the saved curve before quitting XM6 Bar.

</details>

## Uninstall

For a Homebrew install, run

```sh
brew uninstall --cask xm6bar
```

For a direct or source install, run

```sh
~/.local/bin/uninstall-XM6Bar
```

Both remove the app, login service and Terminal tools. Your saved EQ profiles and cached photos stay on your Mac.

[Terminal commands, builds and protocol credits](DEVELOPMENT.md) · [Report an issue](https://github.com/umrndem/XM6Bar/issues) · [MIT license for code](LICENSE)

Independent project. Sony does not develop or endorse XM6 Bar.
