# Setup and maintenance

## qBittorrent from Homebrew's own catalog

Homebrew has disabled its own qBittorrent for macOS. To switch and keep your settings and torrents, uninstall it without `--zap`:

```sh
brew uninstall --cask homebrew/cask/qbittorrent
brew install --cask edbfi/taps/qbittorrent
```

## Intel Macs

Fred TV, Paicord, qBittorrent and qView include Intel code, but are largely untested on Intel Macs.

FCast Sender and Flixor need Apple Silicon. The last Flixor for Intel is [beta2.4.0](https://github.com/edbfi/homebrew-taps/releases/download/flixor-latest/Flixor-beta2.4.0.dmg), which gets no updates.

## Linux desktop

To show the apps in your desktop menu, add this to your session's environment and log in again:

```sh
export XDG_DATA_DIRS="/home/linuxbrew/.linuxbrew/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
```

- Use Homebrew's default location, `/home/linuxbrew/.linuxbrew`.
- Run the apps in an X11 or Wayland session, never with `sudo`.
- Screen sharing in FCast Sender needs PipeWire and an `xdg-desktop-portal` backend with ScreenCast.
- Uninstalling keeps your settings and recordings. `--zap` works only on a Mac.

[Platform support](platform-support.md) lists what has been tested.

## Add a Mac app

1. Create `Casks/<category>/<app>.rb`. Point `url` at `releases/download/<app>-latest/<Prefix>-#{version}.dmg` and add `caveats` that ask users to support the developer. Set `version` lower than the newest one, so that the updater publishes the first release.
2. Create `pipelines/<app>/config.env` with the display name, upstream repository, asset prefix and donation links.
3. Create `pipelines/<app>/resolve.sh`, which finds the newest version. [`scripts/resolve.sh`](../scripts/resolve.sh) explains what it must write.
4. Add the app's bundle name, identifier and architectures to [`scripts/inspect-macos.py`](../scripts/inspect-macos.py), and a resolver test to [`scripts/tests/test_pipeline.py`](../scripts/tests/test_pipeline.py).
5. Check that the new app is found and its version is right:

   ```sh
   bash scripts/discover.sh
   GH_TOKEN=$(gh auth token) bash scripts/resolve.sh <app>
   ```

6. Stage your changes with `git add`, then run the checks. They need prek 0.5.0 or later, uv, ShellCheck, jq and Ruby, and the second one needs a Mac:

   ```sh
   prek run --all-files --hook-stage manual
   bash scripts/check-casks.sh
   ```

The update workflow finds the new app on its own. If an update fails, start a new **Update casks** run instead of re-running the old one. Downgrades, a second Paicord build on the same day and missing downloads must be fixed by hand.

## App licenses

| App | License |
| --- | --- |
| FCast Sender | [MIT](https://github.com/futo-org/fcast/blob/master/LICENSE); on Linux also [GPL-3.0](https://github.com/futo-org/fcast/blob/master/senders/extra/LICENSE-GPL), for Slint |
| Flixor 1.9.6 | [Flixor Public License](https://github.com/Flixorui/flixor/blob/macos-v1.9.6/LICENSE.md): AGPL-3.0 with non-commercial and public-source terms |
| Fred TV | [GPL-2.0](https://github.com/Fredolx/open-tv/blob/main/LICENSE) |
| Paicord | [GPL-3.0](https://github.com/llsc12/Paicord/blob/main/LICENSE) |
| qBittorrent | [GPL-3.0-or-later](https://github.com/qbittorrent/qBittorrent/blob/master/COPYING), with an OpenSSL exception |
| qView | [GPL-3.0](https://github.com/jurplel/qView/blob/main/LICENSE) |
| PipeWire GStreamer plugin, for FCast Sender on Linux | [MIT](https://gitlab.freedesktop.org/pipewire/pipewire/-/blob/master/COPYING) |
