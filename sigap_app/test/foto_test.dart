import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigap_app/core/foto.dart';

void main() {
  final names = [
    for (final v in jsonDecode(File('assets/fallback.json').readAsStringSync())['volcanoes']) v['name'] as String,
  ];

  test('foto gunung cocok dengan nama MAGMA, berkasnya ada, dan jumlahnya sama dengan kredit', () {
    final foto = [for (final n in names) ?fotoGunung(n)];
    for (final f in [...foto, fotoSplash, fotoOnboarding]) {
      expect(File(f).existsSync(), isTrue, reason: f);
    }
    expect(foto.length + 2, kreditFoto.length);
  });

  test('gunung tanpa foto tidak meminjam foto gunung lain', () {
    expect(fotoGunung('Seulawah Agam'), isNull);
    expect(fotoGunung('Marapi'), isNull);
    expect(fotoGunung(null), isNull);
  });
}
