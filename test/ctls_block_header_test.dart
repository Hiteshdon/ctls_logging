import 'dart:typed_data';
import 'package:test/test.dart';
import 'package:ctls_logging/src/ctls_block_header.dart';

void main() {
  group('CTLSBlockHeader', () {
    test('should have correct constants', () {
      expect(CTLSBlockHeader.headerSize, 256);
      expect(CTLSBlockHeader.magicNumber, 0x43544C53); // 'CTLS' in ASCII
      expect(CTLSBlockHeader.currentVersion, 1);
    });

    test('should create header with factory', () {
      final header = CTLSBlockHeader.create(
        entryCount: 100,
        timestampOffset: 256,
        levelsOffset: 356,
        tagsOffset: 456,
        messagesOffset: 556,
      );

      expect(header.magic, CTLSBlockHeader.magicNumber);
      expect(header.schemaVersion, CTLSBlockHeader.currentVersion);
      expect(header.entryCount, 100);
      expect(header.timestampOffset, 256);
      expect(header.levelsOffset, 356);
      expect(header.tagsOffset, 456);
      expect(header.messagesOffset, 556);
      expect(header.checksum, 0);
    });

    test('should create header with checksum', () {
      final header = CTLSBlockHeader.create(
        entryCount: 100,
        timestampOffset: 256,
        levelsOffset: 356,
        tagsOffset: 456,
        messagesOffset: 556,
        checksum: 0x12345678,
      );

      expect(header.checksum, 0x12345678);
    });

    test('should serialize to exactly 256 bytes', () {
      final header = CTLSBlockHeader.create(
        entryCount: 100,
        timestampOffset: 256,
        levelsOffset: 356,
        tagsOffset: 456,
        messagesOffset: 556,
      );

      final bytes = header.toBytes();
      expect(bytes.length, 256);
    });

    test('should serialize magic number correctly', () {
      final header = CTLSBlockHeader.create(
        entryCount: 100,
        timestampOffset: 256,
        levelsOffset: 356,
        tagsOffset: 456,
        messagesOffset: 556,
      );

      final bytes = header.toBytes();
      final view = ByteData.view(bytes.buffer);
      final magic = view.getUint32(0, Endian.big);

      expect(magic, 0x43544C53);
    });

    test('should deserialize from bytes', () {
      final original = CTLSBlockHeader.create(
        entryCount: 100,
        timestampOffset: 256,
        levelsOffset: 356,
        tagsOffset: 456,
        messagesOffset: 556,
        checksum: 0xABCDEF12,
      );

      final bytes = original.toBytes();
      final decoded = CTLSBlockHeader.fromBytes(bytes);

      expect(decoded.magic, original.magic);
      expect(decoded.schemaVersion, original.schemaVersion);
      expect(decoded.entryCount, original.entryCount);
      expect(decoded.timestampOffset, original.timestampOffset);
      expect(decoded.levelsOffset, original.levelsOffset);
      expect(decoded.tagsOffset, original.tagsOffset);
      expect(decoded.messagesOffset, original.messagesOffset);
      expect(decoded.checksum, original.checksum);
    });

    test('should roundtrip correctly', () {
      final original = CTLSBlockHeader.create(
        entryCount: 12345,
        timestampOffset: 256,
        levelsOffset: 1000,
        tagsOffset: 2000,
        messagesOffset: 3000,
        checksum: 0xDEADBEEF,
      );

      final bytes = original.toBytes();
      final decoded = CTLSBlockHeader.fromBytes(bytes);

      expect(decoded.entryCount, original.entryCount);
      expect(decoded.timestampOffset, original.timestampOffset);
      expect(decoded.levelsOffset, original.levelsOffset);
      expect(decoded.tagsOffset, original.tagsOffset);
      expect(decoded.messagesOffset, original.messagesOffset);
      expect(decoded.checksum, original.checksum);
    });

    test('should throw on invalid header size', () {
      final bytes = Uint8List(100); // Too small
      expect(() => CTLSBlockHeader.fromBytes(bytes), throwsArgumentError);
    });

    test('should throw on invalid magic number', () {
      final bytes = Uint8List(256);
      final view = ByteData.view(bytes.buffer);
      view.setUint32(0, 0xDEADBEEF, Endian.big); // Wrong magic

      expect(() => CTLSBlockHeader.fromBytes(bytes), throwsFormatException);
    });

    test('should throw on unsupported schema version', () {
      final bytes = Uint8List(256);
      final view = ByteData.view(bytes.buffer);
      view.setUint32(0, CTLSBlockHeader.magicNumber, Endian.big);
      view.setUint32(4, 999, Endian.big); // Future version

      expect(() => CTLSBlockHeader.fromBytes(bytes), throwsFormatException);
    });

    test('should accept current schema version', () {
      final bytes = Uint8List(256);
      final view = ByteData.view(bytes.buffer);
      view.setUint32(0, CTLSBlockHeader.magicNumber, Endian.big);
      view.setUint32(4, CTLSBlockHeader.currentVersion, Endian.big);

      final header = CTLSBlockHeader.fromBytes(bytes);
      expect(header.schemaVersion, CTLSBlockHeader.currentVersion);
    });

    test('should have meaningful toString', () {
      final header = CTLSBlockHeader.create(
        entryCount: 100,
        timestampOffset: 256,
        levelsOffset: 356,
        tagsOffset: 456,
        messagesOffset: 556,
        checksum: 0xABCD,
      );

      final string = header.toString();
      expect(string, contains('version: 1'));
      expect(string, contains('entries: 100'));
      expect(string, contains('checksum'));
    });

    test('should store all fields in big-endian', () {
      final header = CTLSBlockHeader.create(
        entryCount: 0x12345678,
        timestampOffset: 0xAABBCCDD,
        levelsOffset: 0x11223344,
        tagsOffset: 0x55667788,
        messagesOffset: 0x99AABBCC,
        checksum: 0xDEADBEEF,
      );

      final bytes = header.toBytes();
      final view = ByteData.view(bytes.buffer);

      expect(view.getUint32(8, Endian.big), 0x12345678);
      expect(view.getUint32(12, Endian.big), 0xAABBCCDD);
      expect(view.getUint32(16, Endian.big), 0x11223344);
      expect(view.getUint32(20, Endian.big), 0x55667788);
      expect(view.getUint32(24, Endian.big), 0x99AABBCC);
      expect(view.getUint32(28, Endian.big), 0xDEADBEEF);
    });

    test('should initialize remaining bytes to zero', () {
      final header = CTLSBlockHeader.create(
        entryCount: 100,
        timestampOffset: 256,
        levelsOffset: 356,
        tagsOffset: 456,
        messagesOffset: 556,
      );

      final bytes = header.toBytes();

      // Check that bytes after header fields are zero
      for (var i = 32; i < 256; i++) {
        expect(bytes[i], 0, reason: 'Byte at offset $i should be zero');
      }
    });
  });
}
