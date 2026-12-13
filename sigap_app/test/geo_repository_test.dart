import 'package:flutter_test/flutter_test.dart';
import 'package:sigap_app/core/api_client.dart';
import 'package:sigap_app/core/db.dart';
import 'package:sigap_app/data/geo_repository.dart';
import 'package:sigap_app/data/models/geo_extras.dart';

class FakeApi extends ApiClient {
  FakeApi() : super(baseUrl: 'http://127.0.0.1:1');
  int calls = 0;
  @override
  Future<List<int>> bytes(String url) async {
    calls++;
    return [0xff, 0xd8, 0xff, 1];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('unduhan foto selesai (tidak menunggu dirinya sendiri)', () async {
    final api = FakeApi();
    final repo = GeoRepository(api, MemoryStore());
    const f = CameraFrame(id: 'SMR:A:CCTV:0', sensor: 'CCTV', url: 'https://x/y.jpg');
    final b = await repo.imageBytes(f).timeout(const Duration(seconds: 5));
    expect(b, isNotNull);
    expect(repo.cachedImage(f), isNotNull);
    await repo.imageBytes(f);
    expect(api.calls, 1);
  });
}
