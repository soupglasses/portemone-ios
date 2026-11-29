// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Foundation

/// The files of an untrusted ZIP archive, read into memory within fixed limits.
struct PassArchive {
  static let maximumPackageSize = 8 << 20
  static let maximumExpandedSize = 16 << 20
  static let maximumFileSize = 2 << 20
  static let maximumTextSize = 256 << 10
  static let maximumEntries = 128

  let files: [String: Data]

  init(_ data: Data) throws(PassImportError) {
    guard data.count <= Self.maximumPackageSize else { throw .packageTooLarge }
    let reader = ByteReader(bytes: Array(data))
    let directory = try Self.directory(in: reader)
    guard directory.count <= Self.maximumEntries else { throw .tooManyFiles }

    var files: [String: Data] = [:]
    var expanded = 0
    var offset = directory.offset
    for _ in 0..<directory.count {
      let entry = try Entry(reader, at: offset, limit: directory.end)
      offset = entry.end
      let name = try Self.path(entry.name)
      let isDirectory = name.utf8.last == UInt8(ascii: "/")
      if isDirectory, entry.size > 0 { throw .directoryNotEmpty }
      guard files[name] == nil else { throw .duplicateFile }
      let limit =
        name.hasSuffix(".json") || name.hasSuffix(".strings")
        ? Self.maximumTextSize : Self.maximumFileSize
      expanded += entry.size
      guard entry.size <= limit, expanded <= Self.maximumExpandedSize else {
        throw .expandsTooLarge
      }
      let content = try entry.content(reader, before: directory.offset)
      if !isDirectory { files[name] = Data(content) }
    }
    guard offset == directory.end else { throw .damagedArchive }
    self.files = files
  }

  private static func directory(
    in reader: ByteReader
  ) throws(PassImportError) -> (offset: Int, end: Int, count: Int) {
    let length = 22
    let last = reader.bytes.count - length
    guard last >= 0 else { throw .damagedArchive }
    for end in stride(from: last, through: max(last - 0xFFFF, 0), by: -1) {
      guard try reader.long(end) == 0x0605_4B50,
        try reader.short(end + 20) == last - end
      else { continue }
      let count = try reader.short(end + 10)
      let offset = try reader.long(end + 16)
      guard count != 0xFFFF, offset != 0xFFFF_FFFF,
        try reader.short(end + 4) == 0, try reader.short(end + 6) == 0
      else { throw .unsupportedArchive }
      guard try reader.short(end + 8) == count, offset + (try reader.long(end + 12)) == end
      else { throw .damagedArchive }
      return (offset, end, count)
    }
    throw .damagedArchive
  }

  private static func path(_ bytes: ArraySlice<UInt8>) throws(PassImportError) -> String {
    let components = bytes.split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false)
    guard let first = bytes.first, first != UInt8(ascii: "/"),
      !bytes.contains(UInt8(ascii: "\\")),
      !components.contains(where: { $0.elementsEqual(".".utf8) || $0.elementsEqual("..".utf8) }),
      let path = String(bytes: bytes, encoding: .utf8)
    else { throw .invalidPath }
    return path
  }
}

private struct Entry {
  let name: ArraySlice<UInt8>
  let flags: Int
  let method: Int
  let checksum: Int
  let compressedSize: Int
  let size: Int
  let header: Int
  let end: Int

  init(_ reader: ByteReader, at offset: Int, limit: Int) throws(PassImportError) {
    guard try reader.long(offset) == 0x0201_4B50 else { throw .damagedArchive }
    flags = try reader.short(offset + 8)
    method = try reader.short(offset + 10)
    checksum = try reader.long(offset + 16)
    compressedSize = try reader.long(offset + 20)
    size = try reader.long(offset + 24)
    header = try reader.long(offset + 42)
    let nameLength = try reader.short(offset + 28)
    name = try reader.slice(offset + 46, count: nameLength)
    end =
      offset + 46 + nameLength + (try reader.short(offset + 30)) + (try reader.short(offset + 32))
    guard end <= limit else { throw .damagedArchive }
    // Encryption, patched data, and the ZIP64 size markers.
    guard flags & 0x2061 == 0, ![compressedSize, size, header].contains(0xFFFF_FFFF),
      method == 0 || method == 8
    else { throw .unsupportedArchive }
  }

