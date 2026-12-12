# Mac Download Manager

A native macOS app for managing file downloads. A user can paste a link into the app or send a download from a browser extension.

## Language

**Direct download**
A file transfer from an HTTP(S) link that does not require a signed-in browser session.

**Browser handoff**
The transfer of a download request from Chrome or Firefox to the macOS app, which takes responsibility for saving the file once it accepts the request.
_Avoid_ `browser capture` when referring to the transfer itself.

**Browser capture**
An extension's automatic selection of an eligible browser download for **browser handoff**.

**Download service**
The background component that manages the download queue and keeps transfers running independently of the main window.

**Partial download**
An unfinished file transfer that can resume from saved progress if the server supports resumption.
