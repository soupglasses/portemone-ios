// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import SwiftUI

extension View {
  /// Full brightness while the code is on screen.
  func scannerBrightness(_ isActive: Bool) -> some View {
    modifier(ScannerBrightness(isActive: isActive))
  }
}

private struct ScannerBrightness: ViewModifier {
  let isActive: Bool
  @Environment(\.scenePhase) private var scenePhase
  @State private var isOnScreen = false

  private var isScanning: Bool { isActive && isOnScreen && scenePhase == .active }

  func body(content: Content) -> some View {
    content
      .onAppear { isOnScreen = true }
      .onDisappear {
        isOnScreen = false
        BrightnessRamp.shared.restore()
      }
      .onChange(of: isScanning, initial: true) {
        if isScanning { BrightnessRamp.shared.raise() } else { BrightnessRamp.shared.restore() }
      }
      .onChange(of: scenePhase) {
        // Brightness can no longer change once the app is in the background.
        if scenePhase == .background { BrightnessRamp.shared.finish() }
      }
  }
}

/// Moves the brightness in step with the display, and leaves it alone once the person changes it.
private final class BrightnessRamp: NSObject {
  static let shared = BrightnessRamp()

  /// Kept until the screen is back here, so that reopening a card never records a raised value.
  private var original: CGFloat?
  private var start: CGFloat = 0
  private var target: CGFloat = 0
  private var duration: TimeInterval = 0
  private var startTime: TimeInterval?
  private var lastSeen: CGFloat?
  private var link: CADisplayLink?

  private var screen: UIScreen? {
    UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.screen
  }

  func raise() {
    guard let screen else { return }
    if original == nil { original = screen.brightness }
    UIApplication.shared.isIdleTimerDisabled = true
    move(screen, to: 1, over: 0.6)
  }

  func restore() {
    UIApplication.shared.isIdleTimerDisabled = false
    guard let original, let screen else { return }
    guard !wasChangedByPerson(screen) else { return forget() }
    move(screen, to: original, over: 0.3)
  }

  func finish() {
    guard let original, let screen else { return }
    if !wasChangedByPerson(screen) { screen.brightness = original }
    forget()
  }

  private func move(_ screen: UIScreen, to target: CGFloat, over duration: TimeInterval) {
    guard link == nil || self.target != target else { return }
    link?.invalidate()
    start = screen.brightness
    lastSeen = start
    startTime = nil
    self.target = target
    self.duration = duration
    let link = CADisplayLink(target: self, selector: #selector(step))
    link.add(to: .main, forMode: .common)
    self.link = link
  }

  @objc private func step(_ link: CADisplayLink) {
    guard let screen else { return forget() }
    guard !wasChangedByPerson(screen) else { return forget() }
    let begin = startTime ?? link.timestamp
    startTime = begin
    let progress = min(1, (link.targetTimestamp - begin) / duration)
    screen.brightness = start + (target - start) * progress * progress * (3 - 2 * progress)
    // The system rounds what it is given.
    lastSeen = screen.brightness
    if progress == 1 {
      stop()
      if target == original { forget() }
    }
  }

  private func wasChangedByPerson(_ screen: UIScreen) -> Bool {
    lastSeen.map { abs($0 - screen.brightness) > 0.03 } ?? false
  }

  private func stop() {
    link?.invalidate()
    link = nil
  }

  private func forget() {
    stop()
    original = nil
    lastSeen = nil
  }
}
