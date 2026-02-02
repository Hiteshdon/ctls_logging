import 'dart:typed_data';

/// Block file header containing metadata and column offsets.
///
/// Each CTLS block file begins with a 256-byte header containing format
/// identification, version information, entry count, and byte offsets for
/// each columnar section. This allows fast seeking to specific columns
/// without parsing the entire file.
///
/// ## Structure
///
/// - Magic number (4 bytes): 'CTLS' in ASCII (0x43544C53)
/// - Schema version (4 bytes): Format version for evolution
/// - Entry count (4 bytes): Number of log entries
/// - Column offsets (20 bytes): Byte positions of each column
/// - Checksum (4 bytes): CRC32 of block (optional)
/// - Reserved (220 bytes): For future use
///
/// The header enables zero-copy reading by providing direct access to
/// column data without deserialization overhead.
class CTLSBlockHeader {
  /// Fixed size of the header in bytes.
  ///
  /// All CTLS block files start with exactly 256 bytes of header data.
  static const int headerSize = 256;

  /// Magic number identifying the CTLS format.
  ///
  /// Value: 0x43544C53 ('CTLS' in ASCII)
  /// Used to verify file format before parsing.
  static const int magicNumber = 0x43544C53;

  /// Current schema version of the CTLS format.
  ///
  /// Incremented when the block format changes, enabling forward/backward
  /// compatibility and format evolution.
  static const int currentVersion = 1;

  /// Magic number value from the file.
  ///
  /// Should equal [magicNumber] (0x43544C53) for valid CTLS files.
  final int magic;

  /// Schema version of this block file.
  ///
  /// Indicates which format version was used when writing the file.
  final int schemaVersion;

  /// Number of log entries stored in this block.
  ///
  /// Used to allocate arrays and verify data integrity during reading.
  final int entryCount;

  /// Byte offset where the timestamp column begins.
  ///
  /// Timestamps are stored as delta-encoded int64 values.
  final int timestampOffset;

  /// Byte offset where the log level column begins.
  ///
  /// Levels are stored as single bytes (0-4).
  final int levelsOffset;

  /// Byte offset where the tag column begins.
  ///
  /// Tags use dictionary encoding with varint IDs.
  final int tagsOffset;

  /// Byte offset where the message column begins.
  ///
  /// Messages are length-prefixed UTF-8 strings.
  final int messagesOffset;

  /// CRC32 checksum of the entire block (0 if not calculated).
  ///
  /// Currently reserved for future use. Not validated during reading.
  final int checksum;

  /// Creates a block header with the specified values.
  ///
  /// Typically created by [CTLSBlockHeader.create] or [CTLSBlockHeader.fromBytes].
  CTLSBlockHeader({
    required this.magic,
    required this.schemaVersion,
    required this.entryCount,
    required this.timestampOffset,
    required this.levelsOffset,
    required this.tagsOffset,
    required this.messagesOffset,
    required this.checksum,
  });

  /// Creates a new block header with the current format version.
  ///
  /// Used by [CTLSWriter] when creating new block files. Automatically
  /// sets the magic number and schema version to current values.
  ///
  /// Example:
  /// ```dart
  /// final header = CTLSBlockHeader.create(
  ///   entryCount: 10000,
  ///   timestampOffset: 256,
  ///   levelsOffset: 1256,
  ///   tagsOffset: 2256,
  ///   messagesOffset: 3256,
  /// );
  /// ```
  factory CTLSBlockHeader.create({
    required int entryCount,
    required int timestampOffset,
    required int levelsOffset,
    required int tagsOffset,
    required int messagesOffset,
    int checksum = 0,
  }) {
    return CTLSBlockHeader(
      magic: magicNumber,
      schemaVersion: currentVersion,
      entryCount: entryCount,
      timestampOffset: timestampOffset,
      levelsOffset: levelsOffset,
      tagsOffset: tagsOffset,
      messagesOffset: messagesOffset,
      checksum: checksum,
    );
  }

  /// Serializes this header to a 256-byte array.
  ///
  /// Converts the header to binary format for writing to disk.
  /// All fields are written as big-endian uint32 values.
  ///
  /// Used by [CTLSWriter] when flushing blocks to disk.
  Uint8List toBytes() {
    final bytes = Uint8List(headerSize);
    final view = ByteData.view(bytes.buffer);

    // Write header fields (all as big-endian uint32)
    view.setUint32(0, magic, Endian.big);
    view.setUint32(4, schemaVersion, Endian.big);
    view.setUint32(8, entryCount, Endian.big);
    view.setUint32(12, timestampOffset, Endian.big);
    view.setUint32(16, levelsOffset, Endian.big);
    view.setUint32(20, tagsOffset, Endian.big);
    view.setUint32(24, messagesOffset, Endian.big);
    view.setUint32(28, checksum, Endian.big);

    // Remaining bytes are reserved (zeros)
    return bytes;
  }

  /// Deserializes a header from a 256-byte array.
  ///
  /// Parses the binary header format and creates a [CTLSBlockHeader] instance.
  /// Validates the magic number and schema version.
  ///
  /// Used by [CTLSReader] when reading block files.
  ///
  /// Throws [ArgumentError] if bytes are too small.
  /// Throws [FormatException] if magic number is invalid or schema version is unsupported.
  factory CTLSBlockHeader.fromBytes(Uint8List bytes) {
    if (bytes.length < headerSize) {
      throw ArgumentError(
        'Invalid header size: ${bytes.length}, expected $headerSize',
      );
    }

    final view = ByteData.view(bytes.buffer, bytes.offsetInBytes);

    final magic = view.getUint32(0, Endian.big);
    if (magic != magicNumber) {
      throw FormatException(
        'Invalid magic number: 0x${magic.toRadixString(16)}, expected 0x${magicNumber.toRadixString(16)}',
      );
    }

    final schemaVersion = view.getUint32(4, Endian.big);
    if (schemaVersion > currentVersion) {
      throw FormatException(
        'Unsupported schema version: $schemaVersion (current: $currentVersion)',
      );
    }

    return CTLSBlockHeader(
      magic: magic,
      schemaVersion: schemaVersion,
      entryCount: view.getUint32(8, Endian.big),
      timestampOffset: view.getUint32(12, Endian.big),
      levelsOffset: view.getUint32(16, Endian.big),
      tagsOffset: view.getUint32(20, Endian.big),
      messagesOffset: view.getUint32(24, Endian.big),
      checksum: view.getUint32(28, Endian.big),
    );
  }

  @override
  String toString() {
    return 'CTLSBlockHeader{version: $schemaVersion, entries: $entryCount, checksum: 0x${checksum.toRadixString(16)}}';
  }
}
