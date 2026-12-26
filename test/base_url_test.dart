import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/Tontine_store.dart';

void main() {
  test('sans API_URL, l\'app vise la production', () {
    expect(ApiService.baseUrl, 'https://tontineapp.com/api/v1');
  });
}
