import 'dart:typed_data';

class OscMessage {
  final String address;
  final double value;

  OscMessage(this.address, this.value);

  static OscMessage? parse(Uint8List data) {
    if (data.length < 8) return null;

    final addrEnd = data.indexOf(0);
    if (addrEnd == -1 || addrEnd == 0) return null;
    final address = String.fromCharCodes(data.sublist(0, addrEnd));

    int offset = ((addrEnd + 4) ~/ 4) * 4;
    if (offset >= data.length) return null;

    if (data[offset] != 0x2C) return null;

    final tagEnd = data.indexOf(0, offset + 1);
    if (tagEnd == -1) return null;
    final typeTag = String.fromCharCodes(data.sublist(offset + 1, tagEnd));

    offset = ((tagEnd + 4) ~/ 4) * 4;
    if (offset + 4 > data.length) return null;

    final byteData = ByteData.sublistView(data, offset, offset + 4);

    if (typeTag == 'f') {
      return OscMessage(address, byteData.getFloat32(0, Endian.big));
    }
    if (typeTag == 'd' && offset + 8 <= data.length) {
      final db = ByteData.sublistView(data, offset, offset + 8);
      return OscMessage(address, db.getFloat64(0, Endian.big));
    }
    if (typeTag == 'i') {
      final v = byteData.getInt32(0, Endian.big).toDouble();
      return OscMessage(address, v > 1.0 ? v / 127.0 : v);
    }
    if (typeTag == 'h') {
      final v = byteData.getInt64(0, Endian.big).toDouble();
      return OscMessage(address, v > 1.0 ? v / 127.0 : v);
    }

    return null;
  }
}
