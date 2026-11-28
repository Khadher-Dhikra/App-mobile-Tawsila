// Ce fichier existe aussi pour empêcher `flutter create` de générer le test
// « compteur » par défaut (qui ne compilerait pas avec Tawsila).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/core/theme/app_theme.dart';
import 'package:tawsila/core/widgets/common.dart';
import 'package:tawsila/core/widgets/location_picker.dart';
import 'package:tawsila/core/widgets/state_views.dart';
import 'package:tawsila/core/widgets/status_chip.dart';
import 'package:tawsila/features/bookings/domain/booking.dart';
import 'package:tawsila/features/rides/domain/ride.dart';

Widget wrap(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('états de chargement, vide et erreur', (tester) async {
    await tester.pumpWidget(wrap(const LoadingView(message: 'Chargement')));
    expect(find.text('Chargement'), findsOneWidget);

    var retried = false;
    await tester.pumpWidget(
      wrap(
        EmptyView(
          icon: Icons.search_off_rounded,
          title: 'Aucun trajet trouvé',
          message: 'Essayez une autre date.',
          actionLabel: 'Réessayer',
          onAction: () => retried = true,
        ),
      ),
    );
    await tester.tap(find.text('Réessayer'));
    expect(retried, isTrue);

    await tester.pumpWidget(wrap(ErrorView(error: Exception('x'))));
    expect(find.textContaining('erreur inattendue'), findsOneWidget);
  });

  testWidgets('libellés des statuts en français (F-08, F-17)', (tester) async {
    for (final (s, label) in [
      (RideDisplayStatus.open, 'Ouvert'),
      (RideDisplayStatus.full, 'Complet'),
      (RideDisplayStatus.cancelled, 'Annulé'),
      (RideDisplayStatus.past, 'Passé'),
    ]) {
      await tester.pumpWidget(wrap(StatusChip.ride(s)));
      expect(find.text(label), findsOneWidget);
    }
    for (final (s, label) in [
      (BookingStatus.pending, 'En attente'),
      (BookingStatus.accepted, 'Acceptée'),
      (BookingStatus.rejected, 'Refusée'),
      (BookingStatus.cancelled, 'Annulée'),
    ]) {
      await tester.pumpWidget(wrap(StatusChip.booking(s)));
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('bouton principal : pas de double envoi pendant le chargement', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      wrap(PrimaryButton(label: 'Envoyer', loading: true, onPressed: () => taps++)),
    );
    await tester.tap(find.byType(FilledButton));
    expect(taps, 0);
  });

  testWidgets('sélection d’un lieu : gouvernorat puis ville', (tester) async {
    PlaceSelection? selected;
    await tester.pumpWidget(
      wrap(
        StatefulBuilder(
          builder: (context, setState) => PlaceField(
            label: 'Départ',
            icon: Icons.trip_origin_rounded,
            value: selected,
            onChanged: (p) => setState(() => selected = p),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Choisir une ville'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'sfax');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sfax').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sakiet Ezzit'));
    await tester.pumpAndSettle();
    expect(
      selected,
      const PlaceSelection(governorateId: 'sfax', city: 'Sakiet Ezzit'),
    );
    expect(find.text('Sakiet Ezzit'), findsOneWidget);
  });
}
