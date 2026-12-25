import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/Tontine_store.dart';

void main() {
  test('réunit toutes les pages d\'une liste paginée', () async {
    final demandees = <int>[];
    final res = await ApiService.lireToutesLesPages((page) async {
      demandees.add(page);
      return {'data': ['p$page-a', 'p$page-b'], 'current_page': page, 'last_page': 3};
    });
    expect(demandees, [1, 2, 3]);
    expect(res['data'], ['p1-a', 'p1-b', 'p2-a', 'p2-b', 'p3-a', 'p3-b']);
  });

  test('s\'arrête à une seule page si last_page est absent', () async {
    var appels = 0;
    final res = await ApiService.lireToutesLesPages((page) async {
      appels++;
      return {'data': [1]};
    });
    expect(appels, 1);
    expect(res['data'], [1]);
  });
}
