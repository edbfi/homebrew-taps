<p align="center">
  <img src="docs/assets/homebrew-taps-logo.svg" alt="homebrew-taps logo" width="160" height="160">
</p>

<h1 align="center">homebrew-taps</h1>

<p align="center">
  <strong>Mac apps that Homebrew's own catalog lacks or has disabled, kept up to date automatically</strong>
</p>

<p align="center">
  <a href="https://github.com/edbfi/homebrew-taps/actions/workflows/ci.yml?query=branch%3Amain"><img src="https://img.shields.io/github/actions/workflow/status/edbfi/homebrew-taps/ci.yml?branch=main&amp;event=push&amp;label=CI&amp;style=flat" alt="CI on main"></a>
  <a href="https://github.com/Homebrew/brew" title="Homebrew source"><img src="https://img.shields.io/badge/Homebrew-FBB040?style=flat&amp;logo=homebrew&amp;logoColor=black" alt="Homebrew"></a>
  <a href="https://github.com/ruby/ruby" title="Ruby source"><img src="https://img.shields.io/badge/Ruby-CC342D?style=flat&amp;logo=ruby&amp;logoColor=white" alt="Ruby"></a>
  <a href="https://git.savannah.gnu.org/cgit/bash.git/" title="GNU Bash source"><img src="https://img.shields.io/badge/Bash-4EAA25?style=flat&amp;logo=gnubash&amp;logoColor=white" alt="Bash"></a>
  <br>
  <a href="https://github.com/edbfi/homebrew-taps/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-AGPL--3.0--or--later-blue?style=flat" alt="License: AGPL-3.0-or-later"></a>
</p>

Install these apps with [Homebrew](https://brew.sh) and update them like any other. Three of them also run on [Linux](#linux).

## Apps

| App | Mac | Install |
| --- | --- | --- |
| [FCast Sender](https://fcast.org/)<br>Cast video and audio | Apple Silicon | `brew install --cask edbfi/taps/fcast-sender` |
| [Flixor](https://github.com/Flixorui/flixor)<br>Plex player | Apple Silicon, macOS 13+ | `brew install --cask edbfi/taps/flixor` |
| [Fred TV](https://github.com/Fredolx/open-tv)<br>IPTV player | Any | `brew install --cask edbfi/taps/fredtv` |
| [Paicord](https://github.com/llsc12/Paicord)<br>Discord client | macOS 14+ | `brew install --cask edbfi/taps/paicord` |
| [qBittorrent](https://www.qbittorrent.org/)<br>BitTorrent client | macOS 13+ | `brew install --cask edbfi/taps/qbittorrent` |
| [qView](https://github.com/jurplel/qView)<br>Image viewer | macOS 12+ | `brew install --cask edbfi/taps/qview` |

Use the full name, as shown. It tells Homebrew that you trust that app from this tap. Run `brew update` first if Homebrew is out of date.

> [!WARNING]
> Paicord is an unofficial Discord client. Using it breaks Discord's Terms of Service, and your account may be suspended or banned.

The casks for Fred TV, Paicord, qBittorrent and qView remove the quarantine flag, so macOS opens these apps without its usual Gatekeeper check. Apple has not notarized qBittorrent or qView.

## Update or uninstall

```sh
brew upgrade --cask edbfi/taps/qview
brew uninstall --cask edbfi/taps/qview
```

To delete the app's settings and data too, uninstall with `--zap`.

## Linux

FCast Sender, Fred TV and qView also install on ARM64 and x86_64:

```sh
brew install --formula edbfi/taps/qview
```

The other names are `fcast-sender` and `fredtv`. Homebrew builds them from source. For those two, that can take tens of minutes and several GB of disk. To update or uninstall, use the commands above with `--formula`.

FCast Sender needs a plugin from this tap. Trust it before you install:

```sh
brew trust --formula edbfi/taps/pipewire-gstreamer
```

Start each app by its name, or [add it to your desktop menu](docs/setup.md#linux-desktop).

## How updates work

Every six hours, the tap looks for new Mac versions. It downloads each new build, checks that it is the right app, and keeps a copy in this repo's [releases](https://github.com/edbfi/homebrew-taps/releases). Once that copy downloads correctly through Homebrew, `brew upgrade` offers it. Linux versions are updated by hand.

[Setup and maintenance](docs/setup.md) covers Intel Macs, moving from Homebrew's own qBittorrent, and adding an app.

## Support the developers

This tap only packages other people's work. If you like an app, support the people who make it:

- **Flixor:** [Ko-fi](https://ko-fi.com/flixor)
- **Fred TV:** [GitHub Sponsors](https://github.com/sponsors/Fredolx), [PayPal](https://paypal.me/fredolx) or [crypto](https://github.com/Fredolx/open-tv#donate-crypto-thank-you)
- **Paicord:** [GitHub Sponsors](https://github.com/sponsors/llsc12)
- **qBittorrent:** [donate](https://www.qbittorrent.org/donate)
- **FCast Sender** and **qView** have no donation page. Star [FCast](https://github.com/futo-org/fcast) or [qView](https://github.com/jurplel/qView), or report bugs.

To support the tap itself, send Monero to `8Awh9TSyJPZT99RWbVpd6sDLKNCLAWKm5M6chez7T1emhJDJXdoX583bzVRHjpn2Ej7jFqn3fEzkBMYYBFax5vqj97MvC72`.

## License

The tap is [AGPL-3.0-or-later](LICENSE). Each app keeps [its own license](docs/setup.md#app-licenses). This tap is unofficial and not affiliated with their developers.