  func content(_ reader: ByteReader, before limit: Int) throws(PassImportError) -> [UInt8] {
    let nameLength = try reader.short(header + 26)
    guard try reader.long(header) == 0x0403_4B50,
      try reader.short(header + 6) == flags,
      try reader.short(header + 8) == method,
      try reader.slice(header + 30, count: nameLength) == name
    else { throw .damagedArchive }
    // Bit 3 leaves these to a descriptor after the data, with zeroes here.
    if flags & 8 == 0 {
      guard try reader.long(header + 14) == checksum,
        try reader.long(header + 18) == compressedSize,
        try reader.long(header + 22) == size
      else { throw .damagedArchive }
    }
    let start = header + 30 + nameLength + (try reader.short(header + 28))
    guard start + compressedSize <= limit else { throw .damagedArchive }
    let compressed = try reader.slice(start, count: compressedSize)
    let content: [UInt8]
    if method == 0 {
      content = Array(compressed)
    } else {
      var inflater = Inflater(input: compressed, size: size)
      content = try inflater.inflate()
    }
    guard content.count == size, Int(CRC32.checksum(content)) == checksum else {
      throw .damagedArchive
    }
    return content
  }
}

private struct ByteReader {
  let bytes: [UInt8]

  func short(_ offset: Int) throws(PassImportError) -> Int {
    guard offset + 2 <= bytes.count else { throw .damagedArchive }
    return Int(bytes[offset]) | Int(bytes[offset + 1]) << 8
  }

  func long(_ offset: Int) throws(PassImportError) -> Int {
    try short(offset) | short(offset + 2) << 16
  }

  func slice(_ offset: Int, count: Int) throws(PassImportError) -> ArraySlice<UInt8> {
    guard offset + count <= bytes.count else { throw .damagedArchive }
    return bytes[offset..<offset + count]
  }
}

private enum CRC32 {
  private static let table = (0..<256).map { index in
    (0..<8).reduce(UInt32(index)) { value, _ in
      value & 1 == 1 ? 0xEDB8_8320 ^ value >> 1 : value >> 1
    }
  }

  static func checksum(_ bytes: [UInt8]) -> UInt32 {
    let table = table
    var value = UInt32.max
    for byte in bytes {
      value = table[Int(UInt8(truncatingIfNeeded: value) ^ byte)] ^ value >> 8
    }
    return ~value
  }
}

/// DEFLATE (RFC 1951) for data whose expanded size is known.
struct Inflater {
  private let input: ArraySlice<UInt8>
  private let size: Int
  private var position: Int
  private var bits = 0
  private var bitCount = 0
  private var output: [UInt8] = []

  init(input: ArraySlice<UInt8>, size: Int) {
    self.input = input
    self.size = size
    position = input.startIndex
    output.reserveCapacity(size)
  }

  mutating func inflate() throws(PassImportError) -> [UInt8] {
    var isLast = false
    while !isLast {
      isLast = try take(1) == 1
      switch try take(2) {
      case 0: try copyStored()
      case 1: try expand(literals: Self.fixedLiterals, distances: Self.fixedDistances)
      case 2:
        let (literals, distances) = try readTables()
        try expand(literals: literals, distances: distances)
      default: throw .damagedArchive
      }
    }
    guard position == input.endIndex else { throw .damagedArchive }
    return output
  }

  private mutating func take(_ count: Int) throws(PassImportError) -> Int {
    while bitCount < count {
      guard position < input.endIndex else { throw .damagedArchive }
      bits |= Int(input[position]) << bitCount
      position += 1
      bitCount += 8
    }
    defer {
      bits >>= count
      bitCount -= count
    }
    return bits & (1 << count - 1)
  }

  private mutating func copyStored() throws(PassImportError) {
    bits = 0
    bitCount = 0
    let length = try take(16)
    guard try take(16) == ~length & 0xFFFF,
      position + length <= input.endIndex, output.count + length <= size
    else { throw .damagedArchive }
    output += input[position..<position + length]
    position += length
  }

