/**
 * Logique serveur de confiance de Tawsila (RG-07, RG-12, RG-14).
 *
 * Toutes les opérations sensibles s'exécutent dans une transaction : deux
 * requêtes simultanées ne peuvent pas attribuer la même place, et répéter une
 * requête (perte de réseau, double clic) ne produit aucun effet supplémentaire.
 */
import {
  CODE_MAX_ATTEMPTS,
  CODE_VALIDITY_AFTER_DEPARTURE_MS,
  codeFingerprint,
  dateKey,
  generateCode,
  hashCode,
  newSalt,
  normalizeCode,
  parseRideInput,
  publicName,
  safeEqualHex,
} from './rules';
import { DocData, ServiceError, Store, Tx } from './store';

const asDate = (v: unknown): Date | null => (v instanceof Date ? v : null);
const asNum = (v: unknown): number => (typeof v === 'number' ? v : 0);
const asStr = (v: unknown): string => (typeof v === 'string' ? v : '');

export const bookingId = (rideId: string, passengerId: string) =>
  `${rideId}_${passengerId}`;

function audit(tx: Tx, now: Date, action: string, actorId: string, data: DocData) {
  const id = `${now.getTime()}_${Math.random().toString(36).slice(2, 10)}`;
  tx.set(`audit_logs/${id}`, { action, actorId, ...data, at: now });
}

async function requireProfile(tx: Tx, uid: string): Promise<DocData> {
  const profile = await tx.get(`users/${uid}`);
  if (!profile || !asStr(profile.firstName) || !asStr(profile.phone)) {
    throw new ServiceError(
      'failed-precondition',
      'Complétez votre profil (prénom, nom, ville, téléphone) avant de continuer.',
    );
  }
  return profile;
}

function rideStatusFor(seatsAvailable: number): 'open' | 'full' {
  return seatsAvailable <= 0 ? 'full' : 'open';
}

// ---------------------------------------------------------------------------
// Trajets
// ---------------------------------------------------------------------------

/** Publication (F-06, F-07). Idempotente grâce à l'identifiant client. */
export async function createRide(
  store: Store,
  uid: string,
  rideId: string,
  raw: Record<string, unknown>,
): Promise<{ rideId: string }> {
  if (!/^[A-Za-z0-9]{10,40}$/.test(rideId)) {
    throw new ServiceError('invalid-argument', 'Identifiant de trajet invalide.');
  }
  const now = store.now();
  const input = parseRideInput(raw, now);
  return store.runTransaction(async (tx) => {
    const profile = await requireProfile(tx, uid);
    const existing = await tx.get(`rides/${rideId}`);
    if (existing) {
      if (existing.driverId === uid) return { rideId }; // nouvelle tentative
      throw new ServiceError('already-exists', 'Identifiant déjà utilisé.');
    }
    tx.set(`rides/${rideId}`, {
      driverId: uid,
      driverName: publicName(profile.firstName, profile.lastName),
      fromGov: input.fromGov,
      fromCity: input.fromCity,
      toGov: input.toGov,
      toCity: input.toCity,
      departureAt: input.departureAt,
      dateKey: dateKey(input.departureAt),
      seatsTotal: input.seats,
      seatsAvailable: input.seats,
      priceTnd: input.priceTnd,
      meetingPoint: input.meetingPoint,
      description: input.description,
      status: 'open',
      createdAt: now,
      updatedAt: now,
    });
    audit(tx, now, 'ride.create', uid, { rideId });
    return { rideId };
  });
}

