import 'dart:io' show zlib;
import 'dart:typed_data';

/// How much memory an SVGA animation needs once it is DECODED, worked out from the file without decoding it.
///
/// An SVGA file is small on the wire but its pictures are inflated to raw pixels (4 bytes each) when it plays, and the file's size says little about that: measured on the live
/// gifts (2026-11-18) a 5 MB file needed 157 MB, a 3 MB file 117 MB, a 17 MB file 192 MB, while a 0.7 MB file needed 50 MB. On a budget phone a burst of that size, uploaded to a
/// weak graphics driver on top of a live's video, is what the gift crashes looked like (Mali / MediaTek / PowerVR driver aborts). This reads the pictures' headers only.
///
/// The file is zlib-compressed protobuf; its `images` field (number 3) is a map of name -> picture bytes (PNG, JPEG or WebP). The sum is `width * height * 4` per picture, a
/// slight under-estimate (a picture whose format is not recognised counts as nothing). 0 means "could not tell": the caller then treats the file like any other.
/// Top-level and free of Flutter, so it can run in an isolate (`compute`).
int estimateSvgaDecodedBytes(List<int> raw) {
  try {
    if (raw.length < 4 || (raw[0] == 0x50 && raw[1] == 0x4b)) return 0; // a zip (SVGA 1.x) is not read here
    final data = Uint8List.fromList(zlib.decode(raw));
    var total = 0;
    final top = _Reader(data);
    while (top.more) {
      final field = top.next();
      if (field == null) break;
      if (field.number != 3 || field.bytes == null) continue;
      // a map entry: key (1) and value (2) = the picture
      final entry = _Reader(field.bytes!);
      Uint8List? picture;
      while (entry.more) {
        final f = entry.next();
        if (f == null) break;
        if (f.number == 2) picture = f.bytes;
      }
      final d = picture == null ? null : pictureSize(picture);
      if (d != null) total += d.$1 * d.$2 * 4;
    }
    return total;
  } catch (_) {
    return 0;
  }
}

/// Width and height of a PNG, JPEG or WebP picture from its header, or null when the format is not one of those.
(int, int)? pictureSize(Uint8List b) {
  if (b.length >= 24 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4e && b[3] == 0x47) {
    return (_be32(b, 16), _be32(b, 20));
  }
  if (b.length > 4 && b[0] == 0xff && b[1] == 0xd8) {
    var i = 2;
    while (i + 9 < b.length) {
      if (b[i] != 0xff) {
        i++;
        continue;
      }
      final marker = b[i + 1];
      if (marker == 0xc0 || marker == 0xc1 || marker == 0xc2) return ((b[i + 7] << 8) | b[i + 8], (b[i + 5] << 8) | b[i + 6]);
      i += 2 + ((b[i + 2] << 8) | b[i + 3]);
    }
    return null;
  }
  if (b.length >= 30 && b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 && b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50) {
    final kind = String.fromCharCodes(b.sublist(12, 16));
    if (kind == 'VP8X') return (1 + _le24(b, 24), 1 + _le24(b, 27));
    if (kind == 'VP8 ') return (_le16(b, 26) & 0x3fff, _le16(b, 28) & 0x3fff);
    if (kind == 'VP8L' && b[20] == 0x2f) {
      final bits = b[21] | (b[22] << 8) | (b[23] << 16) | (b[24] << 24);
      return (1 + (bits & 0x3fff), 1 + ((bits >> 14) & 0x3fff));
    }
  }
  return null;
}

int _be32(Uint8List b, int i) => (b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3];
int _le16(Uint8List b, int i) => b[i] | (b[i + 1] << 8);
int _le24(Uint8List b, int i) => b[i] | (b[i + 1] << 8) | (b[i + 2] << 16);

class _Field {
  const _Field(this.number, this.bytes);
  final int number;
  final Uint8List? bytes;
}

/// A minimal protobuf reader: field number and, for a length-delimited field, its bytes.
class _Reader {
  _Reader(this._b);
  final Uint8List _b;
  int _i = 0;

  bool get more => _i < _b.length;

  int _varint() {
    var result = 0, shift = 0;
    while (true) {
      final c = _b[_i++];
      result |= (c & 0x7f) << shift;
      if (c & 0x80 == 0) return result;
      shift += 7;
    }
  }

  _Field? next() {
    final tag = _varint();
    final number = tag >> 3;
    switch (tag & 7) {
      case 0:
        _varint();
        return _Field(number, null);
      case 1:
        _i += 8;
        return _Field(number, null);
      case 2:
        final n = _varint();
        final bytes = Uint8List.sublistView(_b, _i, _i + n);
        _i += n;
        return _Field(number, bytes);
      case 5:
        _i += 4;
        return _Field(number, null);
      default:
        return null; // a wire type this file should not contain: stop reading
    }
  }
}
