import Darwin
import DownloadProtocol
import Foundation

public actor DownloadClient {
  private struct Launch: Sendable {
    let service: URL
    let engine: URL
    let destination: URL
  }

  private let socket: URL
  private let launch: Launch?
  private var startup: Task<QueueResponse, Error>?

  public init(socket: URL) {
    self.socket = socket
    launch = nil
  }

  public init(bundle: Bundle, destination: URL) throws {
    guard
      let service = bundle.url(forAuxiliaryExecutable: "DownloadService"),
      let engine = bundle.url(forAuxiliaryExecutable: "aria2c")
    else {
      throw DownloadError("Rebuild or reinstall the app to restore its bundled download service.")
    }

    let directory = URL.temporaryDirectory.appending(
      path: "net.macdownloadmanager", directoryHint: .isDirectory)
    do {
      try FileManager.default.createDirectory(
        at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    } catch let error as CocoaError where error.code == .fileWriteFileExists {
      // A previous instance has already created its service directory.
    }
    let attributes = try FileManager.default.attributesOfItem(atPath: directory.path)
    guard attributes[.type] as? FileAttributeType == .typeDirectory,
      (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(),
      (attributes[.posixPermissions] as? NSNumber)?.intValue == 0o700
    else { throw DownloadError("The local service directory is not private.") }

    socket = directory.appending(path: "queue.sock")
    launch = Launch(service: service, engine: engine, destination: destination)
  }

  public func downloads() async throws -> [Download] {
    let response = try await snapshot()
    switch response {
    case .downloads(let downloads): return downloads
    case .failure(let message): throw DownloadError(message)
    case .enqueued: throw DownloadError("The download service returned an unexpected reply.")
    }
  }

  public func enqueue(_ download: DirectDownload) async throws {
    if launch != nil { _ = try await snapshot() }
    switch try await QueueConnection.request(.enqueue(download.url.absoluteString), at: socket) {
    case .enqueued: return
    case .failure(let message): throw DownloadError(message)
    case .downloads: throw DownloadError("The download service returned an unexpected reply.")
    }
  }

  private func snapshot() async throws -> QueueResponse {
    if let existing = startup { return try await existing.value }
    do {
      return try await QueueConnection.request(.snapshot, at: socket)
    } catch {
      guard let launch else { throw error }
      if let existing = startup { return try await existing.value }
      let socket = self.socket
      let task = Task {
        let process = Process()
        process.executableURL = launch.service
        process.arguments = [socket.path, launch.engine.path, launch.destination.path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()

        for _ in 0..<60 {
          try await Task.sleep(for: .milliseconds(100))
          if let response = try? await QueueConnection.request(.snapshot, at: socket) {
            return response
          }
        }
        throw DownloadError("The download service did not start. Try reopening the app.")
      }
      startup = task
      defer { startup = nil }
      return try await task.value
    }
  }
}
