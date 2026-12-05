import 'package:flutter_test/flutter_test.dart';
import 'package:forge_haptics/forge_haptics.dart';

void main() {
  test('records what it plays, in order, only while on', () async {
    final buzz = HapticPattern.buzz(const Duration(milliseconds: 10));
    final player = FakeHapticPlayer();
    await player.tap(HapticTap.light);
    await player.play(buzz);
    player.enabled = false;
    await player.tap(HapticTap.selection);
    await player.stop();

    expect(player.played, [HapticTap.light, buzz]);
    expect(player.stops, 2);
  });
}
