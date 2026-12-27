# XM6 Bar

Free, open-source menu bar controls for the Sony WH-1000XM6 on macOS.

I built this because my headphones sometimes kept playing after I took them off. Once, they were sitting on my desk with both earcups facing up, and they still thought I was wearing them. I wanted to see exactly when the wear sensor changed its mind. That little Terminal log became XM6 Bar.

## Install

On macOS 13 or later, run this in Terminal.

```sh
curl -fsSL https://github.com/umrndem/XM6Bar/releases/latest/download/get.sh | /bin/zsh -f
```

Pair your headphones in Bluetooth Settings and allow Bluetooth access if asked. You can close Terminal. XM6 Bar starts at login and appears when the headphones connect. It uses Liquid Glass on macOS 26 or later.

For a manual install, [download XM6Bar.zip](https://github.com/umrndem/XM6Bar/releases/latest/download/XM6Bar.zip), unzip it in Downloads and run `~/Downloads/XM6Bar/install.sh`. Both methods fetch six [product photos](ASSETS.md) from Sony, verify their checksums and create the app icon on your Mac.

XM6 Bar uses ad hoc signing and has no Apple notarization. macOS may ask for approval or request Bluetooth access again after an update.

## Day to day

- Click **WORN** or **NOT WORN** in the menu bar to adjust sound and playback. Click the wear timer beside the headphone photo to open the **Wear Log**.
- Choose **Ambient** to adjust how much you hear around you and turn on Focus on Voice.
- In **Standard** listening mode, turn on **Equalizer** and click **Edit EQ**. The switch recalls the last supported preset from this connection, or Custom on first use.
- Choose **Rock**, **Jazz**, a Sony preset or a saved profile. You hear changes as you move the sliders. **On XM6** shows the latest reading and **Original** shows where you started.
- Click **Apply** to keep the preview. **Back**, Escape or closing the panel restores the original EQ. **Revert** restores it and keeps the editor open. **Save on Mac** stores a separate local copy in one of five slots.
- Right-click the menu bar item for **Wear Log** and **Battery Log**. Each keeps the last 50 changes in memory. Copy a log before quitting if you want to keep it.

Keep the headphones connected while previewing. Previews use the headphones’ Custom slot. If Bluetooth drops during an edit, the headphones can retain the preview. Reconnect and choose **Previous Custom** in the profile menu, then **Apply** to restore the saved curve. This recovery copy lasts until XM6 Bar quits.

The wear label shows what the headphones report, so a false detection is visible too. Charging shows the headset’s status flag. Neither is a raw sensor measurement.

## Uninstall

```sh
~/.local/bin/uninstall-XM6Bar
```

This removes the app, login service and Terminal tools. Your local EQ profiles stay on your Mac.

[How it works, Terminal commands, builds and credits](DEVELOPMENT.md) · [MIT license for code](LICENSE) · [Sony product photos](ASSETS.md)

Independent project. Sony does not develop or endorse XM6 Bar.
