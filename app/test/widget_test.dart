import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_driver/state/nexus_app_state.dart';

void main() {
  test('demo offer updates today counters', () {
    final state = NexusAppState();
    expect(state.tripsToday, 0);
    state.addDemoOffer();
    expect(state.tripsToday, 1);
    expect(state.history, isNotEmpty);
    expect(state.profitToday, greaterThan(0));
  });

  test('dual threshold verdict', () {
    final state = NexusAppState()
      ..badPerKm = 2.0
      ..goodPerKm = 3.0
      ..badPerHour = 40
      ..goodPerHour = 70;
    expect(state.verdictFor(3.5, 80, 4.9), TripVerdict.good);
    expect(state.verdictFor(1.0, 20, 4.0), TripVerdict.bad);
  });
}
