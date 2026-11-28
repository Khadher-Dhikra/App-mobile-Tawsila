# Tawsila — Covoiturage sécurisé en Tunisie

Application mobile **Android** de covoiturage interurbain, développée avec
**Flutter / Dart**, **Riverpod**, **go_router** et **Firebase** (Authentication,
Cloud Firestore, Cloud Functions), conformément au *Cahier des charges Tawsila*
(F-01 à F-26, RG-01 à RG-16, T-01 à T-15).

Interface en français, montants en dinars tunisiens (TND), **24 gouvernorats**
avec une image propre à chacun.

---

## 1. Prérequis

| Outil | Version conseillée |
|---|---|
| Flutter (canal stable) | ≥ 3.35 (Dart ≥ 3.9) |
| Android Studio + SDK Android | API 34+ ; un émulateur ou un téléphone Android 7.0+ |
| Node.js | 22 (Cloud Functions et outils Firebase) |
| Firebase CLI | `npm install -g firebase-tools` |
| FlutterFire CLI | `dart pub global activate flutterfire_cli` |
| Java | 17+ (uniquement pour les émulateurs Firebase) |

---

## 2. Installation (une seule fois)

Le dépôt contient le code (`lib/`, `test/`, `functions/`, règles Firestore…),
mais pas le dossier `android/`, qui est généré par Flutter :

```bash
cd tawsila
flutter create --platforms=android --org tn.tawsila --project-name tawsila .
dart run tools/setup_android.dart      # icône, nom « Tawsila », INTERNET, minSdk 23
flutter pub get
```

`flutter create` ne remplace aucun fichier existant (`lib/main.dart`,
`test/widget_test.dart`, `pubspec.yaml` sont conservés).

---

## 3. Configuration Firebase

1. Sur <https://console.firebase.google.com>, créez un projet (ex. `tawsila-mvp`).
2. **Authentication → Méthode de connexion** : activez **E-mail/Mot de passe**.
3. **Firestore Database** : créez la base (mode production, région `eur3` ou
   `europe-west1`).
4. Dans le terminal, à la racine du projet :

```bash
firebase login
firebase use --add            # choisissez votre projet, alias « default »
flutterfire configure --project=<ID-DU-PROJET> --platforms=android
```

`flutterfire configure` remplace `lib/firebase_options.dart` (actuellement un
fichier provisoire) et ajoute `android/app/google-services.json`. **Aucune clé
n'est inventée dans le code** (NFR-05).

5. Déployez les règles et les index :

```bash
firebase deploy --only firestore:rules,firestore:indexes
```

6. Déployez les Cloud Functions (**nécessite le forfait Blaze**, paiement à
   l'usage ; l'usage d'un MVP reste en pratique dans le quota gratuit — fixez
   une alerte de budget dans Google Cloud) :

```bash
cd functions && npm install && npm test && cd ..
firebase deploy --only functions
```

Les 8 fonctions sont déployées dans `europe-west1` : `createRide`,
`updateRide`, `cancelRide`, `requestBooking`, `respondBooking`,
`cancelBooking`, `getContact`, `confirmDeparture`.

> **Sans forfait Blaze ?** Utilisez la suite d'émulateurs Firebase (section 5) :
> tout fonctionne localement, y compris les Cloud Functions.

7. Créez un **administrateur** (consultation des signalements, F-24) :

```bash
# Console Firebase → Paramètres du projet → Comptes de service →
# « Générer une nouvelle clé privée » (NE PAS committer ce fichier)
export GOOGLE_APPLICATION_CREDENTIALS=/chemin/vers/cle.json   # Windows : set ...
cd functions && node scripts/set-admin.js admin@exemple.com
```

L'administrateur se déconnecte/reconnecte : l'entrée « Administration :
signalements » apparaît dans son profil.

---

## 4. Lancer l'application sur un téléphone Android réel

1. Sur le téléphone : **Paramètres → À propos → appuyez 7 fois sur « Numéro de
   build »**, puis **Options pour les développeurs → Débogage USB** activé.
2. Branchez le téléphone en USB et acceptez l'empreinte RSA.
3. Puis :

```bash
flutter devices                    # repérez l'identifiant du téléphone
flutter run -d <ID_DU_TELEPHONE>   # mode debug (rechargement à chaud)

# APK de démonstration (installable sans câble) :
flutter build apk --release
flutter install -d <ID_DU_TELEPHONE>
# ou : adb install -r build/app/outputs/flutter-apk/app-release.apk
```

