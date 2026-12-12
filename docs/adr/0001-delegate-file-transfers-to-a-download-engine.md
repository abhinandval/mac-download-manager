# Delegate file transfers to a download engine

The macOS app will use aria2c as its sole v1 download engine. Its [documented interface](https://aria2.github.io/manual/en/html/aria2c.html) provides segmented transfers, progress and speed reporting, transfer controls, and session persistence for unfinished downloads. The app owns the queue experience, destination selection, and recovery behavior. A single engine gives these workflows one set of transfer semantics to verify across the app and both extensions.

Bundle a pinned Apple silicon build of aria2c so the app can download files directly after installation. Publish the corresponding engine source and build scripts alongside the binary release, include the license and applicable notices, and verify the obligations of the dependencies in the selected build. [aria2 license](https://github.com/aria2/aria2/blob/master/COPYING)
