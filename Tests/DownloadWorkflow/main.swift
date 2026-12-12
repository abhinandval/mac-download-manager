import AppKit
import CryptoKit
import DownloadAppUI
import Foundation

enum WorkflowFailure: Error {
  case missingControl(String)
  case timedOut(String)
  case wrongFile
}

@main
@MainActor
struct Workflow {
  static func main() async {
    do {
      try await verify()
    } catch {
      FileHandle.standardError.write(Data("Workflow failed: \(error)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  private static func verify() async throws {
    let arguments = CommandLine.arguments
    guard arguments.count == 6 else { throw WorkflowFailure.missingControl("test arguments") }
    _ = NSApplication.shared
    let controller = DownloadWindowController(
      client: .init(socket: URL(filePath: arguments[1])),
      destination: URL(filePath: arguments[2])
    )
    guard let content = controller.window?.contentView,
      let link = find("download-link", in: content) as? NSTextField,
      let submit = find("add-download", in: content) as? NSButton
    else { throw WorkflowFailure.missingControl("paste and download") }

    for invalidLink in [
      "ftp://example.invalid/file", "http://[::zz]/fixture.bin", "http://127.0.0.1:65536/file",
    ] {
      link.stringValue = invalidLink
      submit.performClick(nil)
      try await wait("invalid URL message for \(invalidLink)") {
        labels(in: content).contains { $0.contains("HTTP or HTTPS") }
      }
      guard labels(in: content).contains("No downloads yet") else {
        throw WorkflowFailure.missingControl("invalid URL must leave the queue empty")
      }
    }

    link.stringValue = arguments[3].replacingOccurrences(
      of: "http://", with: "HTTP://", options: .anchored)
    submit.performClick(nil)
    try await wait("visible progress and speed") {
      labels(in: content).contains { label in
        guard
          label.range(of: #"^Downloading • [1-9][0-9]?% • .+/s$"#, options: .regularExpression)
            != nil,
          let speed = label.components(separatedBy: " • ").last
        else { return false }
        return speed.contains { "123456789".contains($0) }
      }
    }
    try await wait("completed status") {
      labels(in: content).contains { $0.contains("Completed") }
    }
    let downloaded = URL(filePath: arguments[2]).appending(path: arguments[4])
    let digest = SHA256.hash(data: try Data(contentsOf: downloaded))
      .map { String(format: "%02x", $0) }.joined()
    guard digest == arguments[5] else { throw WorkflowFailure.wrongFile }
    print("Verified URL feedback, visible transfer progress and speed, completion, and file hash.")
  }

  private static func find(_ id: String, in view: NSView) -> NSView? {
    if view.identifier?.rawValue == id { return view }
    return view.subviews.lazy.compactMap { find(id, in: $0) }.first
  }

  private static func labels(in view: NSView) -> [String] {
    guard !view.isHidden else { return [] }
    let own = (view as? NSTextField).map { [$0.stringValue] } ?? []
    return own + view.subviews.flatMap { labels(in: $0) }
  }

  private static func wait(_ description: String, until condition: () -> Bool) async throws {
    for _ in 0..<240 {
      if condition() { return }
      try await Task.sleep(for: .milliseconds(50))
    }
    throw WorkflowFailure.timedOut(description)
  }
}
