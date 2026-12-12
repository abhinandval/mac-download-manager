// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "MacDownloadManager",
  platforms: [.macOS("27.0")],
  products: [
    .executable(name: "MacDownloadManager", targets: ["MacDownloadManager"]),
    .executable(name: "DownloadService", targets: ["DownloadService"]),
    .executable(name: "DownloadWorkflow", targets: ["DownloadWorkflow"]),
  ],
  targets: [
    .target(name: "DownloadProtocol"),
    .target(name: "DownloadAppUI", dependencies: ["DownloadProtocol"]),
    .executableTarget(name: "DownloadService", dependencies: ["DownloadProtocol"]),
    .executableTarget(name: "MacDownloadManager", dependencies: ["DownloadAppUI"]),
    .executableTarget(
      name: "DownloadWorkflow", dependencies: ["DownloadAppUI"], path: "Tests/DownloadWorkflow"),
  ]
)
