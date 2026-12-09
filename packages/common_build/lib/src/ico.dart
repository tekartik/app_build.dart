import 'dart:typed_data';

/// An ico file (a favicon) holding [pngs] by size in pixels, each a png
/// entry (Windows Vista and later, every browser). A size of 256 or more
/// is written as 0, as the format wants.
Uint8List icoFromPngs(Map<int, Uint8List> pngs) {
  var header = ByteData(6 + 16 * pngs.length)
    ..setUint16(2, 1, Endian.little)
    ..setUint16(4, pngs.length, Endian.little);
  var offset = header.lengthInBytes;
  for (var (index, MapEntry(key: size, value: png)) in pngs.entries.indexed) {
    var entry = 6 + 16 * index;
    var byteSize = size >= 256 ? 0 : size;
    header
      ..setUint8(entry, byteSize)
      ..setUint8(entry + 1, byteSize)
      ..setUint16(entry + 4, 1, Endian.little)
      ..setUint16(entry + 6, 32, Endian.little)
      ..setUint32(entry + 8, png.length, Endian.little)
      ..setUint32(entry + 12, offset, Endian.little);
    offset += png.length;
  }
  return Uint8List.fromList([
    ...header.buffer.asUint8List(),
    for (var png in pngs.values) ...png,
  ]);
}
