import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:subhub/models/service.dart';
import 'package:subhub/services/service_store.dart';

void main() {
  test('first launch gets the default services', () async {
    SharedPreferences.setMockInitialValues({});
    final services = await ServiceStore().load();
    expect(services.map((s) => s.id), containsAll(['gmail', 'github', 'meet']));
  });

  test('saved services come back in the same order', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ServiceStore();
    final custom = const Service(
      id: 'x',
      name: 'Jenkins',
      url: 'https://ci.example.com',
      colorValue: 1,
    );
    await store.save([defaultServices[1], custom]);

    final loaded = await store.load();
    expect(loaded.map((s) => s.name), ['GitHub', 'Jenkins']);
    expect(loaded.last.url, 'https://ci.example.com');
  });

  test('icon URL uses the service domain', () {
    expect(defaultServices.first.iconUrl, contains('domain=mail.google.com'));
  });
}
