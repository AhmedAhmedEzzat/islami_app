import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sakina/core/widgets/share_card.dart';

void main() {
  testWidgets('a share card always carries its source and the app name', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ShareCardFace(
              heading: 'عيد مبارك',
              text: 'تقبّل الله منا ومنكم',
              translation: 'May Allah accept it from us and from you.',
              citation: 'Ibn Hajar, Fath al-Bari',
            ),
          ),
        ),
      ),
    );
    expect(find.text('عيد مبارك'), findsOneWidget);
    expect(find.text('تقبّل الله منا ومنكم'), findsOneWidget);
    expect(find.text('Ibn Hajar, Fath al-Bari'), findsOneWidget);
    expect(find.text('Sakina'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
