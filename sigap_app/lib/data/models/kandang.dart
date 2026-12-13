/// Jenis ternak yang didukung (PRD: sapi / kambing / domba / unggas).
const jenisTernak = <String, (String, String)>{
  'sapi': ('Sapi', 'Perah atau potong'),
  'kambing': ('Kambing', 'Semua umur'),
  'domba': ('Domba', 'Semua umur'),
  'unggas': ('Unggas', 'Ayam, bebek'),
};

class Ternak {
  final String jenis;
  final int jumlah;
  const Ternak(this.jenis, this.jumlah);

  String get namaJenis => jenisTernak[jenis]?.$1 ?? jenis;
}

class Kandang {
  final int id;
  final String nama;
  final double lat;
  final double lng;
  final String? gunungKode;
  final DateTime dibuatPada;
  final List<Ternak> ternak;

  /// Keputusan terakhir yang tersimpan, untuk notifikasi "hanya jika makin berat".
  final String? lastDecision;

  const Kandang({
    required this.id,
    required this.nama,
    required this.lat,
    required this.lng,
    this.gunungKode,
    required this.dibuatPada,
    this.ternak = const [],
    this.lastDecision,
  });

  int get totalTernak => ternak.fold(0, (a, t) => a + t.jumlah);

  String get ringkasTernak =>
      ternak.map((t) => '${t.jumlah} ${t.namaJenis.toLowerCase()}').join(', ');

  Kandang copyWith({String? gunungKode, String? lastDecision}) => Kandang(
        id: id,
        nama: nama,
        lat: lat,
        lng: lng,
        gunungKode: gunungKode ?? this.gunungKode,
        dibuatPada: dibuatPada,
        ternak: ternak,
        lastDecision: lastDecision ?? this.lastDecision,
      );
}
