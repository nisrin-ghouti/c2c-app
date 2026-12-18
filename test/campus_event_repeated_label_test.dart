import 'package:c2c/core/l10n/generated/app_localizations.dart';
import 'package:c2c/features/events/domain/entities/campus_event.dart';
import 'package:c2c/features/events/presentation/widgets/campus_event_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

CampusEvent _event({String? seriesId}) {
  return CampusEvent(
    id: 'e1',
    title: 'Weekly talk',
    category: null,
    location: 'Hall',
    startsAt: DateTime(2026, 4, 1, 10),
    endsAt: DateTime(2026, 4, 1, 12),
    points: 5,
    createdBy: 'host',
    seriesId: seriesId,
  );
}

Future<void> _pump(WidgetTester tester, CampusEvent event) {
  return tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: CampusEventCard(
          event: event,
          canManage: false,
          registerBusy: false,
          onRegister: () {},
          onDelete: () {},
          onViewRegistrants: () {},
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('a repeated event card shows the Repeated label', (tester) async {
    await _pump(tester, _event(seriesId: 'series-1'));

    expect(find.text('Recurring Meetings'), findsOneWidget);
    expect(find.byIcon(Icons.sync), findsOneWidget);
  });

  testWidgets('a one-off event card has no Repeated label', (tester) async {
    await _pump(tester, _event());

    expect(find.text('Recurring Meetings'), findsNothing);
  });

  testWidgets('Arabic card puts the icon and word on the left of the date', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CampusEventCard(
            event: _event(seriesId: 'series-1'),
            canManage: false,
            registerBusy: false,
            onRegister: () {},
            onDelete: () {},
            onViewRegistrants: () {},
          ),
        ),
      ),
    );

    final icon = tester.getTopLeft(find.byIcon(Icons.sync));
    final word = tester.getTopLeft(find.text('لقاءات متكررة'));
    final date = tester.getTopLeft(find.textContaining('01.04'));

    expect(word.dx, lessThan(icon.dx));
    expect(icon.dx, lessThan(date.dx));
  });
}
