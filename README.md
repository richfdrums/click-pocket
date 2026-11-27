# ClickPocket

A click app for drummers, for iPhone and iPad. Its main feature is a groove pad: a small drum
machine whose job is to be a more musical click to practice with. It can also be a plain click.
See [docs/plan.md](docs/plan.md) for the plan and the decisions behind it.

## What you need

- A Mac with Xcode, and an Apple ID signed in to it (**Xcode → Settings → Accounts**). A free
  account works, but the app then stops opening after 7 days and must be installed again.
- iOS 17 or later.

## Install it on your iPhone or iPad

1. **Signing, once.** Copy `Local.xcconfig.example` to `Local.xcconfig` and fill it in: your
   Team ID and your own bundle id prefix, such as `com.yourname.clickpocket`. Set the team
   there, not in Xcode's Signing pane, which would change the shared project file.
2. **Connect the device** to the Mac with a cable, or pair it over Wi-Fi in
   **Window → Devices and Simulators**. On the device, turn on
   **Settings → Privacy & Security → Developer Mode** when Xcode asks.
3. **Install.** Run `./install`. It builds the app, installs it and opens it. The device must be
   unlocked. With no argument it picks the one paired iPhone, or else the one paired iPad. To
   pick a device, name it: `./install "My iPad"`. The first time on a free account, trust the
   developer on the device: **Settings → General → VPN & Device Management**.

   Run `./install` again every 7 days on a free account.

## Building without a device

```bash
xcodebuild -project ClickPocket.xcodeproj -scheme ClickPocket -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' build
```

## The project file

`ClickPocket.xcodeproj` is generated from `project.yml` by [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`), and both are committed. Source folders are synced, so adding or
removing a Swift file needs no project change. Run `xcodegen` only after changing targets or
settings in `project.yml`. Build settings live in `Base.xcconfig`.
