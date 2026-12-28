import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:irinsho_app/data/api_client.dart';

void main() {
  test('requests validate addresses and enforce response limits', () async {
    final client = MockClient((request) async => http.Response('abcdef', 200));
    await expectLater(ApiClient.get(Uri.parse('file:///tmp/a'), client: client),
      throwsA(isA<ApiFailure>()));
    await expectLater(ApiClient.get(Uri.https('example.org', '/'), client: client, maxBytes: 3),
      throwsA(isA<FormatException>()));
    final response = await ApiClient.get(Uri.https('example.org', '/'), client: client, maxBytes: 10);
    expect(response.body, 'abcdef');
    client.close();
  });
}
