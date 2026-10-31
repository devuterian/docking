<div align="center">

<img src="assets/icon.svg" width="180" alt="Docking icon" />

# Docking

### Plug in an SD card: copy to your NAS, upload to Google Photos, import into Lightroom

[한국어](README.md) | **English** | [日本語](README.ja.md)

</div>

Insert a camera card into your Mac and a small window pops up from the menu bar. Pick where to copy, whether to upload to Google Photos, and whether to import into Lightroom Classic, then hit start. Insert the same card again and files that were already handled are skipped.

I built this for my own workflow, so it's shaped around how I work. I cleaned it up so anyone can use it after changing a few settings.

## Features

- Picks only new files when a card goes in, then asks or starts right away
- Copies to a NAS or external drive in capture-date folders (`2026/2026-10-14`) and verifies each copy with xxHash
- Connects the NAS over its SMB address if it isn't mounted
- Uploads to Google Photos through [gotohp](https://github.com/xob0t/gotohp) (albums, Live Photo pairing, speed limit)
- Imports copied folders into Lightroom Classic (with the bundled plugin)
- Tells whether you're home: nearby home Wi-Fi names, or failing that, whether Tailscale reaches the NAS on a local address
- When away, defers uploads or uploads photos only; folders saved to a local drive move to the NAS once you're home
- When moving, it also updates the folder location in your Lightroom catalog, so edits, ratings and keywords follow
- Empties cards once copies and uploads are confirmed (delete only the checked camera files, or format as exFAT)
- Recognizes USB-connected cameras such as DJI
- Korean and English

## Compatibility

- macOS 15 or later
- Google Photos upload: the [gotohp](https://github.com/xob0t/gotohp) app installed with an account signed in
- Lightroom import: Lightroom Classic
- Tailscale is optional. It's only used when Wi-Fi names can't be read (wired connections and so on)

## Build

You need [XcodeGen](https://github.com/yonaskolb/XcodeGen) and Xcode.

```sh
brew install xcodegen
./scripts/build.sh            # build/Docking.app
./scripts/build.sh --install  # also copy to /Applications/Docking.app
```

The build is ad-hoc signed (`-`) by default. With ad-hoc signing, macOS treats every build as a new app and asks for removable volume access again. If you have a signing certificate, pass it like this:

```sh
DOCKING_SIGN_IDENTITY="Apple Development: Your Name (TEAMID)" ./scripts/build.sh --install
```

## Setup

On first launch, open Settings from the menu bar icon and set these first.

- **Copy**: choose folders for the three copy locations (a NAS and two drives) and enter the NAS address (`smb://user@nas.local/photo`). Leave the address empty and the NAS won't be connected automatically.
- **Network**: enter your home Wi-Fi names, separated by commas. Reading Wi-Fi names needs Location access.
- **Google Photos**: pick which gotohp account to upload to.
- **Lightroom**: when on, the plugin installs itself into `~/Library/Application Support/Adobe/Lightroom/Modules`.

## Caveats

- **It renames SD cards by capacity.** A 256GB card becomes `256GB`, a 1TB card becomes `1TB`. Only cards in a card slot are renamed; USB-connected cameras are left alone.
- **Choosing format when emptying a card erases the whole card.** It's only allowed after re-checking that the same files exist at the copy location right now, but files outside camera folders like `DCIM` are erased too, so read the list on the cleanup screen. Deleting camera files only leaves other files in place.
- The Lightroom catalog location is only changed while Lightroom is closed. Before changing it, a backup is made in a `Docking Backups` folder next to the catalog (last 3 kept).

## License

[MIT](LICENSE)