/** Modification par le conducteur propriétaire uniquement (F-09). */
export async function updateRide(
  store: Store,
  uid: string,
  rideId: string,
  raw: Record<string, unknown>,
): Promise<{ ok: true }> {
  const now = store.now();
  const input = parseRideInput(raw, now);
  return store.runTransaction(async (tx) => {
    const ride = await tx.get(`rides/${rideId}`);
    if (!ride) throw new ServiceError('not-found', 'Trajet introuvable.');
    if (ride.driverId !== uid) {
      throw new ServiceError('permission-denied', 'Seul le conducteur peut modifier ce trajet.');
    }
    if (ride.status === 'cancelled') {
      throw new ServiceError('failed-precondition', 'Ce trajet est annulé.');
    }
    const currentDeparture = asDate(ride.departureAt);
    if (currentDeparture && currentDeparture.getTime() <= now.getTime()) {
      throw new ServiceError('failed-precondition', 'Ce trajet est déjà passé.');
    }
    const taken = asNum(ride.seatsTotal) - asNum(ride.seatsAvailable);
    if (taken > 0) {
      const changed =
        input.fromGov !== ride.fromGov ||
        input.fromCity !== ride.fromCity ||
        input.toGov !== ride.toGov ||
        input.toCity !== ride.toCity ||
        input.departureAt.getTime() !== currentDeparture?.getTime() ||
        input.priceTnd !== ride.priceTnd;
      if (changed) {
        throw new ServiceError(
          'failed-precondition',
          'Des passagers sont acceptés : itinéraire, date et contribution ne '
            + 'peuvent plus être modifiés.',
        );
      }
    }
    if (input.seats < taken) {
      throw new ServiceError(
        'failed-precondition',
        `Vous avez déjà accepté ${taken} passager(s) : le nombre de places ne `
          + 'peut pas être inférieur.',
      );
    }
    const bookings = await tx.queryEq('bookings', 'rideId', rideId);
    const seatsAvailable = input.seats - taken;
    tx.update(`rides/${rideId}`, {
      fromGov: input.fromGov,
      fromCity: input.fromCity,
      toGov: input.toGov,
      toCity: input.toCity,
      departureAt: input.departureAt,
      dateKey: dateKey(input.departureAt),
      seatsTotal: input.seats,
      seatsAvailable,
      status: rideStatusFor(seatsAvailable),
      priceTnd: input.priceTnd,
      meetingPoint: input.meetingPoint,
      description: input.description,
      updatedAt: now,
    });
    // Les réservations actives gardent une copie à jour du trajet.
    for (const b of bookings) {
      if (b.data.status === 'pending' || b.data.status === 'accepted') {
        tx.update(`bookings/${b.id}`, {
          fromGov: input.fromGov,
          fromCity: input.fromCity,
          toGov: input.toGov,
          toCity: input.toCity,
          departureAt: input.departureAt,
          priceTnd: input.priceTnd,
          meetingPoint: input.meetingPoint,
          updatedAt: now,
        });
      }
    }
    audit(tx, now, 'ride.update', uid, { rideId });
    return { ok: true as const };
  });
}

/**
 * Annulation par le conducteur (F-10, RG-08, RG-16, T-12) : le trajet est
 * fermé et toutes les demandes actives sont annulées de façon cohérente.
 */
export async function cancelRide(
  store: Store,
  uid: string,
  rideId: string,
): Promise<{ ok: true; cancelledBookings: number }> {
  const now = store.now();
  return store.runTransaction(async (tx) => {
    const ride = await tx.get(`rides/${rideId}`);
    if (!ride) throw new ServiceError('not-found', 'Trajet introuvable.');
    if (ride.driverId !== uid) {
      throw new ServiceError('permission-denied', 'Seul le conducteur peut annuler ce trajet.');
    }
    if (ride.status === 'cancelled') return { ok: true as const, cancelledBookings: 0 };
    const dep = asDate(ride.departureAt);
    if (dep && dep.getTime() <= now.getTime()) {
      throw new ServiceError('failed-precondition', 'Un trajet passé ne peut plus être annulé.');
    }
    const bookings = await tx.queryEq('bookings', 'rideId', rideId);
    const active = bookings.filter(
      (b) => b.data.status === 'pending' || b.data.status === 'accepted',
    );
    const sessions = new Map<string, DocData | null>();
    for (const b of active) {
      if (b.data.status === 'accepted') {
        sessions.set(b.id, await tx.get(`trip_sessions/${b.id}`));
      }
    }
    // --- écritures ---
    tx.update(`rides/${rideId}`, { status: 'cancelled', cancelledAt: now, updatedAt: now });
    for (const b of active) {
      tx.update(`bookings/${b.id}`, {
        status: 'cancelled',
        cancelledBy: 'driver',
        cancelReason: 'ride_cancelled',
        departureStatus: b.data.status === 'accepted' ? 'cancelled' : 'none',
        updatedAt: now,
      });
      if (sessions.get(b.id)) {
        tx.update(`trip_sessions/${b.id}`, { status: 'cancelled', updatedAt: now });
        tx.delete(`bookings/${b.id}/private/departure`);
      }
    }
    audit(tx, now, 'ride.cancel', uid, { rideId, bookings: active.length });
    return { ok: true as const, cancelledBookings: active.length };
  });
}

