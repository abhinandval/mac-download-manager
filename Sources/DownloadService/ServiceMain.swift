import Darwin
import DownloadProtocol
import Foundation
import Network

@main
enum ServiceMain {
  static func main() async {
    do {
      try await run()
    } catch {
      FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  private static func run() async throws {
    let arguments = CommandLine.arguments
    guard arguments.count == 4 else {
      throw DownloadError("The service requires its socket, engine, and destination.")
    }
    let socket = URL(filePath: arguments[1])
    let engine = URL(filePath: arguments[2])
    let destination = URL(filePath: arguments[3], directoryHint: .isDirectory)
    guard FileManager.default.isExecutableFile(atPath: engine.path),
      (try? destination.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    else {
      throw DownloadError("The download engine or destination is unavailable.")
    }
    let lock = open(socket.path + ".lock", O_CREAT | O_CLOEXEC | O_NOFOLLOW | O_RDWR, 0o600)
    guard lock >= 0 else { throw DownloadError("Could not open the download service lock.") }
    defer { close(lock) }
    guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { return }

    if unlink(socket.path) != 0, errno != ENOENT {
      throw DownloadError("Could not remove the previous service socket.")
    }
    let (aria2, process) = try await Aria2.start(
      engine: engine, destination: destination, serviceDirectory: socket.deletingLastPathComponent()
    )
    defer {
      if process.isRunning { process.terminate() }
    }
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .unix(path: socket.path)
    let listener = try NWListener(using: parameters)
    listener.newConnectionHandler = { connection in
      QueueConnection.start(connection)
      Task {
        defer { connection.cancel() }
        let response: QueueResponse
        do {
          switch try await QueueConnection.read(QueueRequest.self, from: connection) {
          case .enqueue(let rawURL):
            try await aria2.enqueue(DirectDownload(rawURL))
            response = .enqueued
          case .snapshot:
            response = .downloads(try await aria2.snapshot())
          }
        } catch {
          response = .failure(error.localizedDescription)
        }
        try? await QueueConnection.send(response, through: connection)
      }
    }
    defer {
      listener.cancel()
      unlink(socket.path)
    }
    for await state in AsyncStream<NWListener.State>(
      bufferingPolicy: .bufferingNewest(8),
      {
        updates in
        listener.stateUpdateHandler = { updates.yield($0) }
        listener.start(queue: DispatchQueue(label: "net.macdownloadmanager.listener"))
      })
    {
      switch state {
      case .failed(let error): throw error
      case .cancelled: return
      default: break
      }
    }
  }
}
