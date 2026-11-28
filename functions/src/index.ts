/**
 * Cloud Functions de Tawsila — logique serveur de confiance.
 *
 * Toutes les fonctions sont « callable » (authentification Firebase vérifiée
 * automatiquement) et déployées dans la région europe-west1.
 */
import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { setGlobalOptions } from 'firebase-functions/v2';
import { CallableRequest, HttpsError, onCall } from 'firebase-functions/v2/https';
import { logger } from 'firebase-functions';

import { FirestoreStore } from './firestoreStore';
import * as svc from './services';
import { ServiceError } from './store';

initializeApp();
setGlobalOptions({ region: 'europe-west1', maxInstances: 10 });

const store = new FirestoreStore(getFirestore());

function uidOf(req: CallableRequest<unknown>): string {
  if (!req.auth?.uid) {
    throw new HttpsError('unauthenticated', 'Connectez-vous pour continuer.');
  }
  return req.auth.uid;
}

function payload(req: CallableRequest<unknown>): Record<string, unknown> {
  const d = req.data;
  if (!d || typeof d !== 'object' || Array.isArray(d)) {
    throw new HttpsError('invalid-argument', 'Requête invalide.');
  }
  return d as Record<string, unknown>;
}

function idField(data: Record<string, unknown>, field: string): string {
  const v = data[field];
  if (typeof v !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(v)) {
    throw new HttpsError('invalid-argument', `Paramètre « ${field} » invalide.`);
  }
  return v;
}

/** Exécute une opération et traduit les erreurs en HttpsError lisibles. */
function handler<T>(op: (uid: string, data: Record<string, unknown>) => Promise<T>) {
  return onCall(async (req) => {
    const uid = uidOf(req);
    const data = payload(req);
    try {
      return await op(uid, data);
    } catch (e) {
      if (e instanceof HttpsError) throw e;
      if (e instanceof ServiceError) throw new HttpsError(e.code, e.message);
      logger.error('Erreur inattendue', e);
      throw new HttpsError('internal', 'Erreur serveur, réessayez plus tard.');
    }
  });
}

export const createRide = handler((uid, d) =>
  svc.createRide(store, uid, idField(d, 'rideId'), d),
);

export const updateRide = handler((uid, d) =>
  svc.updateRide(store, uid, idField(d, 'rideId'), d),
);

export const cancelRide = handler((uid, d) =>
  svc.cancelRide(store, uid, idField(d, 'rideId')),
);

export const requestBooking = handler((uid, d) =>
  svc.requestBooking(store, uid, idField(d, 'rideId')),
);

export const respondBooking = handler((uid, d) => {
  if (typeof d.accept !== 'boolean') {
    throw new HttpsError('invalid-argument', 'Paramètre « accept » invalide.');
  }
  return svc.respondBooking(store, uid, idField(d, 'bookingId'), d.accept);
});

export const cancelBooking = handler((uid, d) =>
  svc.cancelBooking(store, uid, idField(d, 'bookingId')),
);

export const getContact = handler((uid, d) =>
  svc.getContact(store, uid, idField(d, 'bookingId')),
);

export const confirmDeparture = handler(async (uid, d) => {
  if (typeof d.code !== 'string') {
    throw new HttpsError('invalid-argument', 'Code manquant.');
  }
  const result = await svc.confirmDeparture(store, uid, idField(d, 'bookingId'), d.code);
  if (!result.ok) {
    // L'échec (tentative comptée) est déjà enregistré en base.
    throw new HttpsError('failed-precondition', svc.departureErrorMessage(result), {
      reason: result.reason,
      remaining: result.remaining,
    });
  }
  return { ok: true };
});
