// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Geofencing
import SwiftUI
import UserNotifications

struct SettingsView: View {
  @Environment(ArrivalMonitor.self) private var arrivals
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @Environment(\.scenePhase) private var scenePhase
  @State private var isSlow = false
  @State private var hasNotifications = true
  @State private var hasLocationServices = true
  @State private var isLocationMissing = false

  var body: some View {
    NavigationStack {
      Form {
        Section {
          Toggle(isOn: automatic) {
            LabeledContent("Automatic cards") {
              if isSlow { ProgressView().transition(.opacity) }
            }
          }
          .disabled(isSlow)
          .task(id: isChanging) {
            // A change that is done at once would only flicker.
            if isChanging { try? await Task.sleep(for: .milliseconds(400)) }
            if !Task.isCancelled { withAnimation { isSlow = isChanging } }
          }
        } footer: {
          Text("Shows the right card on the Lock Screen when you reach a saved store.")
        }
        if arrivals.status == .on {
          if needsAccess { access }
          if arrivals.isUnderHighPressure {
            Section {
              Label("High pressure", systemImage: "gauge.with.dots.needle.67percent")
                .foregroundStyle(.orange)
            } footer: {
              Text(
                "You have many stores close together, so Portemoné often has to choose new ones to watch. Cards may appear late. Removing stores you do not visit helps."
              )
            }
          }
        }
        Section("Privacy") {
          Text(
            "Cards and store matching stay on this iPhone. Maps and store searches use Apple Maps, which receives what you search for. Notifications and Live Activities show your card's code on the Lock Screen."
          )
          .font(.footnote)
          .foregroundStyle(.secondary)
        }
        Section {
          ShareLink(item: diagnostics, preview: SharePreview("Portemoné diagnostics")) {
            Label("Share diagnostics", systemImage: "square.and.arrow.up")
          }
        } footer: {
          Text("Crash reports and events, without your cards, codes, stores or location.")
        }
        Section {
          NavigationLink("Open source licenses") { LicensesView() }
          LabeledContent("Version", value: Diagnostics.version)
        }
      }
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done", systemImage: "checkmark", role: .confirm) { dismiss() }
            .tint(.brandFill)
        }
      }
      .task(id: scenePhase) { await readAccess() }
      .alert("Your location was not found", isPresented: $isLocationMissing) {
      } message: {
        Text("Automatic cards start from where you are. Try again outdoors or near a window.")
      }
    }
    .animation(.default, value: arrivals.status)
    .animation(.default, value: needsAccess)
  }

  private var needsAccess: Bool { !arrivals.canMonitor || !hasNotifications }

  /// Only what is missing, and it goes away once it is allowed.
  private var access: some View {
    Section {
      if arrivals.authorization != .authorizedAlways {
        missing("Location", "Set to Always", systemImage: "location.fill")
      }
      if !arrivals.isPrecise {
        missing("Precise Location", "Turn on", systemImage: "scope")
      }
      if !hasNotifications {
        missing("Notifications", "Allow", systemImage: "bell.badge.fill")
      }
      Button("Open Settings") {
        let page =
          arrivals.canMonitor
          ? UIApplication.openNotificationSettingsURLString : UIApplication.openSettingsURLString
        if let url = URL(string: page) { openURL(url) }
      }
    } header: {
      Text("Needs access")
    } footer: {
      if arrivals.canMonitor {
        Text("Without notifications, cards do not appear until you open Portemoné.")
      } else if !hasLocationServices {
        Text(
          "Location Services is off for this iPhone. Turn it on in Settings, under Privacy & Security."
        )
      } else if arrivals.authorization == .restricted {
        Text("Location is restricted on this iPhone, for example by Screen Time.")
      } else {
        Text("Automatic cards start by themselves once you have allowed this.")
      }
    }
  }

  private func missing(
    _ title: LocalizedStringKey, _ remedy: LocalizedStringKey, systemImage: String
  ) -> some View {
    LabeledContent {
      Text(remedy)
    } label: {
      Label {
        Text(title)
      } icon: {
        Image(systemName: systemImage).foregroundStyle(.orange)
      }
    }
  }

  private var diagnostics: DiagnosticsFile {
    DiagnosticsFile(state: [
      "Automatic cards: \(arrivals.status)",
      "Location: \(arrivals.authorization.rawValue), precise: \(arrivals.isPrecise)",
      "Location Services: \(hasLocationServices), notifications: \(hasNotifications)",
      "Live Activities: \(CardActivities.areAllowed)",
    ])
  }

  private var isChanging: Bool {
    arrivals.status == .turningOn || arrivals.status == .turningOff
  }

  /// Shows what was asked for while it changes, and what is true after.
  private var automatic: Binding<Bool> {
    Binding {
      arrivals.isWatching
    } set: { isOn in
      Task {
        do {
          if isOn { try await arrivals.turnOn() } else { await arrivals.turnOff() }
        } catch {
          isLocationMissing = true
        }
        await readAccess()
      }
    }
  }

  private func readAccess() async {
    arrivals.readAuthorization()
    hasLocationServices = await ArrivalMonitor.areLocationServicesOn()
    hasNotifications = await CardNotifier().authorization() == .authorized
  }
}
