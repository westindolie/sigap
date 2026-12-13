import '../core/db.dart';
import 'models/kandang.dart';

/// CRUD kandang dan ternak, ditambah progres checklist.
class KandangRepository {
  final LocalStore store;
  KandangRepository(this.store);

  Future<List<Kandang>> all() => store.kandangList();

  Future<int> add({
    required String nama,
    required double lat,
    required double lng,
    required List<Ternak> ternak,
    String? gunungKode,
  }) {
    final valid = ternak.where((t) => t.jumlah > 0).toList();
    if (nama.trim().isEmpty) throw ArgumentError('Nama kandang wajib diisi');
    if (valid.isEmpty) throw ArgumentError('Isi minimal satu jenis ternak');
    return store.insertKandang(Kandang(
      id: 0,
      nama: nama.trim(),
      lat: double.parse(lat.toStringAsFixed(5)),
      lng: double.parse(lng.toStringAsFixed(5)),
      gunungKode: gunungKode,
      dibuatPada: DateTime.now(),
      ternak: valid,
    ));
  }

  Future<void> remove(int id) => store.deleteKandang(id);

  Future<void> saveDecision(int id, String decision) => store.setKandangMeta(id, lastDecision: decision);

  Future<Set<String>> checklistDone(int id) => store.checklistDone(id);

  Future<void> setChecklist(int id, int level, int item, bool done) =>
      store.setChecklist(id, level, item, done);
}
