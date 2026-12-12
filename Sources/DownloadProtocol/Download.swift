import Foundation

public struct DirectDownload: Sendable {
  public let url: URL

  public init(_ input: String) throws {
    let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard
      value.utf8.count <= 8_192,
      let url = URL(string: value, encodingInvalidCharacters: false),
      let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
      let host = url.host(), !host.isEmpty,
      url.user() == nil, url.password() == nil
    else {
      throw DownloadError("Enter a valid HTTP or HTTPS download link.")
    }
    self.url = url
  }
}

public struct DownloadError: LocalizedError, Sendable {
  public let errorDescription: String?

  public init(_ message: String) {
    errorDescription = message
  }
}

public struct Download: Codable, Sendable {
  public enum Status: String, Codable, Sendable {
    case queued, downloading, completed, failed
  }

  public let id: String
  public let name: String
  public let status: Status
  public let bytesReceived: Int64
  public let totalBytes: Int64
  public let bytesPerSecond: Int64
  public let failure: String?

  public init(
    id: String, name: String, status: Status, bytesReceived: Int64,
    totalBytes: Int64, bytesPerSecond: Int64, failure: String?
  ) {
    self.id = id
    self.name = name
    self.status = status
    self.bytesReceived = bytesReceived
    self.totalBytes = totalBytes
    self.bytesPerSecond = bytesPerSecond
    self.failure = failure
  }
}

public enum QueueRequest: Codable, Sendable {
  case enqueue(String)
  case snapshot
}

public enum QueueResponse: Codable, Sendable {
  case enqueued
  case downloads([Download])
  case failure(String)
}
