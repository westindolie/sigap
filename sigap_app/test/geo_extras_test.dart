import 'package:flutter_test/flutter_test.dart';
import 'package:sigap_app/data/geo_repository.dart';
import 'package:sigap_app/data/models/geo_extras.dart';
import 'package:sigap_app/data/models/kandang.dart';
import 'package:sigap_app/data/models/kandang_status.dart';

Kandang kandang(int id, double lat, double lng) =>
    Kandang(id: id, nama: 'K$id', lat: lat, lng: lng, dibuatPada: DateTime(2026), ternak: const []);

GroundReport report(String id, double lat, double lng, DateTime t) =>
    GroundReport(id: id, title: id, lat: lat, lng: lng, time: t, district: 'BATAHAN');

void main() {
  final now = DateTime.utc(2026, 12, 12, 6);

  group('gerakan tanah dekat (PRD C2)', () {
    final k = [kandang(1, -7.0, 110.0)];
    test('<= 25 km dan <= 30 hari tampil; lainnya tidak', () {
      final out = nearGroundReports([
        report('dekat', -7.1, 110.0, now.subtract(const Duration(days: 3))), // ~11 km
        report('jauh', -7.5, 110.0, now.subtract(const Duration(days: 3))), // ~55 km
        report('lama', -7.05, 110.0, now.subtract(const Duration(days: 31))),
      ], k, now: now);
      expect(out.map((n) => n.report.id), ['dekat']);
      expect(out.first.distanceKm, closeTo(11.1, 0.3));
    });
    test('tanpa waktu terbit tidak dianggap baru', () {
      final g = GroundReport(id: 'x', title: 'x', lat: -7.0, lng: 110.0);
      expect(nearGroundReports([g], k, now: now), isEmpty);
    });
    test('kecamatan ditulis rapi', () {
      expect(report('a', 0, 0, now).place, 'Batahan');
    });
  });

  group('kamera (PRD A)', () {
    test('foto > 60 menit atau tanpa waktu = basi', () {
      final f = CameraFrame(id: 'SMR:A:CCTV:0', sensor: 'CCTV', url: 'https://x/y.jpg', capturedAt: now.subtract(const Duration(minutes: 61)));
      expect(f.isStale(now), isTrue);
      expect(CameraFrame(id: 'a', sensor: 'CCTV', url: 'https://x').isStale(now), isTrue);
      final ok = CameraFrame(id: 'a', sensor: 'CCTV', url: 'https://x', capturedAt: now.subtract(const Duration(minutes: 12)));
      expect(ok.isStale(now), isFalse);
      expect(agoText(ok.capturedAt, now), 'diambil 12 menit lalu');
    });
    test('foto MAGMA diambil lewat SIGAP API; alamat lain tidak diubah', () {
      expect(
        cameraImageUrl('https://vsi.esdm.go.id/outpost-hub/visual-images/render/2026-12-12_13-22-31_390.jpg', 'https://api.x'),
        'https://api.x/api/visual-image/2026-12-12_13-22-31_390.jpg',
      );
      expect(cameraImageUrl('https://lain.id/a.jpg', 'https://api.x'), 'https://lain.id/a.jpg');
    });
    test('parsing respons API', () {
      final f = CameraFrame.fromApi({'id': 'SMR:GLD1:IRCAM:0', 'sensor': 'IRCAM', 'captured_at': '2026-12-12T05:45:23Z', 'url': 'https://a/b.jpg'})!;
      expect(f.isThermal, isTrue);
      expect(f.sensorLabel, 'Kamera inframerah');
      expect(CameraFrame.fromApi({'id': 'x'}), isNull);
    });
  });

  group('KRB & kerentanan (PRD B1/C1)', () {
    test('label KRB', () {
      expect(krbLabel(3), 'KRB III');
      expect(krbLabel(null, inZone: false), 'Di luar KRB');
      expect(krbLabel(null), 'KRB tidak diketahui');
    });
    test('checklist longsor hanya Menengah/Tinggi', () {
      expect(groundNeedsChecklist('Tinggi'), isTrue);
      expect(groundNeedsChecklist('Menengah'), isTrue);
      expect(groundNeedsChecklist('Rendah'), isFalse);
      expect(groundNeedsChecklist(null), isFalse);
    });
    test('fromApi membaca tingkat KRB, gerakan tanah, catatan pemodelan; tersimpan di cache', () {
      final s = KandangStatus.fromApi({
        'data': {
          'volcano': {'code': 'MER', 'name': 'Merapi', 'lat': -7.54, 'lng': 110.44, 'level': 3},
          'official_level': 3,
          'distance_km': 5.0,
          'in_volcano_zone': true,
          'zone': {
            'volcano_zone': {'krb_level': 3, 'remark': 'sering terlanda awan panas'},
            'ground_movement': {'level': 'Tinggi', 'remark': 'Daerah rentan'},
            'volcano_advisory': {'remark': 'pemodelan'},
          },
        },
        'meta': {'fetched_at': '2026-12-12T05:00:00Z'},
      })!;
      expect(s.krbLevel, 3);
      expect(s.groundLevel, 'Tinggi');
      expect(s.advisoryRemark, 'pemodelan');
      final back = KandangStatus.fromJson(s.toJson());
      expect(back.krbLevel, 3);
      expect(back.groundRemark, 'Daerah rentan');
    });
  });
}
