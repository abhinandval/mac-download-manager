import Darwin
import Foundation
import Network

public enum QueueConnection {
  private static let maxMessageSize = 1_048_576
  private static let queue = DispatchQueue(label: "net.macdownloadmanager.queue")

  public static func requirePrivateDirectory(at directory: URL) throws {
    var info = stat()
    guard lstat(directory.path, &info) == 0,
      info.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR), info.st_uid == getuid(),
      info.st_mode & 0o777 == 0o700
    else { throw DownloadError("The local service directory is not private.") }
  }

  public static func request(_ request: QueueRequest, at socket: URL) async throws -> QueueResponse
  {
    let connection = NWConnection(to: .unix(path: socket.path), using: .tcp)
    start(connection)
    defer { connection.cancel() }
    try await send(request, through: connection)
    return try await read(QueueResponse.self, from: connection)
  }

  public static func start(_ connection: NWConnection) {
    connection.start(queue: queue)
    queue.asyncAfter(deadline: .now() + 12) { [weak connection] in
      connection?.cancel()
    }
  }

  public static func send<Value: Encodable>(_ value: Value, through connection: NWConnection)
    async throws
  {
    var data = try JSONEncoder().encode(value)
    guard data.count < maxMessageSize else {
      throw DownloadError("The queue response is too large.")
    }
    data.append(10)
    try await withCheckedThrowingContinuation { (reply: CheckedContinuation<Void, Error>) in
      connection.send(
        content: data,
        completion: .contentProcessed { error in
          if let error {
            reply.resume(throwing: error)
          } else {
            reply.resume()
          }
        })
    }
  }

  public static func read<Value: Decodable>(_ type: Value.Type, from connection: NWConnection)
    async throws -> Value
  {
    var message = Data()
    while true {
      let (data, ended) = try await receive(from: connection)
      if let data {
        let newline = data.firstIndex(of: 10)
        let frame = data.prefix(upTo: newline ?? data.endIndex)
        guard message.count + frame.count < maxMessageSize else {
          throw DownloadError("The queue message is too large.")
        }
        message.append(frame)
        if newline != nil {
          return try JSONDecoder().decode(type, from: message)
        }
      }
      if ended { break }
    }
    throw DownloadError("The download service returned an incomplete message.")
  }

  private static func receive(from connection: NWConnection) async throws -> (Data?, Bool) {
    try await withCheckedThrowingContinuation { reply in
      connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) {
        data, _, complete, error in
        if let error {
          reply.resume(throwing: error)
        } else {
          reply.resume(returning: (data, complete))
        }
      }
    }
  }
}