// ---------------------------------------------------------------------------
// Réservations
// ---------------------------------------------------------------------------

/**
 * Demande d'une place (F-15, F-19, RG-04, RG-16, T-04). Une seule demande
 * active par passager et par trajet (identifiant déterministe).
 */
export async function requestBooking(
  store: Store,
  uid: string,
  rideId: string,
): Promise<{ bookingId: string; status: string }> {
  const now = store.now();
  const id = bookingId(rideId, uid);
  return store.runTransaction(async (tx) => {
    const ride = await tx.get(`rides/${rideId}`);
    if (!ride) throw new ServiceError('not-found', 'Trajet introuvable.');
    const profile = await requireProfile(tx, uid);
    const existing = await tx.get(`bookings/${id}`);

    if (ride.driverId === uid) {
      throw new ServiceError(
        'failed-precondition',
        'Vous ne pouvez pas réserver votre propre trajet.',
      );
    }
    if (existing && (existing.status === 'pending' || existing.status === 'accepted')) {
      // Nouvelle tentative ou double demande : aucun doublon (F-19).
      return { bookingId: id, status: asStr(existing.status) };
    }
    if (existing && existing.status === 'rejected') {
      throw new ServiceError(
        'failed-precondition',
        'Le conducteur a déjà refusé votre demande pour ce trajet.',
      );
    }
    if (ride.status === 'cancelled') {
      throw new ServiceError('failed-precondition', 'Ce trajet a été annulé.');
    }
    const dep = asDate(ride.departureAt);
    if (!dep || dep.getTime() <= now.getTime()) {
      throw new ServiceError('failed-precondition', 'Ce trajet est déjà passé.');
    }
    if (asNum(ride.seatsAvailable) <= 0) {
      throw new ServiceError('failed-precondition', 'Ce trajet est complet.');
    }
    tx.set(`bookings/${id}`, {
      rideId,
      passengerId: uid,
      driverId: ride.driverId,
      passengerName: publicName(profile.firstName, profile.lastName),
      driverName: asStr(ride.driverName),
      status: 'pending',
      seats: 1,
      fromGov: ride.fromGov,
      fromCity: ride.fromCity,
      toGov: ride.toGov,
      toCity: ride.toCity,
      departureAt: dep,
      priceTnd: ride.priceTnd,
      meetingPoint: ride.meetingPoint,
      departureStatus: 'none',
      codeExpiresAt: null,
      departureConfirmedAt: null,
      cancelledBy: null,
      cancelReason: null,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    });
    audit(tx, now, 'booking.request', uid, { rideId, bookingId: id });
    return { bookingId: id, status: 'pending' };
  });
}

/**
 * Acceptation ou refus par le conducteur (F-16, F-18, RG-05, RG-06, T-05).
 * L'acceptation décrémente la place et génère le code de départ dans la
 * même transaction : la dernière place ne peut être attribuée qu'une fois.
 */
