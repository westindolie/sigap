import 'package:flutter_test/flutter_test.dart';
import 'package:sigap_app/core/geo.dart';
import 'package:sigap_app/data/models/kandang_status.dart';
import 'package:sigap_app/domain/risk_engine.dart';

KandangStatus st({int level = 3, bool? inRadius = true, bool? inZone = true}) => KandangStatus(
      volcanoCode: 'MER',
      volcanoName: 'Merapi',
      volcanoLat: -7.542,
      volcanoLng: 110.442,
      officialLevel: level,
      distanceKm: 5,
      radiusKm: 7,
      inRadius: inRadius,
      inZone: inZone,
      fetchedAt: DateTime.utc(2026, 12, 11),
    );

void main() {
  group('tabel keputusan PRD', () {
    test('level 1 selalu AMAN', () {
      for (final r in [true, false, null]) {
        for (final z in [true, false, null]) {
          expect(decide(1, r, z), Decision.aman);
        }
      }
    });
    test('level 2', () {
      expect(decide(2, true, false), Decision.bersiap);
      expect(decide(2, false, true), Decision.bersiap);
      expect(decide(2, false, false), Decision.aman);
    });
    test('level 3', () {
      expect(decide(3, true, false), Decision.pindahkan);
      expect(decide(3, false, true), Decision.bersiap);
      expect(decide(3, false, false), Decision.aman);
    });
    test('level 4', () {
      expect(decide(4, true, false), Decision.tinggalkan);
      expect(decide(4, false, true), Decision.pindahkan);
      expect(decide(4, false, false), Decision.bersiap);
    });
    test('radius tidak diketahui diperlakukan "tidak"', () {
      expect(decide(3, null, false), Decision.aman);
      expect(decide(3, null, null), Decision.bersiap);
      expect(decide(4, null, true), Decision.pindahkan);
    });
  });

  group('simulasi', () {
    test('menimpa level hanya di hasil, level resmi tetap', () {
      final s = st(level: 2);
      final r = evaluate(1, s, simulated: {'MER': 4});
      expect(r.level, 4);
      expect(r.decision, Decision.tinggalkan);
      expect(r.isSimulated, true);
      expect(s.officialLevel, 2);
    });
    test('gunung lain tidak terpengaruh', () {
      final r = evaluate(1, st(level: 2), simulated: {'SMR': 4});
      expect(r.level, 2);
      expect(r.isSimulated, false);
    });
  });

  group('geo', () {
    test('haversine Merapi ke titik 5 km selatan', () {
      expect(haversineKm(-7.542, 110.442, -7.587, 110.442), closeTo(5.0, 0.05));
    });
    test('radius dari teks rekomendasi', () {
      const t = 'Sungai Bedog sejauh maksimal 7 km. Lontaran material dapat menjangkau radius 3 km dari puncak.';
      expect(parseRadiusKm(t), 3);
      expect(parseSectorMaxKm(t), 7);
      expect(dangerDistanceKm(t), 7);
      expect(parseRadiusKm('radius 500 m'), 0.5);
      expect(parseRadiusKm('tidak ada angka'), isNull);
    });
    test('kasus wajib PRD', () {
      expect(haversineKm(-7.542, 110.442, -7.542, 110.442), 0);
      expect(haversineKm(-7.0, 110.0, -8.0, 110.0), closeTo(111.2, 0.5));
      expect(parseRadiusKm('radius 3 km'), 3);
      expect(parseRadiusKm('radius 500 meter'), 0.5);
      expect(parseRadiusKm('radius 2,5 km'), 2.5);
      expect(parseRadiusKm('Radius 4 Kilometer'), 4);
    });
  });

  group('respons API', () {
    test('fromApi membaca /api/status', () {
      final s = KandangStatus.fromApi({
        'data': {
          'volcano': {'code': 'MER', 'name': 'Merapi', 'lat': -7.542, 'lng': 110.442, 'level': 3},
          'official_level': 3,
          'distance_km': 5,
          'radius_km': 7,
          'in_radius': true,
          'in_volcano_zone': true,
          'report': {'danger_distance_km': 7, 'recommendation': 'radius 3 km', 'report_date': '2026-12-11'},
        },
        'meta': {'fetched_at': '2026-12-11T13:03:07.435Z', 'stale': false},
      })!;
      expect(s.volcanoCode, 'MER');
      expect(s.radiusKm, 7);
      expect(s.inRadius, true);
      expect(evaluate(1, s).decision, Decision.pindahkan);
      expect(KandangStatus.fromJson(s.toJson()).distanceKm, 5);
    });
    test('tanpa gunung -> null', () {
      expect(KandangStatus.fromApi({'data': {'volcano': null}, 'meta': {}}), isNull);
    });
  });
}
