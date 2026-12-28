# Working on XM6 Bar

## How it works

The app connects to the Sony control service over Bluetooth RFCOMM on a Mac that is already paired. The reader prefers a connected device with the WH-1000XM6 Bluetooth Device ID (Sony 054C, product 0F8A). If the ID is incomplete, it accepts the exact names WH-1000XM6 or XM6 unless an available ID conflicts. The Sony control service is still required. It listens for wear events, checks periodically for missed changes and drops the wear reading after 3.5 seconds without a report. Each connection has its own session identifier. The app discards replies and queued changes from previous connections. Its local status port only returns the one-byte wear or connection state. Detailed snapshots are compiled only in offline tests. The Terminal viewer shares that connection.

Controls stay disabled until the headset reports the corresponding setting. The app checks each change against a notification or a fresh reading. A transport acknowledgement alone does not count. Some firmware gives an ambiguous response for ANC versus Off. In that case the selector can remain unselected. Background Music and its room selector require a positive availability response. If a feature is unavailable, try Standard mode or check the setting in Sound Connect.

**Auto Power Off** reads the headset’s wear-based shutdown preference at connection and periodically thereafter. The app also listens for changes from Sound Connect. Before writing, it reads the setting again and accepts only the two known WH-1000XM6 modes with the expected last-selection field. Missing or unsupported settings disable the picker. Choosing **Never** leaves Pause on Removal and wear detection independent. No preference is written on launch or reconnect.

Dragging a slider replaces superseded requests. Saving a Mac profile is local. Loading one previews it on the headset. Animations follow the macOS Reduce Motion preference. Firmware, pairing, audio routing, sensor calibration and immediate shutdown are outside the write list. The app makes no Internet requests. The menu bar panel resizes around the available controls, keeps its top edge under the menu bar and scrolls on short displays. The installer uses a per-user LaunchAgent and needs no administrator access.

## Equalizer profiles

The small graph and **On XM6** use the ten gains from the current headset report. **Copy Status** includes the reported bands. A missing curve stays unavailable. The profile picker offers Rock, Jazz, Pop, Hip-Hop, Electronic, R&B, Acoustic, Classical, Bass Boost, Vocal, Podcast and Flat. These are starting points designed for XM6 Bar. They have no Sony preset numbers.

The profile name is inferred only when all ten reported Custom gains match. A headset reporting Off or a built-in Sony preset keeps that identity even if its curve matches. The switch selects a preset without writing band data. The editor keeps the opening preset and curve separate from the preview. From a factory preset it first selects Custom and reads all ten saved bands before writing any gains. The switch to Custom can briefly be audible. Preview is unavailable for a preset that cannot be reselected or an incomplete starting curve.

Apply becomes available when the current report matches the target preset and every gain. Back and Escape ask what to do with a draft. Save uses the same verified path as Apply. Discard and outside dismissal restore the old Custom gains before switching back to the original preset. Cancel stays in the editor. The “Don’t ask again” checkbox stores the selected Save or Discard action in macOS preferences. Choose Settings → Ask Before Leaving EQ to reset it. A disconnect or other controller turning EQ off cancels pending work. Previous Custom gives you an explicit recovery option for an interrupted band edit while the app is still running. No command is replayed automatically on reconnect.

## Terminal

```sh
~/.local/bin/xm6           # Live wear display. Press q to exit.
~/.local/bin/xm6 --once    # One fresh reading
~/.local/bin/xm6 --plain   # Timestamped changes until Control-C
~/.local/bin/xm6 --demo    # Simulated events without headphones
```

The Wear Log and Battery Log update inside the panel. Each shows up to 50 changes, newest first, grouped by local date. Copy Log exports the entries in chronological order. The charging flag distinguishes charging, idle, complete and unknown. [Sony’s charging guide](https://helpguide.sony.net/mdr/2984/v1/en/contents/TP1001856824.html) describes an approximate limit during use.

## Build and test

The Homebrew cask uses Apple’s Command Line Tools and runs `make install-user`. Builds with the macOS 26 SDK or newer can use native Liquid Glass on compatible systems. The macOS 27 SDK adds interactive glass. Earlier SDKs build the visual effect fallback. To run all development tests, use the macOS 27 SDK and Python 3. From the source folder, run the following.

```sh
make test check-menu
./install.sh
```

The tests use simulated Bluetooth frames, mock devices and offline rendering. Session tests cover replies arriving after a reconnect, stalled commands and stale status. Window tests exercise menu focus, dismissal, short displays and multiple monitors. They do not alter a headset. The optional test_glass.m program presents a temporary panel with sample values. The installed app is in ~/Applications. Run build/inspect to see its current status. If you quit the service, open the app again or run `launchctl kickstart gui/$(id -u)/local.xm6.wear.menu`.

Builds and tests work offline. The installer reuses verified [Sony product photos](ASSETS.md) and tries to fetch missing finishes. The app renders an SF Symbol if a file is unavailable.

## Package a release

Run `./package.sh` to test the app and build a universal archive for Apple silicon and Intel Macs. Upload `XM6Bar.zip`, `XM6Bar.zip.sha256` and `get.sh` from `dist/` to the matching GitHub release along with the demo MP4. Pin the corresponding source commit and the SHA-256 of its GitHub archive in the [Homebrew cask](https://github.com/umrndem/homebrew-tap/blob/main/Casks/xm6bar.rb). The download script verifies the archive checksum before installation. Publish the new version and get.sh digest in the README. The installer leaves the signed bundle intact and stores photos outside it. The binaries use ad hoc signing and have no Apple notarization.

## Protocol references

- [libmdr’s wear-based power setting](https://github.com/mos9527/SonyHeadphonesClient/blob/db0ae2574d8f8e1407e8ea28a7ee87db9dde1c24/libmdr/src/HeadphonesV2.cpp#L738-L749) and [Sony’s WH-1000XM6 guide](https://helpguide.sony.net/mdr/2984/v1/en/contents/TP1001861255.html) describe the setting and the 15-minute delay.
- [XM6 Control](https://github.com/ruimartins23/xm6-control/blob/3c5afa7ebc32d0c808b846bb2fc779c5de030eff/Sources/SonyHeadphonesKit/Protocol/Commands.swift) documents the sound controls, EQ and playback settings.
- [libmdr](https://github.com/mos9527/SonyHeadphonesClient/blob/5e02de265e1256f0ae4fe5788495de4c1460a9e2/libmdr/include/mdr/Generated/ProtocolV2T1.hpp) describes the device info, battery and audio status fields.
- [omarchy-headphones](https://github.com/ncr/omarchy-headphones/blob/main/PROTOCOL.md) documents wear and noise notifications.
- [WH-1000XM6 Sound Connect examples](https://recordingnow.com/blog/sony-wh-1000xm6-review/) show the EQ frequency labels.