  private mutating func symbol(_ table: Huffman) throws(PassImportError) -> Int {
    var code = 0
    var first = 0
    var index = 0
    for length in 1...15 {
      code |= try take(1)
      let count = table.counts[length]
      if code - count < first { return table.symbols[index + code - first] }
      index += count
      first = (first + count) << 1
      code <<= 1
    }
    throw .damagedArchive
  }

  private mutating func expand(
    literals: Huffman, distances: Huffman
  ) throws(PassImportError) {
    while true {
      let symbol = try symbol(literals)
      if symbol == 256 { return }
      if symbol < 256 {
        guard output.count < size else { throw .damagedArchive }
        output.append(UInt8(symbol))
        continue
      }
      guard symbol <= 285 else { throw .damagedArchive }
      let (lengthBase, lengthBits) = Self.lengths[symbol - 257]
      let length = lengthBase + (try take(lengthBits))
      let code = try self.symbol(distances)
      guard code < 30 else { throw .damagedArchive }
      let (distanceBase, distanceBits) = Self.distances[code]
      let distance = distanceBase + (try take(distanceBits))
      guard distance <= output.count, output.count + length <= size else {
        throw .damagedArchive
      }
      for _ in 0..<length { output.append(output[output.count - distance]) }
    }
  }

  private mutating func readTables() throws(PassImportError) -> (Huffman, Huffman) {
    let literalCount = try take(5) + 257
    let distanceCount = try take(5) + 1
    let codeCount = try take(4) + 4
    guard literalCount <= 286, distanceCount <= 30 else { throw .damagedArchive }

    var codeLengths = Array(repeating: 0, count: 19)
    for index in Self.codeOrder.prefix(codeCount) { codeLengths[index] = try take(3) }
    guard let codes = Huffman(lengths: codeLengths) else { throw .damagedArchive }

    let total = literalCount + distanceCount
    var lengths: [Int] = []
    while lengths.count < total {
      switch try symbol(codes) {
      case 16:
        guard let previous = lengths.last else { throw .damagedArchive }
        lengths += Array(repeating: previous, count: try take(2) + 3)
      case 17: lengths += Array(repeating: 0, count: try take(3) + 3)
      case 18: lengths += Array(repeating: 0, count: try take(7) + 11)
      case let length: lengths.append(length)
      }
    }
    guard lengths.count == total, lengths[256] != 0,
      let literals = Huffman(lengths: lengths[..<literalCount], allowsSingleCode: true),
      let distances = Huffman(lengths: lengths[literalCount...], allowsSingleCode: true)
    else { throw .damagedArchive }
    return (literals, distances)
  }

  private static let fixedLiterals = Huffman(
    lengths: Array(repeating: 8, count: 144) + Array(repeating: 9, count: 112)
      + Array(repeating: 7, count: 24) + Array(repeating: 8, count: 8))!
  private static let fixedDistances = Huffman(lengths: Array(repeating: 5, count: 32))!
  private static let codeOrder = [
    16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15,
  ]
  private static let lengths: [(Int, Int)] = {
    var base = 3
    return (0..<28).map { index in
      let extra = index < 8 ? 0 : index / 4 - 1
      defer { base += 1 << extra }
      return (base, extra)
    } + [(258, 0)]
  }()
  private static let distances: [(Int, Int)] = {
    var base = 1
    return (0..<30).map { index in
      let extra = index < 4 ? 0 : index / 2 - 1
      defer { base += 1 << extra }
      return (base, extra)
    }
  }()
}

private struct Huffman {
  private(set) var counts = Array(repeating: 0, count: 16)
  let symbols: [Int]

  init?(lengths: some Collection<Int>, allowsSingleCode: Bool = false) {
    for length in lengths { counts[length] += 1 }
    counts[0] = 0
    symbols = lengths.enumerated().filter { $0.element > 0 }
      .sorted { ($0.element, $0.offset) < ($1.element, $1.offset) }
      .map(\.offset)
    var unused = 1
    for count in counts.dropFirst() {
      unused = unused << 1 - count
      guard unused >= 0 else { return nil }
    }
    let isSingle = symbols.count == counts[1] && symbols.count <= 1
    guard unused == 0 || allowsSingleCode && isSingle else { return nil }
  }
}
