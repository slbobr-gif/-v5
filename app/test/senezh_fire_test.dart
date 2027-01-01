import 'package:flutter_test/flutter_test.dart';
import 'package:putnik/data/content_repository.dart';
import 'package:putnik/engine/engine.dart';
import 'package:putnik/engine/state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const now = 1777622400000;
  const event = 'ch1_senezh_fire';
  late GameContent content;

  setUpAll(() async {
    content = await loadGameContent();
  });

  Engine atFire(Map<String, int> items) {
    final world = content.world;
    final hero = HeroState.create(world, 17, now, '2026-05-01');
    hero.inv = Map.of(items);
    hero.stop = {'type': 'event', 'event': event};
    return Engine(world, hero);
  }

  test('Senezh takes one can of stew and leaves bread and other food alone', () {
    final engine = atFire({'bread': 1, 'stew': 2, 'berries': 1});
    final result = engine.choose('stew', now);
    expect(result.ok, isTrue);
    expect(result.choice?['text'], contains('тушёнк'));
    expect(engine.s.inv, {'bread': 1, 'stew': 1, 'berries': 1});
    expect(engine.choose('stew', now).ok, isFalse);
    expect(engine.s.inv['stew'], 1);
  });

  test('Senezh accepts the last can even without bread', () {
    final engine = atFire({'stew': 1});
    expect(engine.choose('stew', now).ok, isTrue);
    expect(engine.hasItem('stew'), isFalse);
  });

  test('Other food cannot substitute for stew and both free choices remain available', () {
    for (final other in ['sit', 'leave']) {
      const inventory = {'bread': 1, 'pie': 1};
      final engine = atFire(inventory);
      expect(engine.choose('stew', now).ok, isFalse);
      expect(engine.currentEvent()?['id'], event);
      expect(engine.s.inv, inventory);
      expect(engine.choose(other, now).ok, isTrue);
      expect(engine.s.inv, inventory);
    }
  });
}
