# SalatTimesStatusBar

A simple mac menubar app to show Salat times.
http://heyitsaamir.github.io/SalatTimesBar

![image](/docs/assets/images/dark-screenshot-large.png)

## Install

1. Download `SalatTimeBar.dmg` from the [latest release](https://github.com/heyitsaamir/SalatTimesBar/releases/latest) and drag the app to Applications. To update an existing copy, quit it first (gear → Quit) and choose **Replace**; your settings are kept.
2. Open it once. Since 0.3.0 the app is signed with a self-signed certificate instead of being notarized by Apple, so macOS blocks it the first time. Either:
   - open **System Settings → Privacy & Security**, scroll to the message about SalatTimeBar, and click **Open Anyway**, or
   - run `xattr -dr com.apple.quarantine /Applications/SalatTimeBar.app` in Terminal.

That's needed once per Mac. After that the app updates itself (through Sparkle), and updates open without the warning.

## Releasing without an Apple Developer account

Releases are built and signed by `scripts/build_self_signed.sh`, using the **SalatTimesBar Self-Signed** certificate in its own keychain (`~/Library/Keychains/salattimesbar-signing.keychain-db`, unlocked with a password saved in the login keychain as `salattimesbar-signing-keychain`). Sparkle updates are verified with the EdDSA key in the login keychain.

1. Add a `# <version>` section to `CHANGELOG.md`.
2. Run `scripts/release_manager.sh minor` (or `patch`/`major`) from the repository root. It bumps the version, builds and signs the app, makes the DMG, signs it for Sparkle, creates the GitHub release and updates `docs/Support/appcast.xml`.
3. Commit and push, so the appcast goes live.

Keep a backup of that keychain (Time Machine covers it). Sparkle only installs an update signed with the same certificate as the installed app, so a lost certificate means reinstalling by hand on every Mac.

With an active Developer account, export a notarized app from Xcode to `Product/SalatTimeBar.<version>/` instead, and `release_manager.sh` uses that.
