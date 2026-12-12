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
  static func main() async throws {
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

    link.stringValue = "ftp://example.invalid/file"
    submit.performClick(nil)
    try await wait("invalid URL message") {
      labels(in: content).contains { $0.contains("HTTP or HTTPS") }
    }
    guard labels(in: content).contains("No downloads yet") else {
      throw WorkflowFailure.missingControl("invalid URL must leave the queue empty")
    }

    link.stringValue = arguments[3]
    submit.performClick(nil)
    try await wait("visible progress and speed") {
      labels(in: content).contains { label in
        label.range(of: #"Downloading • [1-9][0-9]?% • [^0].*/s"#, options: .regularExpression)
          != nil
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