export async function respondBooking(
  store: Store,
  uid: string,
  id: string,
  accept: boolean,
): Promise<{ status: string }> {
  const now = store.now();
  return store.runTransaction(async (tx) => {
    const booking = await tx.get(`bookings/${id}`);
    if (!booking) throw new ServiceError('not-found', 'Demande introuvable.');
    if (booking.driverId !== uid) {
      throw new ServiceError(
        'permission-denied',
        'Seul le conducteur du trajet peut répondre à cette demande.',
      );
    }
    const rideId = asStr(booking.rideId);
    const ride = await tx.get(`rides/${rideId}`);
    if (!ride || ride.driverId !== uid) {
      throw new ServiceError('permission-denied', 'Trajet introuvable ou non autorisé.');
    }

    if (!accept) {
      if (booking.status === 'rejected') return { status: 'rejected' };
      if (booking.status !== 'pending') {
        throw new ServiceError('failed-precondition', 'Cette demande n’est plus en attente.');
      }
      tx.update(`bookings/${id}`, { status: 'rejected', updatedAt: now });
      audit(tx, now, 'booking.reject', uid, { bookingId: id, rideId });
      return { status: 'rejected' };
    }

    if (booking.status === 'accepted') return { status: 'accepted' }; // idempotent
    if (booking.status !== 'pending') {
      throw new ServiceError('failed-precondition', 'Cette demande n’est plus en attente.');
    }
    if (ride.status === 'cancelled') {
      throw new ServiceError('failed-precondition', 'Ce trajet a été annulé.');
    }
    const dep = asDate(ride.departureAt);
    if (!dep || dep.getTime() <= now.getTime()) {
      throw new ServiceError('failed-precondition', 'Ce trajet est déjà passé.');
    }
    const available = asNum(ride.seatsAvailable);
    if (available <= 0) {
      throw new ServiceError(
        'failed-precondition',
        'Plus aucune place disponible : cette demande ne peut pas être acceptée.',
      );
    }

    // Code unique : on vérifie que l'empreinte n'est pas déjà réservée.
    let code = '';
    let fingerprint = '';
    for (let i = 0; i < 5; i++) {
      const candidate = generateCode();
      const fp = codeFingerprint(candidate);
      const taken = await tx.get(`trip_codes/${fp}`);
      if (!taken) {
        code = candidate;
        fingerprint = fp;
        break;
      }
    }
    if (!code) {
      throw new ServiceError('resource-exhausted', 'Génération du code impossible, réessayez.');
    }

    const expiresAt = new Date(dep.getTime() + CODE_VALIDITY_AFTER_DEPARTURE_MS);
    const salt = newSalt();
    const left = available - 1;

    // --- écritures ---
    tx.update(`rides/${rideId}`, {
      seatsAvailable: left,
      status: rideStatusFor(left),
      updatedAt: now,
    });
    tx.update(`bookings/${id}`, {
      status: 'accepted',
      departureStatus: 'active',
      codeExpiresAt: expiresAt,
      acceptedAt: now,
      updatedAt: now,
    });
    tx.set(`trip_codes/${fingerprint}`, { bookingId: id, createdAt: now });
    tx.set(`trip_sessions/${id}`, {
      bookingId: id,
      rideId,
      driverId: uid,
      passengerId: booking.passengerId,
      codeHash: hashCode(code, salt),
      salt,
      codeFingerprint: fingerprint,
      expiresAt,
      attempts: 0,
      maxAttempts: CODE_MAX_ATTEMPTS,
      status: 'active',
      usedAt: null,
      createdAt: now,
      updatedAt: now,
    });
    // Copie lisible uniquement par le passager (règles Firestore).
    tx.set(`bookings/${id}/private/departure`, {
      code,
      expiresAt,
      passengerId: booking.passengerId,
    });
    audit(tx, now, 'booking.accept', uid, { bookingId: id, rideId, seatsLeft: left });
    return { status: 'accepted' };
  });
}

