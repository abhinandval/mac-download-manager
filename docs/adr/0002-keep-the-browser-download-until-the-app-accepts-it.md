# Keep the browser download until the app accepts it

When browser capture is enabled, the extension can offer an eligible direct download to the app and try to launch the app if it is closed. The browser retains its original download until the app confirms acceptance. If acceptance fails or times out, the browser keeps responsibility for the download. This protects an in-progress browser download when the app is unavailable or cannot take over.

Chrome and Firefox document download creation events that fire as the download begins. Verify cold launches, failures, and downloads that complete during the handoff in each browser before settling the implementation.

Automatic capture is the extension's primary feature. The preferred default is on once any required consent has been obtained. Mozilla treats data sent to a native app as transmission, and its implicit-consent exception excludes passive or background transmission. Google requires disclosure and affirmative consent for handling user data. The extension must establish the applicable consent before initiating automatic handoff.

- [Chrome Downloads API](https://developer.chrome.com/docs/extensions/reference/api/downloads)
- [Firefox Downloads API](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/API/downloads)
- [Chrome Web Store disclosure requirements](https://developer.chrome.com/docs/webstore/program-policies/disclosure-requirements)
- [Mozilla add-on data transmission and consent policy](https://extensionworkshop.com/documentation/publish/add-on-policies/#data-collection-and-transmission-disclosure-and-control)

## Prototype evidence

The local `prototype/browser-handoff` branch at `8b9bd27` contains the harness and run logs. Chrome for Testing 159.0.8154.59 and Firefox 162.0 each passed 20 cases against a local HTTP fixture and aria2c 1.37.0. Each case left one completed file with the expected SHA-256 hash. The browser kept the file if it completed first or the acceptance request timed out. aria2c started only after the extension observed browser cancellation. Both completions occurred across the near-finish cases.

The acceptance endpoint simulated app startup delay. Native messaging, cold launch of the packaged app, and recovery if the service fails between browser cancellation and transfer startup still need end-to-end checks.
