# Install And Use Tracker for GitHub

A plain-language guide for anyone. Download the app, open it once, then add the people you want to keep up with. About 5 minutes. Works on **macOS 14 Sonoma or later**, on Apple silicon and Intel Macs.

Prefer Homebrew? Run `brew install --cask garoknows/tap/tracker-for-github` in Terminal and skip to step 4.

---

## 1. Download The App

1. Go to [github.com/garoknows/github-tracker](https://github.com/garoknows/github-tracker).
2. On the right side, click **Releases**, then the newest version. (Or go straight to the [latest release](https://github.com/garoknows/github-tracker/releases/latest).)
3. Under **Assets**, click the file ending in **`.dmg`**. It lands in your Downloads folder.

<img src="install/step1-download.png" alt="The release page with the .dmg file highlighted" width="440">

## 2. Drag It Into Applications

1. Double-click the downloaded `.dmg`. A small window opens.
2. Drag the **Tracker for GitHub** icon onto the **Applications** folder.
3. Close the window, then eject the disk: right-click its icon on your desktop and choose **Eject**.

<img src="install/step2-drag.png" alt="Drag the app icon onto the Applications folder" width="440">

## 3. Open It

The app is signed and notarized by Apple, so it opens like any app you download.

1. Open **Applications** and double-click **Tracker for GitHub**.
2. The first time, macOS asks if you're sure you want to open an app downloaded from the Internet. Click **Open**.

## 4. Add Yourself And Your Favorites

1. Look at the top-right of your screen and click the squares icon in the menu bar.
2. Type a GitHub username (with or without the @) or paste a profile link, like `github.com/garoknows`. Press **Return**.
3. Click **＋ Add** to save more people, up to 10.
4. Flip between them with a **two-finger swipe**, the **← →** keys, or the **◀ ▶** buttons.

> Want it to start automatically? Open **Settings** in the popover and turn on **Launch at login**.
> Want a number next to the icon? **Settings → Number in menu bar** shows your last 7 days, your current streak, or your last-year total. It's off until you pick one.
> Too big or too small? Drag the grip in the popover's bottom-right corner, or pick 60%, 80%, or 100% in **Settings → Popover size**. **Reset**, next to Settings, brings that size back.
> To quit, right-click the squares icon in the menu bar and choose **Quit Tracker for GitHub**, or click **Quit** in the popover.

<img src="install/step4-menu-bar.png" alt="The squares icon in the menu bar and the welcome screen" width="440">

<img src="screenshots/menubar-number-light.png" alt="The squares icon in the menu bar with the number 93 next to it, set to Last year total" width="380">

## 5. Put It On Your Desktop Or In Notification Center

1. Click the **date and time** in the menu bar to open Notification Center. Scroll to the bottom and click **Edit Widgets**. (For the desktop: right-click the desktop → **Edit Widgets**.)
2. Search for **Tracker**. Pick **Small**, **Medium**, or **Large** and drag it where you want.
3. The widget shows your app favorites automatically. To show different people, right-click it → **Edit Widget**, turn off **Use my app favorites**, and type up to 5 usernames.
4. On Medium and Large widgets, click **◀ ▶** to flip between them.

> Widgets can't be swiped on a Mac. That's an Apple limit, which is why they have buttons.

<img src="install/step5-widgets.png" alt="Edit Widgets and the Edit Widget username field" width="440">

## 6. Optional: Unlock The Activity Overview With A Token

The activity overview (commits, issues, pull requests, and code review) usually loads publicly. If it's missing for someone who has it turned on, a free GitHub **token**, a read-only key, fixes it. A token with no permissions can't change anything on your account.

1. On github.com, click your picture → **Settings → Developer settings → Personal access tokens → Fine-grained tokens** (or go to [this page](https://github.com/settings/personal-access-tokens/new)).
2. Click **Generate new token**. Name it "Tracker", pick an expiration, and **leave every permission off**.
3. Click **Generate token** and copy it. GitHub shows it only once.
4. In the app: **Settings → GitHub token → paste → Test token**.

> The token is stored in your Mac's Keychain and sent only to GitHub. Delete it anytime on GitHub.
> Widgets use the same token. If a widget says "Open Tracker to use your token", open the app once and the widget picks it up at its next refresh.

<img src="install/step6-token.png" alt="A fine-grained token with no permissions" width="440">

---

## Build It Yourself (For Developers)

You need **Xcode** (free in the Mac App Store). Run these one at a time in Terminal:

```sh
git clone https://github.com/garoknows/github-tracker.git
```

```sh
cd github-tracker
```

```sh
./scripts/install.sh
```

The script builds the app, copies it into Applications, and opens it. If Xcode is missing, it tells you exactly what to install.

## Update Or Remove

- **Update:** Settings → About → **Check for updates** opens the newest release. Download it and drag it into Applications, replacing the old one. If you installed with Homebrew, run `brew upgrade --cask garoknows/tap/tracker-for-github` instead.
- **Remove:** click the squares icon in the menu bar → **Quit**, remove any widgets (Edit Widgets → ⊖), then drag the app from Applications to the Trash. With Homebrew: `brew uninstall --cask garoknows/tap/tracker-for-github` (add `--zap` to also delete its settings and saved data).
- **Your token stays in the Keychain after uninstalling.** To remove it, delete it in **Settings → GitHub token** before uninstalling, or open **Keychain Access**, search for `io.github.garoknows.tracker` and delete that item.

## FAQ

**Is It Safe To Open?**
Yes. Every release is signed with an Apple Developer ID and notarized, which means Apple checked it for malware. The source code is public, so anyone can check what it does.

**Why Is The Activity Overview Missing For Someone?**
GitHub only shows it for people who turned on "Activity overview" in their profile settings. If they did and it's still missing, add a token in Settings (step 6).

**Does It Show Private Work?**
Only as anonymous green squares, and only if that person turned on "Private contributions" on their GitHub profile. It never shows private repo names or code.

**What Data Does It Collect?**
None. There's no account, no server, and no analytics. It only downloads public data from GitHub and keeps a small cache on your Mac, so it works offline.

**Why Can't I Swipe The Widget?**
macOS widgets only support clicks on buttons. Swiping works in the menu bar popover.
