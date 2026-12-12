import Darwin
import DownloadProtocol
import Foundation

struct Aria2: Sendable {
  private let endpoint: URL
  private let secret: String
  private let session: URLSession

  private init(port: UInt16, secret: String) {
    endpoint = URL(string: "http://127.0.0.1:\(port)/jsonrpc")!
    self.secret = secret
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 3
    config.timeoutIntervalForResource = 5
    config.connectionProxyDictionary = [:]
    session = URLSession(configuration: config)
  }

  static func start(engine: URL, destination: URL, serviceDirectory: URL) async throws -> (
    Aria2, Process
  ) {
    let port = try unusedPort()
    let secret = UUID().uuidString + UUID().uuidString
    let config = serviceDirectory.appending(path: "engine-\(UUID().uuidString).conf")
    guard
      FileManager.default.createFile(
        atPath: config.path, contents: Data("rpc-secret=\(secret)\n".utf8),
        attributes: [.posixPermissions: 0o600]
      )
    else { throw DownloadError("Could not create a private engine configuration.") }
    defer { try? FileManager.default.removeItem(at: config) }

    let process = Process()
    process.executableURL = engine
    process.arguments = [
      "--conf-path=\(config.path)", "--enable-rpc=true", "--rpc-listen-all=false",
      "--rpc-listen-port=\(port)",
      "--stop-with-process=\(getpid())", "--dir=\(destination.path)",
      "--file-allocation=none", "--auto-file-renaming=true", "--allow-overwrite=false",
      "--split=1", "--max-connection-per-server=1",
      "--quiet=true",
    ]
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    try process.run()

    let rpc = Aria2(port: port, secret: secret)
    for _ in 0..<40 {
      if !process.isRunning { break }
      if let _: Version = try? await rpc.call("aria2.getVersion") { return (rpc, process) }
      try? await Task.sleep(for: .milliseconds(50))
    }
    if process.isRunning { process.terminate() }
    throw DownloadError("The bundled download engine could not start.")
  }

  func enqueue(_ download: DirectDownload) async throws {
    let _: String = try await call("aria2.addUri", [[download.url.absoluteString]])
  }

  func snapshot() async throws -> [Download] {
    // Read finished records last so a transfer that completes during the reads wins.
    let waiting: [Item] = try await call("aria2.tellWaiting", [0, 256])
    let active: [Item] = try await call("aria2.tellActive")
    let stopped: [Item] = try await call("aria2.tellStopped", [0, 256])
    var ids = Set<String>()
    return try (stopped + active + waiting).compactMap { item in
      guard ids.insert(item.gid).inserted else { return nil }
      return try item.download()
    }
  }

  private func call<Result: Decodable>(_ method: String, _ arguments: [Any] = []) async throws
    -> Result
  {
    let id = UUID().uuidString
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "jsonrpc": "2.0", "id": id, "method": method, "params": ["token:\(secret)"] + arguments,
    ])
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      throw DownloadError("The download engine is unavailable.")
    }
    let decoded = try JSONDecoder().decode(Reply<Result>.self, from: data)
    guard decoded.id == id else {
      throw DownloadError("The download engine returned an invalid reply.")
    }
    if let error = decoded.error { throw DownloadError(error.message) }
    guard let result = decoded.result else {
      throw DownloadError("The download engine returned no result.")
    }
    return result
  }

  private static func unusedPort() throws -> UInt16 {
    let descriptor = Darwin.socket(AF_INET, SOCK_STREAM, 0)
    guard descriptor >= 0 else { throw DownloadError("Could not open a local engine connection.") }
    defer { Darwin.close(descriptor) }
    var address = sockaddr_in()
    address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    address.sin_family = sa_family_t(AF_INET)
    address.sin_addr = in_addr(s_addr: INADDR_LOOPBACK.bigEndian)
    var size = socklen_t(MemoryLayout<sockaddr_in>.size)
    let result = withUnsafeMutablePointer(to: &address) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { pointer in
        guard Darwin.bind(descriptor, pointer, size) == 0 else { return -1 as Int32 }
        return getsockname(descriptor, pointer, &size)
      }
    }
    guard result == 0 else { throw DownloadError("Could not reserve a local engine port.") }
    return UInt16(bigEndian: address.sin_port)
  }

  private struct Version: Decodable { let version: String }

  private struct Reply<Result: Decodable>: Decodable {
    struct Failure: Decodable { let message: String }
    let id: String
    let result: Result?
    let error: Failure?
  }

  private struct Item: Decodable {
    struct File: Decodable {
      struct URI: Decodable { let uri: String }
      let path: String
      let uris: [URI]
    }
    let gid: String
    let status: String
    let totalLength: String
    let completedLength: String
    let downloadSpeed: String
    let errorMessage: String?
    let files: [File]

    func download() throws -> Download {
      let state: Download.Status
      switch status {
      case "active": state = .downloading
      case "complete": state = .completed
      case "error", "removed": state = .failed
      case "waiting": state = .queued
      default: throw DownloadError("The download engine returned an unknown transfer status.")
      }
      guard let received = Int64(completedLength), received >= 0,
        let total = Int64(totalLength), total >= 0,
        let speed = Int64(downloadSpeed), speed >= 0
      else { throw DownloadError("The download engine returned invalid transfer counts.") }
      let name = files.first.flatMap { file -> String? in
        if !file.path.isEmpty { return URL(filePath: file.path).lastPathComponent }
        return file.uris.first.flatMap { URL(string: $0.uri)?.lastPathComponent }
      }
      return Download(
        id: gid, name: name.flatMap { $0.isEmpty ? nil : $0 } ?? "Download",
        status: state, bytesReceived: received,
        totalBytes: total, bytesPerSecond: speed,
        failure: errorMessage
      )
    }
  }
}
