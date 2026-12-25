import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/Tontine_store.dart';

void main() {
  test('changer le nom de l\'admin prévient l\'accueil', () {
    final api = ApiService();
    var notifie = '';
    void ecoute() => notifie = api.nomAdminListenable.value;
    api.nomAdminListenable.addListener(ecoute);
    addTearDown(() => api.nomAdminListenable.removeListener(ecoute));

    api.nomAdmin = 'Jose Mario';

    expect(notifie, 'Jose Mario');
    expect(api.nomAdmin, 'Jose Mario');
  });
}
