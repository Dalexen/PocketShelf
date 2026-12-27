# PocketShelf

Search the App Store for iPhone and iPad apps, sign in with your Apple Account, and download and install them on an Apple silicon Mac.

**[Download PocketShelf 1.0](https://github.com/Dalexen/PocketShelf/releases/latest)** · [Website](https://pocketshelf.noahwilliams.cc)

## Requirements

- A Mac with Apple silicon
- macOS 11 Big Sur or later. Liquid Glass appears on macOS 26 and later.
- [ipatool](https://github.com/majd/ipatool), which PocketShelf offers to install when you first open it

Current versions of ipatool are made for macOS 12 or later. On Big Sur, PocketShelf is built to open and search, but signing in and downloading may not work.

## First launch

PocketShelf isn't notarized by Apple, so macOS blocks it the first time. Try to open it once, then go to **System Settings > Privacy & Security** and choose **Open Anyway**. On older versions of macOS, Control-click the app and choose **Open**.

## Good to know

- **Not every app installs.** Developers choose whether to offer their iPhone and iPad apps on Mac, and macOS enforces it. PocketShelf labels the others "Download only".
- **Nothing is bought.** Paid apps download only if your account already owns them. Getting a free app adds it to your account and accepts Apple's current App Store terms.
- **Your password** goes to Apple through ipatool, which saves your sign-in, including the password, in your Mac's keychain. PocketShelf doesn't store it.
- **This isn't an official way to use the App Store.** Apple can change or restrict it at any time.
- Apps keep Apple's copy protection, and macOS's own iOS App Installer installs them.

Downloads are saved in `~/Library/Application Support/PocketShelf/Packages`.

## Building

With Xcode 26 or later:

```sh
./scripts/build-app.sh   # creates dist/PocketShelf.app and a zip
swift test               # uses a simulated store, with no account or network
```

`PocketShelfCore` holds the App Store search, the ipatool driver and the installers. `PocketShelf` is the SwiftUI app.

PocketShelf isn't affiliated with Apple or ipatool.