/**
 * Annulation par le passager (F-20, RG-14, T-06) : si la réservation était
 * acceptée, la place est libérée UNE seule fois.
 */
export async function cancelBooking(
  store: Store,
  uid: string,
  id: string,
): Promise<{ status: string; seatReleased: boolean }> {
  const now = store.now();
  return store.runTransaction(async (tx) => {
    const booking = await tx.get(`bookings/${id}`);
    if (!booking) throw new ServiceError('not-found', 'Réservation introuvable.');
    if (booking.passengerId !== uid) {
      throw new ServiceError(
        'permission-denied',
        'Seul le passager peut annuler sa réservation.',
      );
    }
    const rideId = asStr(booking.rideId);
    const ride = await tx.get(`rides/${rideId}`);
    const session =
      booking.status === 'accepted' ? await tx.get(`trip_sessions/${id}`) : null;

    if (booking.status === 'cancelled') return { status: 'cancelled', seatReleased: false };
    if (booking.status === 'rejected') {
      throw new ServiceError('failed-precondition', 'Cette demande a déjà été refusée.');
    }
    if (booking.departureStatus === 'confirmed') {
      throw new ServiceError(
        'failed-precondition',
        'Le départ a déjà été confirmé : la réservation ne peut plus être annulée.',
      );
    }
    const dep = asDate(booking.departureAt);
    if (dep && dep.getTime() <= now.getTime()) {
      throw new ServiceError('failed-precondition', 'Ce trajet est déjà passé.');
    }

    let seatReleased = false;
    if (booking.status === 'accepted' && ride && ride.status !== 'cancelled') {
      const total = asNum(ride.seatsTotal);
      const next = Math.min(total, asNum(ride.seatsAvailable) + 1);
      tx.update(`rides/${rideId}`, {
        seatsAvailable: next,
        status: rideStatusFor(next),
        updatedAt: now,
      });
      seatReleased = true;
    }
    tx.update(`bookings/${id}`, {
      status: 'cancelled',
      cancelledBy: 'passenger',
      cancelReason: null,
      departureStatus: booking.status === 'accepted' ? 'cancelled' : 'none',
      updatedAt: now,
    });
    if (session) {
      tx.update(`trip_sessions/${id}`, { status: 'cancelled', updatedAt: now });
      tx.delete(`bookings/${id}/private/departure`);
    }
    audit(tx, now, 'booking.cancel', uid, { bookingId: id, rideId, seatReleased });
    return { status: 'cancelled', seatReleased };
  });
}

/**
 * Coordonnées après acceptation, uniquement pour les deux participants
 * (F-21, RG-09, RG-15, T-08).
 */
export async function getContact(
  store: Store,
  uid: string,
  id: string,
): Promise<{ name: string; phone: string }> {
  return store.runTransaction(async (tx) => {
    const booking = await tx.get(`bookings/${id}`);
    if (!booking) throw new ServiceError('not-found', 'Réservation introuvable.');
    const isPassenger = booking.passengerId === uid;
    const isDriver = booking.driverId === uid;
    if (!isPassenger && !isDriver) {
      throw new ServiceError('permission-denied', 'Accès refusé.');
    }
    if (booking.status !== 'accepted') {
      throw new ServiceError(
        'permission-denied',
        'Les coordonnées ne sont visibles qu’après acceptation de la réservation.',
      );
    }
    const ride = await tx.get(`rides/${asStr(booking.rideId)}`);
    if (!ride || ride.status === 'cancelled') {
      throw new ServiceError('failed-precondition', 'Ce trajet a été annulé.');
    }
    const otherId = asStr(isPassenger ? booking.driverId : booking.passengerId);
    const other = await tx.get(`users/${otherId}`);
    if (!other) throw new ServiceError('not-found', 'Profil introuvable.');
    return {
      name: `${asStr(other.firstName)} ${asStr(other.lastName)}`.trim(),
      phone: asStr(other.phone),
    };
  });
}

