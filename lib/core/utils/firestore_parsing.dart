import 'package:cloud_firestore/cloud_firestore.dart';

/// Lecture tolérante des champs Firestore.
DateTime? readDate(Object? v) {
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  return null;
}

String readString(Object? v, [String fallback = '']) =>
    v is String ? v : fallback;

int readInt(Object? v, [int fallback = 0]) =>
    v is num ? v.toInt() : fallback;

double readDouble(Object? v, [double fallback = 0]) =>
    v is num ? v.toDouble() : fallback;
