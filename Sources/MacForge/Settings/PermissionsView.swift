import MacForgeKit
import SwiftUI

/// Every permission MacForge can use, what it is for, and whether it has been given.
///
/// Exists because the alternative is discovering the requirement one failed toggle at a
/// time, and because "System Settings says granted, MacForge says not" needs somewhere
/// to be explained.
struct PermissionsView: View {
  let macForge: MacForge
  let prompter: PermissionPrompter

  private let checker = SystemPermissionChecker()

  /// Bumped when the app comes back to the front, to re-read the status dots.
  @State private var revision = 0

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 10) {
        ForEach(ordered, id: \.self) { permission in
          row(permission)
        }
        rebuildNote
      }
      .padding(20)
      .frame(maxWidth: 760, alignment: .leading)
      .frame(maxWidth: .infinity, alignment: .center)
    }
    .background(.background)
    .navigationTitle("Permissions")
    .navigationSubtitle(subtitle)
    .onReceive(
      NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
    ) { _ in
      revision += 1
    }
  }

  /// The ones MacForge can check come first: they are the ones with a real answer.
  private var ordered: [Permission] {
    Permission.allCases.sorted {
      $0.isCheckable == $1.isCheckable ? $0.title < $1.title : $0.isCheckable
    }
  }

  private var subtitle: String {
    let checkable = ordered.filter(\.isCheckable)
    let granted = checkable.filter { isGranted($0) }.count
    return "\(granted) of \(checkable.count) granted"
  }

  private func isGranted(_ permission: Permission) -> Bool {
    _ = revision
    return checker.isGranted(permission)
  }

  private func row(_ permission: Permission) -> some View {
    let granted = permission.isCheckable && isGranted(permission)
    let count = featureCount(permission)

    return HStack(alignment: .top, spacing: 12) {
      status(permission, granted: granted)

      VStack(alignment: .leading, spacing: 3) {
        Text(permission.title)
          .font(.body.weight(.medium))
        Text(permission.rationale)
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        if count > 0 {
          Text(count == 1 ? "1 feature needs it" : "\(count) features need it")
            .font(.caption)
            .foregroundStyle(.tertiary)
        }
      }

      Spacer(minLength: 8)

      // Granting is a one-way trip to System Settings, so an already-granted permission
      // offers nothing to press. Revoking is done there, not here.
      if !granted {
        Button(permission.isCheckable ? "Grant…" : "Open Settings…") {
          prompter.request(permission, then: macForge.features)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
      }
    }
    .padding(14)
    .background {
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(.background.secondary)
    }
  }

  private func status(_ permission: Permission, granted: Bool) -> some View {
    Group {
      if !permission.isCheckable {
        Image(systemName: "questionmark.circle")
          .foregroundStyle(.tertiary)
          .help("macOS offers no way to check this without side effects.")
      } else if granted {
        Image(systemName: "checkmark.circle.fill")
          .foregroundStyle(.green)
      } else {
        Image(systemName: "circle.dashed")
          .foregroundStyle(.orange)
      }
    }
    .font(.system(size: 15))
    .frame(width: 22, height: 22)
    .padding(.top, 1)
  }

  /// How many registered features declare this permission.
  private func featureCount(_ permission: Permission) -> Int {
    macForge.registry.allMetadata.filter { $0.permissions.contains(permission) }.count
  }

  /// The explanation for the one confusing case.
  ///
  /// macOS records the app's code signature when a permission is granted and compares
  /// it every time. A build signed on this Mac gets a new signature each time it is
  /// rebuilt, so the tick stays in System Settings while the app is refused. There is
  /// nothing MacForge can do about it, but being told beats concluding it is broken.
  private var rebuildNote: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Image(systemName: "info.circle")
        .foregroundStyle(.secondary)
      VStack(alignment: .leading, spacing: 4) {
        Text("Already granted, still refused?")
          .font(.callout.weight(.medium))
        Text(
          "macOS remembers which version of an app you trusted. A build compiled on "
            + "this Mac changes every time it is rebuilt, so the tick stays in System "
            + "Settings while the new build is turned away. Remove MacForge from the "
            + "list with the − button, then add it again."
        )
        .font(.callout)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(14)
    .background {
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(.background.secondary)
    }
  }
}
