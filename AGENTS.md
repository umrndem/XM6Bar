# Installing XM6 Bar for a user

When asked to install XM6 Bar, run these steps from the signed-in macOS user’s session. No administrator access is needed. For development work, see [DEVELOPMENT.md](DEVELOPMENT.md).

1. Check `sw_vers -productVersion` for macOS 13 or later. Check `brew list --cask --versions xm6bar` if Homebrew is present and look for `~/Applications/XM6 Bar.app`. Keep the existing installation method on updates. If it is already working and current, verify it without reinstalling.
2. For a fresh installation with Homebrew and Apple’s developer tools, use `brew install --cask umrndem/tap/xm6bar`. Homebrew checks the source archive and builds locally. To update a Homebrew installation, use `brew update && brew upgrade --cask umrndem/tap/xm6bar`.
3. If Homebrew or developer tools are absent, use the prebuilt release linked in the [README](README.md#direct-download). Use the versioned command in the README. Check its pinned installer digest before execution and the ZIP digest before extraction. Both installers configure login startup. Sony photos are optional. Run one installation method only. Preserve existing local profiles and macOS security settings.
4. Verify the bundle, login service and Terminal tool with the commands below. The service should list a running process. A headset can be disconnected while the service is healthy.

```sh
codesign --verify --strict "$HOME/Applications/XM6 Bar.app"
launchctl print "gui/$(id -u)/local.xm6.wear.menu"
"$HOME/.local/bin/xm6" --help
```

5. If macOS requests Bluetooth access, let the user approve it. The menu bar item appears when a paired WH-1000XM6 connects, including renamed pairs with a known Bluetooth product ID. Reopen XM6 Bar to see setup help when disconnected. For a connected headset, `~/.local/bin/xm6 --once` reads the current wear state. An unavailable reading alone does not justify reinstalling. Leave headphone settings unchanged.
6. Tell the user what was verified and give the matching removal command. Homebrew uses `brew uninstall --cask xm6bar`. Direct installs use `~/.local/bin/uninstall-XM6Bar`. Only uninstall when asked.
