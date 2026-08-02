import Foundation

/// Runs short-lived command line tools.
///
/// A handful of system changes have no API at all and are only reachable through a
/// binary — restarting the Dock, sleeping the displays. Confined here so those calls
/// are auditable in one file rather than scattered across features.
public enum Shell {
  /// Runs an executable and waits for it to finish.
  ///
  /// - Parameters:
  ///   - path: Absolute path to the executable. Deliberately not resolved via `PATH`,
  ///     so a `PATH` entry cannot change which binary MacForge runs.
  ///   - arguments: Arguments passed verbatim; no shell is involved, so nothing is
  ///     word-split or glob-expanded.
  /// - Throws: ``FeatureError/failed(reason:)`` if it could not launch or exited
  ///   non-zero.
  @discardableResult
  public static func run(_ path: String, _ arguments: [String] = []) throws -> String {
    guard FileManager.default.isExecutableFile(atPath: path) else {
      throw FeatureError.unsupported(reason: "\(path) is not available on this Mac.")
    }

    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments

    let output = Pipe()
    process.standardOutput = output
    process.standardError = output

    do {
      try process.run()
    } catch {
      throw FeatureError.failed(reason: "Could not run \(path): \(error.localizedDescription)")
    }

    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()

    // Output that is not valid UTF-8 becomes empty; the exit-status fallback below
    // still produces a usable message.
    let text = (String(bytes: data, encoding: .utf8) ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)

    guard process.terminationStatus == 0 else {
      let detail = text.isEmpty ? "exit status \(process.terminationStatus)" : text
      throw FeatureError
        .failed(reason: "\(URL(fileURLWithPath: path).lastPathComponent): \(detail)")
    }

    return text
  }

  /// Restarts an app by name, which is how most `defaults` changes to system apps
  /// are picked up.
  public static func restart(_ processName: String) throws {
    // killall exits 1 when nothing matched. That is not a failure here: it just means
    // the app was not running, and it will read the new preference when it next starts.
    do {
      try run("/usr/bin/killall", [processName])
    } catch let error as FeatureError {
      guard case let .failed(reason) = error, reason.contains("No matching processes") else {
        throw error
      }
    }
  }
}
