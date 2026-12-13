import 'package:flutter_test/flutter_test.dart';
import 'package:sigap_app/domain/checklist.dart';
import 'package:sigap_app/domain/risk_engine.dart';

void main() {
  test('checklist mengikuti keputusan kandang, bukan level gunung', () {
    expect(checklistLevelFor(Decision.aman), 1);
    expect(checklistLevelFor(Decision.bersiap), 2);
    expect(checklistLevelFor(Decision.pindahkan), 3);
    expect(checklistLevelFor(Decision.tinggalkan), 4);
    for (final d in Decision.values) {
      expect(checklist[checklistLevelFor(d)], isNotEmpty);
    }
  });
}
