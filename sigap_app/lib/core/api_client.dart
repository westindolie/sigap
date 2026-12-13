import 'dart:convert';

import 'package:dio/dio.dart';

import 'config.dart';

class ApiException implements Exception {
  final String message;
  final bool network;
  const ApiException(this.message, {this.network = false});
  @override
  String toString() => message;
}

/// XML boleh ISO-8859-1 (Smithsonian): ikuti deklarasi di baris pertama.
String decodeXml(List<int> bytes) {
  final head = String.fromCharCodes(bytes.take(100)).toLowerCase();
  return head.contains('iso-8859-1') ? latin1.decode(bytes) : utf8.decode(bytes, allowMalformed: true);
}

/// Klien SIGAP API. Satu instance Dio untuk semua panggilan.
/// Aplikasi tidak memegang token MAGMA: login dan token diurus server SIGAP API.
class ApiClient {
  final Dio _dio;

  ApiClient({String? baseUrl, Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: baseUrl ?? Config.apiUrl,
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 20),
              headers: {'Accept': 'application/json'},
            ));

  /// `/api/status`: gunung terdekat, level, jarak, radius, zona, laporan resmi.
  Future<Map<String, dynamic>> status(double lat, double lng) async {
    if (!Config.inIndonesia(lat, lng)) {
      throw const ApiException('Titik di luar wilayah Indonesia');
    }
    // Dibulatkan 3 desimal (~110 m) sebelum dikirim: cukup untuk zona, menjaga privasi.
    return _get('/api/status', {
      'lat': lat.toStringAsFixed(3),
      'lng': lng.toStringAsFixed(3),
    });
  }

  /// `/api/volcanoes/{code}/vona`: abu vulkanik (untuk panduan hujan abu).
  Future<Map<String, dynamic>> vona(String code) => _get('/api/volcanoes/$code/vona', {'days': '7'});

  /// `/api/volcanoes/{code}/visual`: daftar kamera + foto terbaru.
  Future<Map<String, dynamic>> cameras(String code) => _get('/api/volcanoes/$code/visual', const {});

  /// `/api/visual/{id}`: frame terbaru satu kamera (tanpa cache).
  Future<Map<String, dynamic>> cameraDetail(String id) =>
      _get('/api/visual/${Uri.encodeComponent(id)}', const {});

  /// `/api/ground-movements`: 15 laporan gerakan tanah terbaru.
  Future<Map<String, dynamic>> groundMovements() => _get('/api/ground-movements', const {});

  /// `/api/ground-movements/{id}`: detail laporan.
  Future<Map<String, dynamic>> groundMovement(String id) => _get('/api/ground-movements/$id', const {});

  /// `/api/quakes/latest`: gempa terbaru BMKG (sumber cadangan, pelengkap saja).
  Future<Map<String, dynamic>> latestQuake(double lat, double lng) =>
      _get('/api/quakes/latest', {'lat': lat.toStringAsFixed(2), 'lng': lng.toStringAsFixed(2)});

  /// `/api/quakes/recent`: gempa M5+ dan gempa dirasakan BMKG di sekitar titik.
  Future<Map<String, dynamic>> recentQuakes(double lat, double lng) => _get('/api/quakes/recent',
      {'lat': lat.toStringAsFixed(2), 'lng': lng.toStringAsFixed(2), 'max_km': '150'});

  /// `/api/warnings`: peringatan dini cuaca BMKG yang wilayahnya memuat titik kandang.
  Future<Map<String, dynamic>> warnings(double lat, double lng) =>
      _get('/api/warnings', {'lat': lat.toStringAsFixed(3), 'lng': lng.toStringAsFixed(3)});

  /// `POST /api/tanya`: Tanya SIGAP daring (Gemini di server, kunci tidak di aplikasi).
  /// Model hanya boleh menjawab dari [points]. Hasil `answer` null = tidak ada di panduan.
  Future<Map<String, dynamic>> tanya(String q, List<Map<String, String>> points, Map<String, dynamic> context) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>('/api/tanya',
          data: {'q': q, 'points': points, 'context': context},
          options: Options(
              contentType: 'application/json',
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 15)));
      return (r.data?['data'] as Map?)?.cast<String, dynamic>() ?? const {};
    } on DioException {
      throw const ApiException('Tanya AI tidak terjangkau', network: true);
    }
  }

  /// Teks dari alamat HTTPS publik lain (Smithsonian menolak IP server, jadi HP mengambil langsung).
  Future<String> text(String url) async {
    if (!url.startsWith('https://')) throw const ApiException('Alamat tidak aman');
    try {
      final r = await _dio.get<List<int>>(url,
          options: Options(
              responseType: ResponseType.bytes,
              headers: {'Accept': 'application/xml, text/xml, */*'},
              receiveTimeout: const Duration(seconds: 20)));
      return decodeXml(r.data ?? const []);
    } on DioException {
      throw const ApiException('Sumber tidak terjangkau', network: true);
    }
  }

  /// Unduh gambar (foto kamera) sebagai byte. Hanya HTTPS.
  Future<List<int>> bytes(String url) async {
    if (!url.startsWith('https://')) throw const ApiException('Alamat gambar tidak aman');
    try {
      final r = await _dio.get<List<int>>(url,
          options: Options(responseType: ResponseType.bytes, receiveTimeout: const Duration(seconds: 30)));
      return r.data ?? const [];
    } on DioException {
      throw const ApiException('Gambar tidak terjangkau', network: true);
    }
  }

  Future<Map<String, dynamic>> _get(String path, Map<String, String> q) async {
    try {
      final r = await _dio.get<Map<String, dynamic>>(path, queryParameters: q);
      return r.data ?? const {};
    } on DioException catch (e) {
      final body = e.response?.data;
      final code = e.response?.statusCode;
      // 5xx dan 429: server atau MAGMA sedang gangguan. Diperlakukan seperti tidak terjangkau
      // supaya aplikasi memakai data tersimpan / data cadangan, bukan menampilkan galat.
      if (code != null && (code >= 500 || code == 429)) {
        throw const ApiException('Server sedang gangguan', network: true);
      }
      if (e.response != null) {
        final msg = body is Map && body['error'] != null ? '${body['error']}' : 'HTTP $code';
        throw ApiException(msg);
      }
      throw const ApiException('Server tidak terjangkau', network: true);
    }
  }
}
