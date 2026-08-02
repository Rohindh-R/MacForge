import Foundation

/// `UTIL-18` — Clear the DNS cache.
///
/// Both halves need root, so this asks for an administrator password. Flushing the
/// cache without also signalling `mDNSResponder` leaves stale answers in the resolver,
/// so the two run together or not at all.
@MainActor
public final class FlushDNSCache: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "UTIL-18",
    title: "Flush the DNS cache",
    blurb: "Clears cached DNS answers. Asks for your administrator password.",
    category: .utilities,
    permissions: [.automation]
  )

  private static let source = """
  do shell script "dscacheutil -flushcache; killall -HUP mDNSResponder" \
  with administrator privileges
  """

  public init() {}

  public func perform() async throws {
    do {
      try AppleScriptRunner.run(Self.source)
    } catch let error as FeatureError {
      // -128 is "user cancelled", which reaches us as a generic failure. Cancelling a
      // password prompt is a choice, not an error worth reporting.
      if case let .failed(reason) = error, reason.contains("-128") || reason.contains("cancel") {
        return
      }
      throw error
    }
  }
}
