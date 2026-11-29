// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Barcodes
import Testing

struct CodeProblemTests {
  @Test func `a drawable value has no problem`() {
    #expect(CodeProblem("ABC-123", as: .code39) == nil)
  }

  @Test func `lowercase in Code 39 offers capitals and formats that keep it`() throws {
    let problem = try #require(CodeProblem("abc-123", as: .code39))
    #expect(problem.character == "a")
    #expect(problem.correction == "ABC-123")
    #expect(problem.alternatives.first == .code128)
  }

  @Test func `printed spaces are removed`() throws {
    let problem = try #require(CodeProblem("5901 2341 23457", as: .ean13))
    #expect(problem.correction == "5901234123457")
  }

  @Test func `a number of another format points to it`() throws {
    let problem = try #require(CodeProblem("123456789012", as: .ean13))
    #expect(problem.error == .needsDigits(count: 13))
    #expect(problem.correction == nil)
    #expect(problem.alternatives.first == .upcA)
  }

  @Test func `too few digits are told apart from other mistakes`() throws {
    let short = try #require(CodeProblem("590123", as: .ean13))
    #expect(short.value == "590123")
    #expect(short.format == .ean13)
    #expect(short.hasOnlyDigits)
    #expect(short.missingDigits == 13)

    let long = try #require(CodeProblem("59012341234570", as: .ean13))
    #expect(long.hasOnlyDigits)
    #expect(long.missingDigits == nil)

    for value in ["5901 23", "59012a", "5901\u{662}"] {
      let mixed = try #require(CodeProblem(value, as: .ean13))
      #expect(!mixed.hasOnlyDigits)
      #expect(mixed.missingDigits == nil)
    }

    let mistyped = try #require(CodeProblem("5901234123458", as: .ean13))
    #expect(mistyped.hasOnlyDigits)
    #expect(mistyped.missingDigits == nil)
  }

  @Test func `a mistyped digit is not hidden by another format`() throws {
    let problem = try #require(CodeProblem("5901234123458", as: .ean13))
    #expect(problem.error == .invalidCheckDigit)
    #expect(problem.alternatives.isEmpty)
  }

  @Test func `a too long Data Matrix offers a code that holds it`() throws {
    let problem = try #require(
      CodeProblem(String(repeating: "a", count: 2_100), as: .dataMatrix))
    #expect(problem.error == .tooLong)
    #expect(problem.alternatives.first == .qrCode)
  }

  @Test func `every offered fix can be drawn`() throws {
    for value in [
      "abc", "5901 2341 23457", "12 345", "æøå", "A-1", String(repeating: "x", count: 90),
    ] {
      for format in BarcodeFormat.allCases {
        guard let problem = CodeProblem(value, as: format) else { continue }
        if let correction = problem.correction {
          #expect(CodeProblem(correction, as: format) == nil)
        }
        for other in problem.alternatives { #expect(CodeProblem(value, as: other) == nil) }
      }
    }
  }
}
