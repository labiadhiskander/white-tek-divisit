import 'dart:typed_data';

String xmlEsc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

/// Dimensions (px) d'une image JPEG ou PNG sans la décoder entièrement.
(int, int)? imageSize(Uint8List b) {
  if (b.length > 24 && b[0] == 0x89 && b[1] == 0x50) {
    final w = (b[16] << 24) | (b[17] << 16) | (b[18] << 8) | b[19];
    final h = (b[20] << 24) | (b[21] << 16) | (b[22] << 8) | b[23];
    return (w, h);
  }
  if (b.length > 4 && b[0] == 0xFF && b[1] == 0xD8) {
    var i = 2;
    while (i + 9 < b.length) {
      if (b[i] != 0xFF) {
        i++;
        continue;
      }
      final marker = b[i + 1];
      final len = (b[i + 2] << 8) | b[i + 3];
      if (marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC) {
        final h = (b[i + 5] << 8) | b[i + 6];
        final w = (b[i + 7] << 8) | b[i + 8];
        return (w, h);
      }
      i += 2 + len;
    }
  }
  return null;
}

bool isPng(Uint8List b) => b.length > 4 && b[0] == 0x89 && b[1] == 0x50;

String hex6(int argb) => (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

/// Teinte claire (fond de cellule) d'une couleur ARGB.
String tintHex(int argb, [double f = 0.18]) {
  int ch(int shift) {
    final c = (argb >> shift) & 0xFF;
    return (255 - (255 - c) * f).round().clamp(0, 255);
  }

  return ((ch(16) << 16) | (ch(8) << 8) | ch(0)).toRadixString(16).padLeft(6, '0').toUpperCase();
}

String darkHex(int argb, [double f = 0.6]) {
  int ch(int shift) => (((argb >> shift) & 0xFF) * f).round();
  return ((ch(16) << 16) | (ch(8) << 8) | ch(0)).toRadixString(16).padLeft(6, '0').toUpperCase();
}
