import 'dart:typed_data';

import 'package:tekartik_common_build/ico.dart';
import 'package:test/test.dart';

void main() {
  test('icoFromPngs', () {
    var small = Uint8List.fromList([1, 2, 3]);
    var big = Uint8List.fromList([4, 5]);
    var ico = icoFromPngs({16: small, 256: big});
    var data = ByteData.sublistView(ico);
    // Reserved, type 1 (icon), 2 images.
    expect(data.getUint16(0, Endian.little), 0);
    expect(data.getUint16(2, Endian.little), 1);
    expect(data.getUint16(4, Endian.little), 2);
    // First entry: 16 x 16, 1 plane, 32 bits, 3 bytes after both entries.
    expect([ico[6], ico[7]], [16, 16]);
    expect(data.getUint16(10, Endian.little), 1);
    expect(data.getUint16(12, Endian.little), 32);
    expect(data.getUint32(14, Endian.little), 3);
    expect(data.getUint32(18, Endian.little), 6 + 16 * 2);
    // 256 is written as 0.
    expect([ico[22], ico[23]], [0, 0]);
    expect(data.getUint32(30, Endian.little), 2);
    expect(data.getUint32(34, Endian.little), 6 + 16 * 2 + 3);
    expect(ico.sublist(38), [1, 2, 3, 4, 5]);
  });
}
