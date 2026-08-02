import KeyboardShortcuts
import MacForgeKit
import SwiftUI

/// One feature, as a card.
///
/// A card rather than a list row because a feature is not one line: it has a name, an
/// explanation, sometimes settings of its own, sometimes a warning. Giving each one its
/// own surface keeps those from running together down the page.
struct FeatureCard: View {
  let macForge: MacForge
  let metadata: FeatureMetadata
  let prompter: PermissionPrompter

  /// Whether the list this card sits in mixes categories.
  ///
  /// Inside a single category every card would carry the same glyph, and a column of
  /// identical icons is decoration rather than information.
  let showsCategoryIcon: Bool
  let onRun: (FeatureID) -> Void

  @State private var isHovering = false

  private var isAction: Bool {
    macForge.registry.actions[metadata.id] != nil
  }

  private var isEnabled: Bool {
    macForge.features.isEnabled(metadata.id)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      header

      if let failure = macForge.features.activationFailures[metadata.id] {
        FailureNotice(failure: failure, prompter: prompter, features: macForge.features)
      }

      // Settings belong to a feature that is on. Showing them otherwise is asking
      // about something that is not happening.
      if !metadata.options.isEmpty, isEnabled || isAction {
        Divider().opacity(0.5)
        VStack(alignment: .leading, spacing: 8) {
          ForEach(metadata.options) { option in
            OptionControl(option: option, featureID: metadata.id)
          }
        }
      }
    }
    .padding(14)
    .background {
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(.background.secondary)
        .overlay {
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(isEnabled ? Color.accentColor.opacity(0.45) : .clear, lineWidth: 1)
        }
        .shadow(
          color: .black.opacity(isHovering ? 0.10 : 0.04),
          radius: isHovering ? 7 : 3,
          y: isHovering ? 3 : 1
        )
    }
    .animation(.easeOut(duration: 0.15), value: isHovering)
    .animation(.easeOut(duration: 0.15), value: isEnabled)
    .onHover { isHovering = $0 }
  }

  private var header: some View {
    HStack(alignment: .top, spacing: 12) {
      if showsCategoryIcon {
        Image(systemName: metadata.category.symbol)
          .font(.system(size: 15))
          .foregroundStyle(
            isEnabled ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary)
          )
          .frame(width: 22, height: 22)
          .padding(.top, 1)
          .help(metadata.category.title)
      }

      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 6) {
          Text(metadata.title)
            .font(.body.weight(.medium))
          ForEach(badges, id: \.self) { Badge(tag: $0) }
        }
        Text(metadata.blurb)
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }

      Spacer(minLength: 8)

      control
    }
  }

  /// Tags that say something about the feature rather than gather a set of them.
  private var badges: [FeatureTag] {
    [.fragile, .beta].filter { metadata.tags.contains($0) }
  }

  @ViewBuilder
  private var control: some View {
    if isAction {
      HStack(spacing: 8) {
        KeyboardShortcuts.Recorder("", name: .feature(metadata.id))
        Button("Run") { onRun(metadata.id) }
          .buttonStyle(.bordered)
          .controlSize(.small)
      }
    } else {
      Toggle("", isOn: Binding(
        get: { macForge.features.isEnabled(metadata.id) },
        set: { isOn in
          macForge.features.setEnabled(isOn, for: metadata.id)
          // Switching something on is the moment its permission becomes needed, and
          // the moment the reason for asking is obvious.
          if isOn {
            prompter.promptIfNeeded(for: metadata.id, in: macForge.features)
          }
        }
      ))
      .labelsHidden()
      .toggleStyle(.switch)
      .controlSize(.small)
    }
  }
}

/// A small pill marking a feature as fragile or beta.
private struct Badge: View {
  let tag: FeatureTag

  var body: some View {
    Text(tag.title)
      .font(.caption2.weight(.medium))
      .padding(.horizontal, 6)
      .padding(.vertical, 2)
      .background(tint.opacity(0.15), in: Capsule())
      .foregroundStyle(tint)
      .help(explanation)
  }

  private var tint: Color {
    tag == .fragile ? .orange : .blue
  }

  private var explanation: String {
    switch tag {
    case .fragile: "Relies on undocumented macOS behaviour and may stop working after an update."
    case .beta: "Not yet considered stable."
    default: ""
    }
  }
}

/// Why a feature did not switch on, and what to do about it.
struct FailureNotice: View {
  let failure: FeatureError
  let prompter: PermissionPrompter
  let features: FeatureManager

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Image(systemName: "exclamationmark.triangle.fill")
        .foregroundStyle(.orange)
      Text(failure.localizedDescription)
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)

      // A missing permission is the one failure that can be fixed from here. Pressing
      // this is a deliberate second ask, so it re-opens the pane even after macOS has
      // used up its own one-time prompt.
      if case let .missingPermission(permission) = failure {
        Button("Open Settings") { prompter.request(permission, then: features) }
          .buttonStyle(.link)
          .font(.callout)
      }
      Spacer(minLength: 0)
    }
    .padding(10)
    .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
  }
}
