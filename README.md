# Mac Download Manager

A native macOS app for direct HTTP and HTTPS downloads. Paste a link into the queue to download it with the bundled aria2c engine. The app saves files in your Downloads folder.

## Build and run

Use an Apple silicon Mac with macOS 27 or later, Apple Swift 6.4.2, and the macOS 27.2 SDK. The Command Line Tools for Xcode can build the app. Select the appropriate Apple developer toolchain before building.

```sh
Scripts/build-app
open ".build/Mac Download Manager.app"
```

The first build fetches the pinned aria2c 1.37.0 source archive, checks its SHA-256, and compiles an arm64 binary against macOS system libraries. The app bundle contains the engine, the background download service, and their license notices. The build uses ad hoc signing for local development.

## Development checks

Use [mise](https://mise.jdx.dev/) to install the pinned hook tools, then install the hooks in your checkout.

```sh
mise trust
mise install
mise exec -- npm ci
mise exec -- lefthook install
Scripts/test-app
```

The workflow test drives the native window controls against the packaged background service, a slow local HTTP server, and the bundled engine. It checks invalid-link feedback, visible transfer progress and speed, completion, and the downloaded file's hash. The hooks run Swift formatting and lint checks, the workflow test, and commitlint.

## License

The app source is licensed under GPL-2.0-or-later. See [LICENSE](LICENSE). The app bundle includes separate notices for aria2c and its bundled dependency.
