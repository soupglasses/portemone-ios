// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import SwiftUI

struct LicensesView: View {
  @State private var apache = ""

  var body: some View {
    List {
      Section("ZXing") {
        Text(
          "The Aztec layout, the Data Matrix placement and the PDF417 patterns are adapted from ZXing, rewritten in Swift."
        )
        Text(
          "Copyright ZXing authors. Copyright 2006 Jeremias Maerki. Licensed under the Apache License, Version 2.0."
        )
        Text(Self.notice)
      }
      Section {
        NavigationLink("Apache License, Version 2.0") {
          ScrollView {
            Text(apache).font(.footnote).textSelection(.enabled).padding(20)
          }
          .navigationTitle("Apache License 2.0")
          .navigationBarTitleDisplayMode(.inline)
        }
      }
    }
    .font(.footnote)
    .navigationTitle("Open source licenses")
    .navigationBarTitleDisplayMode(.inline)
    .task {
      guard let url = Bundle.resources.url(forResource: "Apache-2.0", withExtension: "txt") else {
        return
      }
      apache = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }
  }

  /// The part of ZXing's NOTICE file that covers the adapted code.
  private static let notice = """
    NOTICES FOR BARCODE4J

    Barcode4J
    Copyright 2002-2010 Jeremias Märki
    Copyright 2005-2006 Dietmar Bürkle

    Portions of this software were contributed under section 5 of the Apache License. \
    Contributors are listed under:
    http://barcode4j.sourceforge.net/contributors.html
    """
}

extension Bundle {
  static var resources: Bundle {
    #if SWIFT_PACKAGE
      .module
    #else
      .main
    #endif
  }
}
