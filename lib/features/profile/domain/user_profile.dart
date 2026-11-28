import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/firestore_parsing.dart';

/// Profil privé (`users/{uid}`) : lisible uniquement par son propriétaire.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.firstName,
    required this.lastName,
    required this.governorate,
    required this.city,
    required this.phone,
    required this.email,
    this.createdAt,
  });

  final String uid;
  final String firstName;
  final String lastName;
  final String governorate;
  final String city;
  final String phone;
  final String email;
  final DateTime? createdAt;

  String get fullName => '$firstName $lastName'.trim();

  /// Nom affiché publiquement : prénom + initiale du nom.
  String get publicName => publicNameFrom(firstName, lastName);

  bool get isComplete =>
      firstName.isNotEmpty &&
      lastName.isNotEmpty &&
      city.isNotEmpty &&
      phone.isNotEmpty;

  static String publicNameFrom(String first, String last) =>
      last.isEmpty ? first : '$first ${last[0].toUpperCase()}.';

  factory UserProfile.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return UserProfile(
      uid: doc.id,
      firstName: readString(d['firstName']),
      lastName: readString(d['lastName']),
      governorate: readString(d['governorate']),
      city: readString(d['city']),
      phone: readString(d['phone']),
      email: readString(d['email']),
      createdAt: readDate(d['createdAt']),
    );
  }
}

/// Profil public (`public_profiles/{uid}`) : aucune coordonnée (NFR-04).
class PublicProfile {
  const PublicProfile({
    required this.uid,
    required this.displayName,
    required this.city,
    this.memberSince,
  });

  final String uid;
  final String displayName;
  final String city;
  final DateTime? memberSince;

  factory PublicProfile.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return PublicProfile(
      uid: doc.id,
      displayName: readString(d['displayName'], 'Membre Tawsila'),
      city: readString(d['city']),
      memberSince: readDate(d['createdAt']),
    );
  }
}
