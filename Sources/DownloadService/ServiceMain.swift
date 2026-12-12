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
    let directory = socket.deletingLastPathComponent()
    try QueueConnection.requirePrivateDirectory(at: directory)
    let lock = open(socket.path + ".lock", O_CREAT | O_CLOEXEC | O_NOFOLLOW | O_RDWR, 0o600)
    guard lock >= 0 else { throw DownloadError("Could not open the download service lock.") }
    defer { close(lock) }
    guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { return }

    try removeStaleSocket(at: socket)
    let (aria2, process) = try await Aria2.start(
      engine: engine, destination: destination, serviceDirectory: directory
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
    defer { listener.cancel() }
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

  private static func removeStaleSocket(at socket: URL) throws {
    var info = stat()
    if lstat(socket.path, &info) != 0 {
      if errno == ENOENT { return }
      throw DownloadError("Could not inspect the previous service socket.")
    }
    guard info.st_mode & mode_t(S_IFMT) == mode_t(S_IFSOCK), info.st_uid == getuid() else {
      throw DownloadError("The service socket path is occupied by an unexpected file.")
    }
    guard unlink(socket.path) == 0 else {
      throw DownloadError("Could not remove the previous service socket.")
    }
  }
}
