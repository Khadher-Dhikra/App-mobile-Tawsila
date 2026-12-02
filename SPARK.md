# Mode Spark (100 % gratuit, sans Cloud Functions)

Les 8 Cloud Functions ont été remplacées par des **transactions Firestore**
exécutées dans l'application :

| Ancienne fonction | Nouveau code |
|---|---|
| createRide / updateRide / cancelRide | `lib/features/rides/data/ride_repository.dart` |
| requestBooking / respondBooking / cancelBooking | `lib/features/bookings/data/booking_repository.dart` |
| getContact | `BookingRepository.contact` (copies dans `bookings/{id}/private/*Contact`) |
| confirmDeparture | `BookingRepository.confirmDeparture` (tentatives + règles) |

Les **règles Firestore** (`firestore.rules`) valident chaque écriture : propriétaire,
transitions d'état, « une place de moins exactement » à l'acceptation, « +1 exactement »
à l'annulation, code de départ comparé côté serveur, 5 tentatives maximum.

Déploiement (aucune carte, aucun forfait Blaze) :

    firebase deploy --only firestore:rules,firestore:indexes

Limites connues par rapport à la version avec Cloud Functions :
- plus de journal d'audit (`audit_logs`) ;
- le dossier `functions/` et `firestore-tests/` ne sont plus utilisés ;
- le code de départ n'est plus haché : il est comparé par les règles Firestore.
