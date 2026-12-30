## Mizzle Bar 1.2

A small app for your Mac's menu bar that opens and closes the other Mizzle apps and their friends, and says when there is
a newer version on GitHub.

### What it does

- Lists **Copy Done, External Check, Ice, Minder, Mizzle Audio, Mizzle Librarian, Mizzle Vault, Mizzle Video, Nightwatch,
  Spacebar, Ticker Bar and USB Activity**. A green dot means the app is open.
- **Click an app** to open it, or to bring it to the front.
- **The cross** closes it. **Close All** closes every one that is open. Each app is asked to quit, the same as Command-Q, and
  is never forced, so it can still ask you something first. If it does, Mizzle Bar brings it to the front.
- **Open All** opens every one that is installed. Click the **star** beside the ones you use most, and **Open Favourites**
  opens just those.
- Shows the **version** of each app you have, and the newer one if there is one. **Get** opens the download page in your
  browser. Nothing is downloaded or replaced by itself.
- Says so when the copy that is open **isn't the one in your Applications folder**.
- Can open at login.

### What's new in 1.2

- Mizzle Librarian is on the list, in place of Name Fixer, which is now part of it. If you starred Name Fixer, the star
  carries over.

### Going online

Mizzle Bar goes online only to ask GitHub for the latest version of each app: when you click **Check for updates**, and by
itself when you open the list, at most every 6 hours. Untick **Check GitHub by itself** to stop that. It opens each app's
public "latest release" address, as a browser would. It keeps no cookies, and sends nothing about you or your Mac.

### Install

Unzip, and move `Mizzle Bar.app` to your Applications folder. Needs macOS 13 or later. There is no Dock icon: look for four
small squares in the menu bar.

The app isn't notarized by Apple, so macOS stops it the first time. Try to open it once, then go to System Settings,
Privacy & Security, and click Open Anyway. On macOS 14 or earlier you can right-click the app and choose Open instead.

### Building it yourself

`bash build.sh` makes the app. It needs the Xcode command line tools (`xcode-select --install`). `bash test.sh` runs the tests.
To add an app to the list, add a line to `Apps.swift`.

### Licence

GPL-3.0. See `LICENSE`.