> Le modèle généré par `flutter create` signe la version *release* avec la clé
> de debug : suffisant pour une démonstration, pas pour le Play Store.

Sur l'émulateur Android : `flutter emulators --launch <nom>` puis `flutter run`.

---

## 5. Mode local avec les émulateurs Firebase (sans Blaze)

```bash
cd functions && npm install && npm run build && cd ..
firebase emulators:start      # utilise le projet de .firebaserc (même ID que l'app)
# Interface : http://localhost:4000

# Émulateur Android (hôte = 10.0.2.2, valeur par défaut) :
flutter run --dart-define=USE_EMULATORS=true
# Téléphone réel sur le même Wi-Fi que le PC :
flutter run --dart-define=USE_EMULATORS=true --dart-define=EMULATOR_HOST=192.168.1.20
```

`flutterfire configure` doit quand même avoir été exécuté une fois (l'app a
besoin d'un `firebase_options.dart` valide, même en local).

---

## 6. Tests

```bash
flutter analyze
flutter test                              # unitaires + widgets (Dart)
cd functions && npm test                  # 26 tests de la logique serveur
cd firestore-tests && npm install && npm run test:emulator   # règles (émulateur)
```

Résultats et plan de tests manuels T-01 → T-15 : voir [`docs/TESTS.md`](docs/TESTS.md).

---

## 7. Architecture

```
lib/
  main.dart, app.dart, firebase_options.dart
  core/
    data/governorates.dart        24 gouvernorats, villes, images (liste normalisée)
    errors/app_exception.dart     messages d'erreur clairs en français
    firebase/firebase_providers.dart  instances Firebase + appels Cloud Functions
    router/app_router.dart        go_router, redirections session/profil
    theme/                        couleurs, typographie (Poppins), composants
    utils/                        validations, formatage TND/dates
    widgets/                      états chargement/vide/erreur, images, sélecteur de lieu…
  features/
    auth/          démarrage, onboarding, connexion, inscription, mot de passe oublié
    profile/       profil, édition, sécurité & confidentialité
    rides/         accueil/recherche, résultats, détail, publication, mes trajets, gestion
    bookings/      mes réservations, détail, contact
    departure/     code de départ (passager) et validation (conducteur)
    reports/       signalement
    reviews/       avis (optionnel)
    admin/         console des signalements (rôle admin)
    shell/         barre de navigation
functions/         Cloud Functions TypeScript (logique serveur de confiance)
firestore.rules    règles de sécurité ; firestore.indexes.json : index
firestore-tests/   tests des règles avec plusieurs comptes
tools/             génération des images, icônes, script Android, photos réelles
```

Chaque fonctionnalité sépare `domain/` (modèles), `data/` (dépôts + providers
Riverpod) et `presentation/` (écrans et widgets).

### Modèle de données Firestore

| Collection | Contenu | Accès client |
|---|---|---|
| `users/{uid}` | prénom, nom, gouvernorat, ville, **téléphone**, e-mail | lecture/écriture par le propriétaire seul |
| `public_profiles/{uid}` | prénom + initiale, ville | lecture par tous les connectés |
| `rides/{rideId}` | conducteur, villes, `departureAt`, `dateKey`, places totales/disponibles, contribution TND, point de rencontre, statut | lecture ; **écriture serveur uniquement** |
| `bookings/{rideId_passengerId}` | statut, copie du trajet, état du code | passager et conducteur ; écriture serveur |
| `bookings/{id}/private/departure` | code en clair + expiration | **passager seul** |
| `trip_sessions/{bookingId}` | empreinte salée du code, expiration, tentatives, statut | aucun accès client |
| `trip_codes/{empreinte}` | index d'unicité des codes | aucun accès client |
| `reports/{id}` | auteur, cible, catégorie, description, statut, note admin | création par l'auteur ; lecture/mise à jour admin |
| `reviews/{rideId_auteur_cible}` | note 1–5, commentaire | lecture ; création si admissible, une seule fois |
| `audit_logs/{id}` | trace des actions sensibles (NFR-07) | admin en lecture |

---

## 8. Correspondance avec le cahier des charges

| Exigence | Implémentation |
|---|---|
| F-01, F-02 | `features/auth` + `AppException` (e-mail déjà utilisé, mot de passe incorrect, réseau…) |
| F-03 | `EditProfileScreen` (prénom, nom, ville, téléphone tunisien validé) |
| F-04 | Carte conducteur : nom public, ville, ancienneté, note et avis |
| F-05 | `ForgotPasswordScreen` (e-mail Firebase) |
| F-06, F-07, RG-03 | `PublishRideScreen` + `RideDraft.validate` + `parseRideInput` (serveur) |
| F-08 | `Ride.displayStatus` : ouvert, complet, annulé, passé |
| F-09, RG-02, T-07 | `updateRide` / `cancelRide` vérifient le propriétaire ; règles : aucune écriture client |
| F-10, RG-08, T-12 | confirmation + `cancelRide` annule toutes les demandes dans la même transaction |
| F-11 à F-14 | recherche gouvernorat (+ ville) + date ; trajets à venir, ouverts, avec places ; état vide |
| F-15, RG-04 | une place par demande, état initial « en attente » |
| F-16 | `respondBooking` : conducteur propriétaire uniquement |
| F-17 | en attente / acceptée / refusée / annulée |
| F-18, RG-05/06/07, T-05 | transaction : décrément atomique, refus si 0 place, jamais négatif |
| F-19, T-04 | identifiant `rideId_passengerId`, refus de son propre trajet |
| F-20, RG-14, T-06 | annulation idempotente : place libérée une seule fois |
| F-21, RG-09, T-08 | téléphone dans `users` (privé) ; `getContact` après acceptation, participants seuls |
| F-22, RG-10, T-09 | code généré serveur, unique, haché+salé, expire 2 h après le départ, 5 essais max, usage unique |
| F-23, F-24, RG-11, T-10 | `ReportScreen`, `AdminReportsScreen` (revendication `admin`), aucune sanction automatique |
| F-25, RG-13, T-11 | `ReviewScreen` + règle Firestore d'admissibilité, un avis par trajet |
| F-26 | `TrustNotice` (accueil, détail, code, profil) + écran « Sécurité et confidentialité » |
| NFR-03, NFR-09, T-14 | appels idempotents, délais d'attente, aucune fausse confirmation, états mis à jour en temps réel |
| NFR-08 | conditions et politique de confidentialité résumées (à valider) |

### Écrans (12)

1 Démarrage · 2 Connexion/Inscription · 3 Accueil/Recherche · 4 Résultats ·
5 Détail du trajet · 6 Publier un trajet · 7 Mes trajets (+ gestion des
demandes) · 8 Mes réservations · 9 Confirmation du départ (code passager /
saisie conducteur) · 10 Profil · 11 Signalement · 12 Avis (optionnel).
Plus : onboarding, mot de passe oublié, complétion du profil, sécurité &
confidentialité, console admin.

---

## 9. Images des 24 gouvernorats

- Mapping centralisé : `lib/core/data/governorates.dart` →
  `assets/images/governorates/<id>.jpg` (ex. `sousse.jpg`, `ben_arous.jpg`).
- Les images actuelles sont des **illustrations originales** générées par
  `tools/generate_governorate_images.py` (un monument ou paysage propre à
  chaque gouvernorat : ribat de Sousse, amphithéâtre d'El Jem pour Mahdia,
  Grande Mosquée de Kairouan, ksour de Tataouine, dunes de Douz…).
- **Pour de vraies photographies** : remplacez simplement chaque fichier par une
  photo du même nom (paysage, ~1200×750), ou lancez :

  ```bash
  python3 tools/fetch_governorate_photos.py   # Wikimedia Commons, licences libres
  ```

  Le script sauvegarde les illustrations, recadre les photos et écrit les
  crédits dans `assets/images/governorates/ATTRIBUTIONS.md`. Vérifiez chaque
  photo et sa licence. Retour aux illustrations : `--restore`.
- Une image de secours s'affiche si un fichier est absent ou illisible.

---

## 10. Limites connues

- Pas de paiement, messagerie, GPS ni iOS (hors périmètre du cahier des charges).
- Pas de notifications push (P2) : les changements d'état apparaissent en temps
  réel dans l'application ouverte.
- Pas de photo de profil ni d'informations véhicule (P2).
- Le code de départ ne constitue pas une vérification d'identité (F-26).
- Les textes juridiques sont des résumés à faire valider avant toute mise en
  service (NFR-08) ; la réglementation tunisienne du covoiturage reste à vérifier.
- La recherche par date suppose que le téléphone est réglé sur l'heure de
  Tunisie (UTC+1).
