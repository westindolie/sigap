import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigap_app/core/api_client.dart';

/// Dio palsu: setiap request dibalas dengan kode status [code].
Dio _dioReturning(int code, Map<String, dynamic> body) {
  final dio = Dio(BaseOptions(baseUrl: 'https://contoh.test'));
  dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
    h.reject(DioException.badResponse(
      statusCode: code,
      requestOptions: o,
      response: Response(requestOptions: o, statusCode: code, data: body),
    ));
  }));
  return dio;
}

Future<ApiException> _errorFor(int code) async {
  final api = ApiClient(dio: _dioReturning(code, {'error': 'MAGMA membalas HTTP 500'}));
  try {
    await api.status(-7.6, 110.4);
  } on ApiException catch (e) {
    return e;
  }
  fail('harus melempar ApiException');
}

void main() {
  test('server 502/503 dianggap tidak terjangkau supaya data cadangan dipakai', () async {
    expect((await _errorFor(502)).network, isTrue);
    expect((await _errorFor(503)).network, isTrue);
    expect((await _errorFor(429)).network, isTrue);
  });

  test('galat 4xx tetap ditampilkan ke pengguna', () async {
    final e = await _errorFor(400);
    expect(e.network, isFalse);
    expect(e.message, 'MAGMA membalas HTTP 500');
  });
}
