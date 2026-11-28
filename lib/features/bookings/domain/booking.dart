import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/firestore_parsing.dart';

/// États d'une demande (F-17).
enum BookingStatus { pending, accepted, rejected, cancelled }

/// État du code de départ, recopié par le serveur sur la réservation.
enum DepartureStatus { none, active, confirmed, locked, cancelled }

class Booking {
  const Booking({
    required this.id,
    required this.rideId,
    required this.passengerId,
    required this.driverId,
    required this.passengerName,
    required this.driverName,
    required this.status,
    required this.fromGovernorate,
    required this.fromCity,
    required this.toGovernorate,
    required this.toCity,
    required this.departureAt,
    required this.priceTnd,
    required this.meetingPoint,
    required this.departureStatus,
    this.codeExpiresAt,
    this.departureConfirmedAt,
    this.cancelledBy,
    this.cancelReason,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String rideId;
  final String passengerId;
  final String driverId;
  final String passengerName;
  final String driverName;
  final BookingStatus status;
  final String fromGovernorate;
  final String fromCity;
  final String toGovernorate;
  final String toCity;
  final DateTime departureAt;
  final double priceTnd;
  final String meetingPoint;
  final DepartureStatus departureStatus;
  final DateTime? codeExpiresAt;
  final DateTime? departureConfirmedAt;

  /// `passenger`, `driver` ou `system`.
  final String? cancelledBy;

  /// Ex. `ride_cancelled`.
  final String? cancelReason;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isActive =>
      status == BookingStatus.pending || status == BookingStatus.accepted;

  bool get isPast => departureAt.isBefore(DateTime.now());

  bool get codeExpired =>
      codeExpiresAt != null && codeExpiresAt!.isBefore(DateTime.now());

  bool get canCancel => isActive && !isPast &&
      departureStatus != DepartureStatus.confirmed;

  static BookingStatus _status(String s) => switch (s) {
    'accepted' => BookingStatus.accepted,
    'rejected' => BookingStatus.rejected,
    'cancelled' => BookingStatus.cancelled,
    _ => BookingStatus.pending,
  };

  static DepartureStatus _departure(String s) => switch (s) {
    'active' => DepartureStatus.active,
    'confirmed' => DepartureStatus.confirmed,
    'locked' => DepartureStatus.locked,
    'cancelled' => DepartureStatus.cancelled,
    _ => DepartureStatus.none,
  };

  factory Booking.fromMap(String id, Map<String, dynamic> d) => Booking(
    id: id,
    rideId: readString(d['rideId']),
    passengerId: readString(d['passengerId']),
    driverId: readString(d['driverId']),
    passengerName: readString(d['passengerName'], 'Passager'),
    driverName: readString(d['driverName'], 'Conducteur'),
    status: _status(readString(d['status'], 'pending')),
    fromGovernorate: readString(d['fromGov']),
    fromCity: readString(d['fromCity']),
    toGovernorate: readString(d['toGov']),
    toCity: readString(d['toCity']),
    departureAt:
        readDate(d['departureAt']) ?? DateTime.fromMillisecondsSinceEpoch(0),
    priceTnd: readDouble(d['priceTnd']),
    meetingPoint: readString(d['meetingPoint']),
    departureStatus: _departure(readString(d['departureStatus'], 'none')),
    codeExpiresAt: readDate(d['codeExpiresAt']),
    departureConfirmedAt: readDate(d['departureConfirmedAt']),
    cancelledBy: d['cancelledBy'] as String?,
    cancelReason: d['cancelReason'] as String?,
    createdAt: readDate(d['createdAt']),
    updatedAt: readDate(d['updatedAt']),
  );

  factory Booking.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) =>
      Booking.fromMap(doc.id, doc.data() ?? const {});
}

/// Code de départ visible uniquement par le passager (F-22).
class DepartureCode {
  const DepartureCode({required this.code, required this.expiresAt});

  final String code;
  final DateTime expiresAt;

  bool get expired => expiresAt.isBefore(DateTime.now());
}

/// Coordonnées révélées après acceptation (F-21).
class ContactInfo {
  const ContactInfo({required this.name, required this.phone});

  final String name;
  final String phone;
}
