import Darwin
import Foundation

public struct DirectDownload: Sendable {
  public let url: URL

  public init(_ input: String) throws {
    let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard
      value.utf8.count <= 8_192,
      let separator = value.firstIndex(of: ":"),
      ["http", "https"].contains(value[..<separator].lowercased()),
      let url = URL(
        string: value[..<separator].lowercased() + value[separator...],
        encodingInvalidCharacters: false),
      let host = url.host(), !host.isEmpty, Self.isValidHost(host),
      url.port.map({ (1...65535).contains($0) }) ?? true,
      url.user() == nil, url.password() == nil
    else {
      throw DownloadError("Enter a valid HTTP or HTTPS download link.")
    }
    self.url = url
  }

  private static func isValidHost(_ host: String) -> Bool {
    guard host.contains(":") else { return true }
    let scopedAddress = host.components(separatedBy: "%25")
    guard scopedAddress.count == 1 || (scopedAddress.count == 2 && !scopedAddress[1].isEmpty)
    else { return false }
    var address = in6_addr()
    return inet_pton(AF_INET6, scopedAddress[0], &address) == 1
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
