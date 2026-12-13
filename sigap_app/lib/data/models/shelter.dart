class Shelter {
  final int id;
  final String nama;
  final double lat;
  final double lng;
  final int kapasitasEkor;
  final String kontak;

  const Shelter({
    required this.id,
    required this.nama,
    required this.lat,
    required this.lng,
    required this.kapasitasEkor,
    required this.kontak,
  });

  factory Shelter.fromJson(Map<String, dynamic> j) => Shelter(
        id: j['id'] as int,
        nama: j['nama'] as String,
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        kapasitasEkor: j['kapasitas_ekor'] as int,
        kontak: j['kontak'] as String,
      );
}

/// Penampungan dengan jarak dari kandang dan posisinya terhadap radius bahaya.
class ShelterOption {
  final Shelter shelter;
  final double distanceKm;
  final bool outsideRadius;
  const ShelterOption(this.shelter, this.distanceKm, this.outsideRadius);
}
