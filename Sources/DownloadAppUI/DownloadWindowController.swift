import AppKit
import DownloadProtocol

@MainActor
public final class DownloadWindowController: NSWindowController {
  private let client: DownloadClient
  private let link = NSTextField()
  private let add = NSButton(title: "Download", target: nil, action: nil)
  private let feedback = NSTextField(wrappingLabelWithString: "")
  private let serviceMessage = NSTextField(wrappingLabelWithString: "")
  private let rows = NSStackView()
  private var polling: Task<Void, Never>?

  public init(client: DownloadClient, destination: URL) {
    self.client = client
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 650, height: 420),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false
    )
    super.init(window: window)
    window.title = "Mac Download Manager"
    window.isReleasedWhenClosed = false
    window.minSize = NSSize(width: 460, height: 290)
    window.center()
    window.contentView = content(destination: destination)
    window.initialFirstResponder = link
    startPolling()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("Programmatic window") }

  deinit { polling?.cancel() }

  private func content(destination: URL) -> NSView {
    link.placeholderString = "Paste an HTTP or HTTPS link"
    link.identifier = NSUserInterfaceItemIdentifier("download-link")
    link.setAccessibilityLabel("Download link")
    link.target = self
    link.action = #selector(submit)

    add.identifier = NSUserInterfaceItemIdentifier("add-download")
    add.target = self
    add.action = #selector(submit)
    add.bezelStyle = .rounded

    feedback.textColor = .systemRed
    serviceMessage.textColor = .secondaryLabelColor
    feedback.isHidden = true
    serviceMessage.isHidden = true
    let destinationLabel = NSTextField(labelWithString: "Save to \(destination.lastPathComponent)")
    destinationLabel.textColor = .secondaryLabelColor
    destinationLabel.toolTip = destination.path

    let input = NSStackView(views: [link, add])
    input.orientation = .horizontal
    input.spacing = 12
    link.setContentHuggingPriority(.defaultLow, for: .horizontal)

    let title = NSTextField(labelWithString: "Downloads")
    title.font = .systemFont(ofSize: 22, weight: .semibold)
    let scroll = NSScrollView()
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.borderType = .bezelBorder

    let document = NSView()
    document.translatesAutoresizingMaskIntoConstraints = false
    scroll.documentView = document

    rows.orientation = .vertical
    rows.alignment = .leading
    rows.spacing = 12
    rows.translatesAutoresizingMaskIntoConstraints = false
    document.addSubview(rows)
    render([])

    let stack = NSStackView(views: [
      title, input, destinationLabel, feedback, serviceMessage, scroll,
    ])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    stack.translatesAutoresizingMaskIntoConstraints = false
    let view = NSView()
    view.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
      stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
      stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 20),
      stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -20),
      input.widthAnchor.constraint(equalTo: stack.widthAnchor),
      feedback.widthAnchor.constraint(equalTo: stack.widthAnchor),
      serviceMessage.widthAnchor.constraint(equalTo: stack.widthAnchor),
      scroll.widthAnchor.constraint(equalTo: stack.widthAnchor),
      scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 120),
      document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
      rows.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 12),
      rows.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -12),
      rows.topAnchor.constraint(equalTo: document.topAnchor, constant: 12),
      rows.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -12),
    ])
    return view
  }

  @objc private func submit() {
    guard add.isEnabled else { return }
    let download: DirectDownload
    do {
      download = try DirectDownload(link.stringValue)
    } catch {
      show(error, in: feedback)
      return
    }
    show(nil, in: feedback)
    add.isEnabled = false
    Task { [weak self] in
      guard let self else { return }
      defer { self.add.isEnabled = true }
      do {
        try await self.client.enqueue(download)
        if (try? DirectDownload(self.link.stringValue).url) == download.url {
          self.link.stringValue = ""
        }
        await self.refresh()
      } catch {
        self.show(error, in: self.feedback)
      }
    }
  }

  private func startPolling() {
    polling = Task { [weak self] in
      while !Task.isCancelled {
        await self?.refresh()
        try? await Task.sleep(for: .milliseconds(350))
      }
    }
  }

  private func refresh() async {
    do {
      render(try await client.downloads())
      show(nil, in: serviceMessage)
    } catch {
      show(error, in: serviceMessage)
    }
  }

  private func show(_ error: Error?, in label: NSTextField) {
    label.stringValue = error?.localizedDescription ?? ""
    label.isHidden = error == nil
  }

  private func render(_ downloads: [Download]) {
    for view in rows.arrangedSubviews { view.removeFromSuperview() }
    if downloads.isEmpty {
      let empty = NSTextField(labelWithString: "No downloads yet")
      empty.textColor = .secondaryLabelColor
      rows.addArrangedSubview(empty)
      return
    }

    for download in downloads {
      let name = NSTextField(labelWithString: download.name)
      name.font = .systemFont(ofSize: 13, weight: .medium)
      name.lineBreakMode = .byTruncatingMiddle
      let status = NSTextField(wrappingLabelWithString: statusLine(download))
      status.textColor = download.status == .failed ? .systemRed : .secondaryLabelColor
      let row = NSStackView(views: [name, status])
      row.orientation = .vertical
      row.alignment = .leading
      row.spacing = 4
      rows.addArrangedSubview(row)
      row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
    }
  }

  private func statusLine(_ download: Download) -> String {
    switch download.status {
    case .queued: return "Queued"
    case .completed: return "Completed"
    case .failed: return download.failure.map { "Failed • \($0)" } ?? "Failed"
    case .downloading:
      let progress: String
      if download.totalBytes > 0 {
        let fraction = Double(download.bytesReceived) / Double(download.totalBytes)
        progress = "\(Int(min(max(fraction, 0), 1) * 100))%"
      } else {
        progress = ByteCountFormatter.string(
          fromByteCount: download.bytesReceived, countStyle: .file)
      }
      let speed = ByteCountFormatter.string(
        fromByteCount: download.bytesPerSecond, countStyle: .file)
      return "Downloading • \(progress) • \(speed)/s"
    }
  }
}
