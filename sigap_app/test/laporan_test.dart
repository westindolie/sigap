import 'package:flutter_test/flutter_test.dart';
import 'package:sigap_app/data/models/kandang_status.dart';
import 'package:sigap_app/features/detail/detail_screen.dart';
import 'package:sigap_app/features/shelter_map/shelter_map_screen.dart';

void main() {
  Map<String, dynamic> body(Map<String, dynamic> report) => {
        'data': {
          'volcano': {'code': 'MER', 'name': 'Merapi', 'lat': -7.54, 'lng': 110.44, 'level': 3},
          'official_level': 3,
          'distance_km': 8.0,
          'report': report,
        },
        'meta': {'fetched_at': '2026-12-13T06:00:00Z'},
      };

  test('isi laporan resmi terbaca dan tersimpan ulang utuh', () {
    final s = KandangStatus.fromApi(body({
      'activity': 'Teramati 4 kali guguran lava ke arah Barat Daya.',
      'wind': 'angin tenang ke arah utara',
      'quakes': ['16 kali gempa Guguran'],
      'report_period': '06:00-12:00',
      'danger_sector': 'Potensi bahaya pada sektor selatan-barat daya.',
    }))!;
    expect(s.activity, contains('Barat Daya'));
    final back = KandangStatus.fromJson(s.toJson());
    expect(back.wind, s.wind);
    expect(back.quakes, s.quakes);
    expect(back.dangerSector, s.dangerSector);
  });

  test('server lama tanpa isi laporan tetap terbaca', () {
    final s = KandangStatus.fromApi(body({'recommendation': 'x'}))!;
    expect(s.activity, isNull);
    expect(s.quakes, isEmpty);
    expect(KandangStatus.fromJson({...s.toJson()}..remove('quakes')).quakes, isEmpty);
  });

  test('kalimat sektor dipendekkan tanpa menambah arah', () {
    expect(ringkasSektor('Potensi bahaya pada sektor selatan-barat daya meliputi Sungai Boyong.'),
        'Hindari sektor selatan-barat daya (PVMBG)');
    expect(ringkasSektor('Waspada di sektor tenggara sepanjang Besuk Kobokan.'), 'Hindari sektor tenggara (PVMBG)');
    expect(ringkasSektor('Tidak beraktivitas di sektor puncak.'), contains('halaman kandang'));
  });

  test('arah abu diterjemahkan, tidak ditebak', () {
    expect(arahAbu('Ash cloud moving to northwest.'), 'barat laut');
    expect(arahAbu('Ash cloud moving to south.'), 'selatan');
    expect(arahAbu(''), isNull);
    expect(arahAbu(null), isNull);
  });
}
