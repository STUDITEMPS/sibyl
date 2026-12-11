import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hegeltest_flutter/hegeltest_flutter.dart';

void main() {
  hegelFlutterWidgetTest('text widget renders its label', (tc, tester) async {
    final label = tc.draw(integers(min: 0, max: 999)).toString();
    await tester.pumpWidget(
      Directionality(textDirection: TextDirection.ltr, child: Text(label)),
    );
    expect(find.text(label), findsOneWidget);
  });
}
