# First release

## What v1 delivers

- A native macOS app for direct HTTP(S) file downloads. Users can paste a link, choose a destination, and see progress and transfer speed. The app defaults to the user's Downloads folder and lets them change the default in Settings.
- A download queue with pause, resume, cancel, and retry. A background service keeps transfers running when the main window closes or the GUI quits or crashes. The menu bar item shows status, reopens the main window, and offers **Quit Download Manager** to pause transfers, save progress, and stop the service. When a transfer is interrupted and the server supports resumption, the app can resume from saved progress.
- Optional Chrome and Firefox extensions that hand eligible downloads to the app. A first-run confirmation explains the local handoff and enables automatic capture until the user turns it off. Downloads that require a signed-in browser session stay in the browser. The browser retains the original download if the app cannot accept the handoff. After **Quit Download Manager**, the extensions leave downloads in the browser until the user reopens the app.
- Segmented downloads powered by bundled aria2c. The standalone app needs no separately installed download engine. Compare throughput on the same file and server against a single connection. Verify a repeatable speed gain where parallel connections help and successful completion on a server that requires a single connection.

## Testing and distribution

The maintainer tests first using a local macOS build and development installs of both extensions. Public v1 ships as an open-source GitHub Release for macOS with store installations for both browser extensions. The macOS distribution is outside the Mac App Store and starts without notarization. Test the downloaded release artifact on the maintainer's Mac and document its first-launch steps.

Build for macOS 27 on Apple silicon using the latest stable native macOS SDK. The app and extension source code is licensed under GPL-2.0-or-later.

## Architecture decisions

- [Download engine](adr/0001-delegate-file-transfers-to-a-download-engine.md)
- [Browser handoff](adr/0002-keep-the-browser-download-until-the-app-accepts-it.md)
- [Background download service](adr/0003-run-downloads-independently-of-the-gui.md)