export type DepartureResult =
  | { ok: true }
  | {
      ok: false;
      reason: 'wrong' | 'expired' | 'used' | 'locked' | 'cancelled';
      remaining: number;
    };

/**
 * Validation du code de départ par le conducteur (F-22, RG-10, T-09).
 * Contrôle : autorisation, état de la réservation, expiration, usage unique
 * et nombre de tentatives. Les échecs sont enregistrés (tentatives) avant
 * que l'erreur ne soit renvoyée.
 */
export async function confirmDeparture(
  store: Store,
  uid: string,
  id: string,
  rawCode: string,
): Promise<DepartureResult> {
  const now = store.now();
  const code = normalizeCode(rawCode);
  if (!/^[A-Z0-9]{6}$/.test(code)) {
    throw new ServiceError('invalid-argument', 'Le code contient 6 caractères.');
  }
  return store.runTransaction(async (tx): Promise<DepartureResult> => {
    const booking = await tx.get(`bookings/${id}`);
    if (!booking) throw new ServiceError('not-found', 'Réservation introuvable.');
    if (booking.driverId !== uid) {
      throw new ServiceError(
        'permission-denied',
        'Seul le conducteur du trajet peut confirmer le départ.',
      );
    }
    const session = await tx.get(`trip_sessions/${id}`);
    if (booking.status !== 'accepted' || !session) {
      return { ok: false, reason: 'cancelled', remaining: 0 };
    }
    const attempts = asNum(session.attempts);
    const max = asNum(session.maxAttempts) || CODE_MAX_ATTEMPTS;
    if (session.status === 'used') return { ok: false, reason: 'used', remaining: 0 };
    if (session.status === 'locked') return { ok: false, reason: 'locked', remaining: 0 };
    if (session.status === 'cancelled') return { ok: false, reason: 'cancelled', remaining: 0 };

    const expiresAt = asDate(session.expiresAt);
    if (!expiresAt || expiresAt.getTime() <= now.getTime()) {
      tx.update(`trip_sessions/${id}`, { status: 'expired', updatedAt: now });
      return { ok: false, reason: 'expired', remaining: 0 };
    }

    const match = safeEqualHex(hashCode(code, asStr(session.salt)), asStr(session.codeHash));
    if (!match) {
      const next = attempts + 1;
      const locked = next >= max;
      tx.update(`trip_sessions/${id}`, {
        attempts: next,
        status: locked ? 'locked' : 'active',
        lastAttemptAt: now,
        updatedAt: now,
      });
      if (locked) {
        tx.update(`bookings/${id}`, { departureStatus: 'locked', updatedAt: now });
      }
      audit(tx, now, 'departure.fail', uid, { bookingId: id, attempts: next });
      return { ok: false, reason: locked ? 'locked' : 'wrong', remaining: max - next };
    }

    tx.update(`trip_sessions/${id}`, {
      status: 'used',
      usedAt: now,
      attempts: attempts + 1,
      updatedAt: now,
    });
    tx.update(`bookings/${id}`, {
      departureStatus: 'confirmed',
      departureConfirmedAt: now,
      updatedAt: now,
    });
    audit(tx, now, 'departure.confirm', uid, { bookingId: id });
    return { ok: true };
  });
}

export function departureErrorMessage(r: Exclude<DepartureResult, { ok: true }>): string {
  switch (r.reason) {
    case 'wrong':
      return `Code incorrect. Il reste ${r.remaining} essai${r.remaining > 1 ? 's' : ''}.`;
    case 'locked':
      return 'Trop de tentatives erronées : le code est désormais bloqué.';
    case 'expired':
      return 'Ce code a expiré.';
    case 'used':
      return 'Ce code a déjà été utilisé : le départ est déjà confirmé.';
    case 'cancelled':
      return 'Cette réservation n’est plus active.';
  }
}
