// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import CardKit
import Cards
import SwiftUI
import WidgetKit

@main
struct PortemoneWidgets: WidgetBundle {
  var body: some Widget { CardLiveActivity() }
}

struct CardLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: CardActivity.self) { context in
      let face = context.attributes.face(of: context.state)
      CardFace(face)
        .activityBackgroundTint(Color(face.background))
        .activitySystemActionForegroundColor(Color(face.foreground))
        .widgetURL(CardLink.url(for: context.attributes.cardID))
    } dynamicIsland: { context in
      let face = context.attributes.face(of: context.state)
      return DynamicIsland {
        DynamicIslandExpandedRegion(.trailing) {
          if face.format.isSquare {
            SquareLayout {
              BarcodeView(face.value, format: face.format, quietModules: 3)
                .background(.white, in: ContainerRelativeShape())
            }
            .padding(.vertical, 4.5)
            .padding(.trailing, 4)
          }
        }
        .contentMargins([.top, .bottom, .trailing], 10)
        DynamicIslandExpandedRegion(.leading) {
          if face.format.isSquare {
            VStack(alignment: .leading, spacing: 8) {
              LogoTile(face: face, size: 52)
              IslandTitle(face.name, size: 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.leading, 10)
          } else {
            HStack(spacing: 6) {
              LogoTile(face: face, size: 28)
              IslandTitle(face.name, size: 13.6)
            }
            .frame(height: 36)
            // The system rounds the region's corner more than the tile's, and would cut into it.
            .padding(.leading, 26)
          }
        }
        .contentMargins([.top, .bottom, .leading], 10)
        DynamicIslandExpandedRegion(.bottom) {
          if !face.format.isSquare, face.format != .none {
            BarcodeView(face.value, format: face.format)
              .frame(height: 70)
              .padding(.vertical, 8)
              .background(.white, in: ContainerRelativeShape())
          }
        }
        .contentMargins([.horizontal, .bottom], 15)
      } compactLeading: {
        IslandLogo(face: face)
      } compactTrailing: {
        Image(systemName: face.format.isSquare ? "qrcode" : "barcode")
          .font(.system(size: 13, weight: .medium))
          .frame(width: 22, height: 22)
          .accessibilityHidden(true)
      } minimal: {
        IslandLogo(face: face)
      }
      .widgetURL(CardLink.url(for: context.attributes.cardID))
    }
  }
}

private struct IslandTitle: View {
  let name: String
  let size: CGFloat

  init(_ name: String, size: CGFloat) {
    self.name = name
    self.size = size
  }

  var body: some View {
    Text(name)
      .font(.system(size: size, weight: .semibold))
      .foregroundStyle(.white)
      .lineLimit(2)
      .minimumScaleFactor(0.75)
  }
}

private struct IslandLogo: View {
  let face: FaceContent

  var body: some View {
    Group {
      if face.logo == nil {
        Image(systemName: "creditcard.fill")
      } else {
        LogoTile(face: face, size: 22, maxWidth: 22)
      }
    }
    .accessibilityElement()
    .accessibilityLabel(face.name)
  }
}

/// The Island is black, and the logo is drawn for the card's color, so it sits on a piece of it.
private struct LogoTile: View {
  let face: FaceContent
  let size: CGFloat
  var maxWidth: CGFloat = .infinity

  var body: some View {
    let inset = size / 8
    LogoView(data: face.logo, size: size - 2 * inset, maxWidth: maxWidth - 2 * inset)
      .padding(inset)
      .frame(minWidth: size, minHeight: size)
      .background(Color(face.background), in: .rect(cornerRadius: size / 4, style: .continuous))
  }
}

private struct SquareLayout: Layout {
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    // The region is as wide as the space beside the camera; the Island is at most 160 pt tall.
    let side = min(proposal.width ?? 107, 128)
    return CGSize(width: side, height: side)
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
  }
}
