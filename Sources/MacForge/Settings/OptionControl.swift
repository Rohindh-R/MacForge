import AppKit
import MacForgeKit
import SwiftUI

/// The control for one feature option, chosen by its kind.
///
/// Every option kind declared in ``FeatureOption/Kind`` renders something. A kind that
/// rendered nothing would be a setting that exists in metadata and nowhere the user
/// can reach.
struct OptionControl: View {
  let option: FeatureOption
  let featureID: FeatureID

  private var store: FeatureOptions {
    FeatureOptions(featureID: featureID)
  }

  var body: some View {
    switch option.kind {
    case let .duration(fallback, choices):
      Picker(option.title, selection: Binding(
        get: { store.integer(option.id, default: fallback) },
        set: { store.setInteger($0, for: option.id) }
      )) {
        ForEach(choices, id: \.self) { seconds in
          Text(Self.durationLabel(seconds)).tag(seconds)
        }
      }
      .pickerStyle(.menu)
      .font(.callout)
      .fixedSize()

    case let .number(fallback, range):
      Stepper(
        "\(option.title): \(store.integer(option.id, default: fallback))",
        value: Binding(
          get: { store.integer(option.id, default: fallback) },
          set: { store.setInteger($0, for: option.id) }
        ),
        in: range
      )
      .font(.callout)
      .fixedSize()

    case let .folder(fallback):
      folder(fallback)
    }
  }

  private func folder(_ fallback: URL?) -> some View {
    let chosen = store.url(option.id) ?? fallback
    return HStack(spacing: 6) {
      Text("\(option.title):")
      // The last path component rather than the whole path, which is long enough to
      // push the card's controls off the edge.
      Text(chosen?.lastPathComponent ?? "None")
        .foregroundStyle(.secondary)
      Button("Choose…") {
        if let picked = Self.chooseFolder(startingAt: chosen) {
          store.setURL(picked, for: option.id)
        }
      }
      .buttonStyle(.link)
    }
    .font(.callout)
  }

  private static func chooseFolder(startingAt current: URL?) -> URL? {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = false
    panel.directoryURL = current
    panel.prompt = "Choose"

    guard panel.runModal() == .OK else {
      return nil
    }
    return panel.url
  }

  private static func durationLabel(_ seconds: Int) -> String {
    let formatter = DateComponentsFormatter()
    formatter.allowedUnits = [.hour, .minute, .second]
    formatter.unitsStyle = .full
    return formatter.string(from: TimeInterval(seconds)) ?? "\(seconds)s"
  }
}
