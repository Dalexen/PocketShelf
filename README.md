# PocketShelf

Search the App Store for iPhone and iPad apps, see which ones you can get on an Apple silicon Mac, and save the app files of apps you own.

PocketShelf can't make an app open on a Mac if its developer doesn't offer it there, even if you own it.

**[Download PocketShelf 1.0.1](https://github.com/Dalexen/PocketShelf/releases/latest)** · [Website](https://pocketshelf.noahwilliams.cc)

## Requirements

- A Mac with Apple silicon
- macOS 11 Big Sur or later. Liquid Glass appears on macOS 26 and later.
- [ipatool](https://github.com/majd/ipatool), needed only to sign in and save app files. PocketShelf offers to install it.

Current versions of ipatool are made for macOS 12 or later. On Big Sur, PocketShelf is built to open and search, but signing in and saving app files may not work.

## First launch

PocketShelf isn't notarized by Apple, so macOS blocks it the first time. Try to open it once, then go to **System Settings > Privacy & Security** and choose **Open Anyway**. On older versions of macOS, Control-click the app and choose **Open**.

## Good to know

- **Mac apps come from the App Store.** For apps marked "Available for Mac", **Get** opens the App Store page, where you install them.
- **Saved files won't open on a Mac.** They keep Apple's copy protection, and macOS refused to open the ones we tested. Apps marked "Won't open on Mac" can only be saved.
- **iPhone Mirroring** is another way to use iPhone apps on a Mac, from your own iPhone. PocketShelf has a button for it on macOS 15 and later.
- **Nothing is bought.** Paid apps can be saved only if your account already owns them. Saving a free app adds it to your account and accepts Apple's current App Store terms.
- **Your password** goes to Apple through ipatool, which saves your sign-in, including the password, in your Mac's keychain. PocketShelf doesn't store it.
- **This isn't an official way to use the App Store.** Apple can change or restrict it at any time.

App files are saved in `~/Library/Application Support/PocketShelf/Packages`.

## Building

With Xcode 26 or later:

```sh
./scripts/build-app.sh   # creates dist/PocketShelf.app and a zip
swift test               # uses a simulated store, with no account or network
```

`PocketShelfCore` holds the App Store search, and the code that installs and drives ipatool. `PocketShelf` is the SwiftUI app.

PocketShelf isn't affiliated with Apple or ipatool.
