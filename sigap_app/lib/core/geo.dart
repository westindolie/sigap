import 'dart:math' as math;

/// Jarak dua titik (km), rumus haversine, R = 6.371 km.
double haversineKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dPhi = rad(lat2 - lat1);
  final dLambda = rad(lng2 - lng1);
  final a = math.pow(math.sin(dPhi / 2), 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLambda / 2), 2);
  return 2 * r * math.asin(math.min(1.0, math.sqrt(a)));
}

double? _maxKm(RegExp re, String? text) {
  if (text == null || text.isEmpty) return null;
  double? max;
  for (final m in re.allMatches(text)) {
    final v = double.tryParse(m.group(1)!.replaceAll(',', '.'));
    if (v == null) continue;
    final km = m.group(2)!.toLowerCase().startsWith('k') ? v : v / 1000;
    if (max == null || km > max) max = km;
  }
  return max;
}

/// Radius dari teks rekomendasi ("radius X km"). Beberapa angka: ambil terbesar.
double? parseRadiusKm(String? text) => _maxKm(
    RegExp(r'radius\s*(\d+(?:[.,]\d+)?)\s*(km|kilometer|meter|m)\b', caseSensitive: false),
    text);

/// Jarak bahaya per sektor ("sejauh maksimal X km"). Ambil terbesar.
double? parseSectorMaxKm(String? text) => _maxKm(
    RegExp(r'sejauh\s*(?:maksimal|maks\.?|hingga)?\s*(\d+(?:[.,]\d+)?)\s*(km|kilometer|meter|m)\b',
        caseSensitive: false),
    text);

/// Jarak bahaya konservatif: angka terbesar dari keduanya.
double? dangerDistanceKm(String? text) {
  final a = parseRadiusKm(text), b = parseSectorMaxKm(text);
  if (a == null) return b;
  if (b == null) return a;
  return math.max(a, b);
}
