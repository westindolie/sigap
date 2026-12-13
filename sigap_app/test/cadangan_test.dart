import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigap_app/core/api_client.dart';
import 'package:sigap_app/data/magma_repository.dart';

void main() {
  final xml = File('test/fixtures/si-weekly-cap.xml').readAsStringSync();

  test('laporan mingguan Smithsonian/USGS dicocokkan dengan nama gunung MAGMA', () {
    final s = parseWeekly(xml, 'Semeru')!;
    expect(s.headline, contains('Semeru'));
    expect(s.text.length, greaterThan(50));
    expect(parseWeekly(xml, 'Merapi')!.headline, contains('Merapi'));
    expect(parseWeekly(xml, 'Gunung Khayalan'), isNull);
    expect(parseWeekly(xml, ''), isNull);
    const mini = '<info><eventCode><valueName>Volcano Name</valueName><value>Lewotobi</value></eventCode>'
        '<headline>Volcanic activity report for Lewotobi</headline><description>x &amp; y</description></info>';
    final l = parseWeekly('<alert>$mini</alert>', 'Lewotobi Laki-laki')!;
    expect(l.text, 'x & y');
  });

  test('XML ISO-8859-1 Smithsonian tetap terbaca', () {
    final bytes = latin1.encode('<?xml version="1.0" encoding="ISO-8859-1"?><a>29\u00b0C di Kie Besi \u00e9</a>');
    expect(decodeXml(bytes), contains('29\u00b0C'));
    expect(decodeXml(utf8.encode('<a>29\u00b0C</a>')), contains('29\u00b0C'));
  });

  test('gempa dari peta JSON server', () {
    final q = QuakeInfo.fromMap({'magnitude': 5.3, 'depth_km': 10, 'distance_km': 148.2, 'region': 'Pacitan', 'time': '2026-12-09T18:01:21.000Z'})!;
    expect(q.distanceKm, 148.2);
    expect(q.time!.isUtc, isTrue);
    expect(QuakeInfo.fromMap({'magnitude': 'x'}), isNull);
  });
}
