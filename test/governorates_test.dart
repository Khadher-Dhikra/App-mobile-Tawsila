import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawsila/core/data/governorates.dart';
import 'package:tawsila/core/widgets/governorate_image.dart';

void main() {
  group('Liste des gouvernorats', () {
    test('contient exactement les 24 gouvernorats tunisiens', () {
      expect(kGovernorates.length, 24);
      final names = kGovernorates.map((g) => g.name).toSet();
      expect(names, {
        'Tunis', 'Ariana', 'Ben Arous', 'Manouba', 'Nabeul', 'Zaghouan',
        'Bizerte', 'Béja', 'Jendouba', 'Le Kef', 'Siliana', 'Sousse',
        'Monastir', 'Mahdia', 'Sfax', 'Kairouan', 'Kasserine', 'Sidi Bouzid',
        'Gabès', 'Médenine', 'Tataouine', 'Gafsa', 'Tozeur', 'Kébili',
      });
    });

    test('identifiants uniques et villes non vides', () {
      final ids = kGovernorates.map((g) => g.id).toSet();
      expect(ids.length, 24);
      for (final g in kGovernorates) {
        expect(g.cities, isNotEmpty, reason: g.id);
        expect(g.cities.toSet().length, g.cities.length, reason: g.id);
      }
    });

    test('chaque gouvernorat a sa propre image, distincte, présente', () {
      final paths = <String>{};
      final sizes = <int>{};
      for (final g in kGovernorates) {
        expect(g.imageAsset, 'assets/images/governorates/${g.id}.jpg');
        final file = File(g.imageAsset);
        expect(file.existsSync(), isTrue, reason: 'image manquante ${g.id}');
        paths.add(g.imageAsset);
        sizes.add(file.lengthSync());
      }
      expect(paths.length, 24);
      // Contenus différents (aucune image générique réutilisée).
      expect(sizes.length, greaterThan(20));
    });

    test('recherche par identifiant et validation des villes', () {
      expect(governorateById('sfax')?.name, 'Sfax');
      expect(governorateById('inconnu'), isNull);
      expect(governorateName('le_kef'), 'Le Kef');
      expect(isValidCity('sousse', 'Msaken'), isTrue);
      expect(isValidCity('sousse', 'Sfax'), isFalse);
    });
  });

  group('GovernorateImage', () {
    testWidgets('affiche l’image du gouvernorat sélectionné', (tester) async {
      for (final g in kGovernorates) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: GovernorateImage(governorateId: g.id, height: 100),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final image = tester.widget<Image>(find.byType(Image));
        final provider = image.image;
        final asset = provider is ResizeImage
            ? provider.imageProvider as AssetImage
            : provider as AssetImage;
        expect(asset.assetName, g.imageAsset);
      }
    });

    testWidgets('change immédiatement d’image (Sousse → Sfax)', (tester) async {
      var id = 'sousse';
      late StateSetter setter;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setter = setState;
                return GovernorateImage(governorateId: id, height: 100);
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sousse')), findsOneWidget);

      setter(() => id = 'sfax');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sfax')), findsOneWidget);
      expect(find.byKey(const ValueKey('sousse')), findsNothing);
    });

    testWidgets('identifiant inconnu : espace réservé sans erreur', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: GovernorateImage(governorateId: null)),
        ),
      );
      expect(find.byIcon(Icons.landscape_rounded), findsOneWidget);
    });
  });
}
