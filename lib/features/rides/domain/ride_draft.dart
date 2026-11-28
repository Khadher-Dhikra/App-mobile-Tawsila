/// Données saisies dans le formulaire de publication (F-06) et règles de
/// validation globales (F-07, RG-03). Classe pure, testée unitairement.
class RideDraft {
  const RideDraft({
    required this.fromGovernorate,
    required this.fromCity,
    required this.toGovernorate,
    required this.toCity,
    required this.departureAt,
    required this.seats,
    required this.priceTnd,
    required this.meetingPoint,
    this.description = '',
  });

  final String? fromGovernorate;
  final String? fromCity;
  final String? toGovernorate;
  final String? toCity;
  final DateTime? departureAt;
  final int? seats;
  final double? priceTnd;
  final String meetingPoint;
  final String description;

  /// Délai minimal entre la publication et le départ.
  static const minLead = Duration(minutes: 15);

  /// Retourne la liste des erreurs bloquantes (vide si le trajet est valide).
  List<String> validate({DateTime? now, int acceptedSeats = 0}) {
    final errors = <String>[];
    final current = now ?? DateTime.now();
    if (fromGovernorate == null || fromCity == null) {
      errors.add('Choisissez la ville de départ.');
    }
    if (toGovernorate == null || toCity == null) {
      errors.add('Choisissez la ville d’arrivée.');
    }
    if (fromCity != null &&
        toCity != null &&
        fromGovernorate == toGovernorate &&
        fromCity == toCity) {
      errors.add('La ville de départ et la ville d’arrivée sont identiques.');
    }
    if (departureAt == null) {
      errors.add('Choisissez la date et l’heure de départ.');
    } else if (departureAt!.isBefore(current.add(minLead))) {
      errors.add('Le départ doit être dans le futur (au moins 15 minutes).');
    } else if (departureAt!.isAfter(current.add(const Duration(days: 90)))) {
      errors.add('Le départ doit avoir lieu dans les 90 prochains jours.');
    }
    if (seats == null || seats! < 1) {
      errors.add('Proposez au moins une place.');
    } else if (seats! > 8) {
      errors.add('8 places maximum.');
    } else if (seats! < acceptedSeats) {
      errors.add(
        'Vous avez déjà accepté $acceptedSeats passager(s) : le nombre de '
        'places ne peut pas être inférieur.',
      );
    }
    if (priceTnd == null) {
      errors.add('Indiquez la contribution par passager.');
    } else if (priceTnd! < 0) {
      errors.add('La contribution ne peut pas être négative.');
    } else if (priceTnd! > 500) {
      errors.add('Contribution trop élevée (500 TND max).');
    }
    if (meetingPoint.trim().length < 3) {
      errors.add('Indiquez un point de rencontre précis.');
    }
    if (description.trim().length > 500) {
      errors.add('Description : 500 caractères maximum.');
    }
    return errors;
  }

  Map<String, dynamic> toPayload() => {
    'fromGov': fromGovernorate,
    'fromCity': fromCity,
    'toGov': toGovernorate,
    'toCity': toCity,
    'departureAt': departureAt!.millisecondsSinceEpoch,
    'seats': seats,
    'priceTnd': priceTnd,
    'meetingPoint': meetingPoint.trim(),
    'description': description.trim(),
  };
}
