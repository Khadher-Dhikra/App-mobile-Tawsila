import assert from 'node:assert/strict';
import { beforeEach, describe, it } from 'node:test';

import { MemoryStore } from '../src/memoryStore';
import { CODE_ALPHABET, dateKey, generateCode, parseRideInput } from '../src/rules';
import * as svc from '../src/services';
import { ServiceError } from '../src/store';

const NOW = new Date('2030-01-01T08:00:00Z');
const TOMORROW = NOW.getTime() + 24 * 3600 * 1000;

const ridePayload = (over: Record<string, unknown> = {}) => ({
  fromGov: 'tunis',
  fromCity: 'Tunis',
  toGov: 'sousse',
  toCity: 'Sousse',
  departureAt: TOMORROW,
  seats: 1,
  priceTnd: 15,
  meetingPoint: 'Station Tunis Marine',
  description: '',
  ...over,
});

function user(store: MemoryStore, uid: string, first: string, phone: string) {
  store.seed(`users/${uid}`, {
    firstName: first,
    lastName: 'Test',
    city: 'Tunis',
    phone,
  });
}

async function rejects(p: Promise<unknown>, code?: string, msg?: RegExp) {
  await assert.rejects(p, (e: unknown) => {
    assert.ok(e instanceof ServiceError, `ServiceError attendu, reçu ${String(e)}`);
    if (code) assert.equal(e.code, code);
    if (msg) assert.match(e.message, msg);
    return true;
  });
}

/** Lit le code en clair visible par le passager. */
function passengerCode(store: MemoryStore, bookingId: string): string {
  const d = store.read(`bookings/${bookingId}/private/departure`);
  assert.ok(d, 'code passager absent');
  return d.code as string;
}

let store: MemoryStore;

beforeEach(() => {
  store = new MemoryStore(NOW);
  user(store, 'driver', 'Dhikra', '+21622111111');
  user(store, 'p1', 'Eya', '+21655222222');
  user(store, 'p2', 'Sami', '+21698333333');
  user(store, 'p3', 'Lina', '+21699444444');
});

async function publish(seats = 1, id = 'ride0000001') {
  await svc.createRide(store, 'driver', id, ridePayload({ seats }));
  return id;
}

describe('Publication (F-06, F-07, T-02)', () => {
  it('publie un trajet valide avec dateKey en heure de Tunisie', async () => {
    const id = await publish(3);
    const r = store.read(`rides/${id}`)!;
    assert.equal(r.status, 'open');
    assert.equal(r.seatsAvailable, 3);
    assert.equal(r.driverName, 'Dhikra T.');
    assert.equal(r.dateKey, dateKey(new Date(TOMORROW)));
  });

  it('refuse date passée, villes identiques, zéro place, montant négatif', async () => {
    const id = 'rideInvalid01';
    await rejects(svc.createRide(store, 'driver', id, ridePayload({ departureAt: NOW.getTime() - 1 })), 'invalid-argument', /futur/);
    await rejects(svc.createRide(store, 'driver', id, ridePayload({ toGov: 'tunis', toCity: 'Tunis' })), 'invalid-argument', /identiques/);
    await rejects(svc.createRide(store, 'driver', id, ridePayload({ seats: 0 })), 'invalid-argument');
    await rejects(svc.createRide(store, 'driver', id, ridePayload({ priceTnd: -2 })), 'invalid-argument');
    await rejects(svc.createRide(store, 'driver', id, ridePayload({ meetingPoint: '' })), 'invalid-argument');
    await rejects(svc.createRide(store, 'driver', id, ridePayload({ fromCity: 'Paris' })), 'invalid-argument');
    assert.equal(store.read(`rides/${id}`), null);
  });

  it('est idempotente (nouvelle tentative après coupure réseau)', async () => {
    await publish(2);
    await publish(2);
    assert.equal(store.list('rides/').length, 1);
  });

  it('exige un profil complet', async () => {
    await rejects(svc.createRide(store, 'ghost', 'rideGhost001', ridePayload()), 'failed-precondition');
  });
});

describe('Demandes de réservation (F-15, F-19, T-04)', () => {
  it('refuse de réserver son propre trajet (T-04)', async () => {
    const id = await publish();
    await rejects(svc.requestBooking(store, 'driver', id), 'failed-precondition', /propre trajet/);
  });

  it('crée une demande en attente, sans doublon', async () => {
    const id = await publish(2);
    const a = await svc.requestBooking(store, 'p1', id);
    const b = await svc.requestBooking(store, 'p1', id);
    assert.equal(a.status, 'pending');
    assert.equal(b.bookingId, a.bookingId);
    assert.equal(store.list('bookings/').length, 1);
    assert.equal(store.read(`rides/${id}`)!.seatsAvailable, 2, 'une demande ne réserve pas la place');
  });
});

describe('Acceptation atomique (F-18, RG-05, RG-06, T-05)', () => {
  it('deux acceptations simultanées pour la dernière place : une seule réussit', async () => {
    const id = await publish(1);
    const b1 = (await svc.requestBooking(store, 'p1', id)).bookingId;
    const b2 = (await svc.requestBooking(store, 'p2', id)).bookingId;

    const results = await Promise.allSettled([
      svc.respondBooking(store, 'driver', b1, true),
      svc.respondBooking(store, 'driver', b2, true),
    ]);
    const ok = results.filter((r) => r.status === 'fulfilled');
    const ko = results.filter((r) => r.status === 'rejected');
    assert.equal(ok.length, 1, 'exactement une acceptation');
    assert.equal(ko.length, 1);
    assert.match(String((ko[0] as PromiseRejectedResult).reason.message), /Plus aucune place/);

    const ride = store.read(`rides/${id}`)!;
    assert.equal(ride.seatsAvailable, 0);
    assert.equal(ride.status, 'full');
    const statuses = [store.read(`bookings/${b1}`)!.status, store.read(`bookings/${b2}`)!.status].sort();
    assert.deepEqual(statuses, ['accepted', 'pending']);
    assert.ok(store.retries >= 1, 'le conflit a bien été détecté puis rejoué');
  });

  it('stress : 20 passagers, 3 places, acceptations en parallèle → jamais négatif', async () => {
    const id = await publish(3);
    const ids: string[] = [];
    for (let i = 0; i < 20; i++) {
      user(store, `u${i}`, `User${i}`, `+2162000000${i % 10}`);
      ids.push((await svc.requestBooking(store, `u${i}`, id)).bookingId);
    }
    const results = await Promise.allSettled(
      ids.map((b) => svc.respondBooking(store, 'driver', b, true)),
    );
    assert.equal(results.filter((r) => r.status === 'fulfilled').length, 3);
    const ride = store.read(`rides/${id}`)!;
    assert.equal(ride.seatsAvailable, 0);
    const accepted = ids.filter((b) => store.read(`bookings/${b}`)!.status === 'accepted');
    assert.equal(accepted.length, 3);
    // Codes uniques par réservation.
    const codes = new Set(accepted.map((b) => passengerCode(store, b)));
    assert.equal(codes.size, 3);
  });

  it('accepter deux fois la même demande ne consomme qu’une place', async () => {
    const id = await publish(2);
    const b = (await svc.requestBooking(store, 'p1', id)).bookingId;
    await Promise.all([
      svc.respondBooking(store, 'driver', b, true),
      svc.respondBooking(store, 'driver', b, true),
    ]);
    assert.equal(store.read(`rides/${id}`)!.seatsAvailable, 1);
  });

  it('seul le conducteur propriétaire peut répondre (F-16)', async () => {
    const id = await publish(2);
    const b = (await svc.requestBooking(store, 'p1', id)).bookingId;
    await rejects(svc.respondBooking(store, 'p2', b, true), 'permission-denied');
    await rejects(svc.respondBooking(store, 'p1', b, true), 'permission-denied');
  });

  it('refus puis nouvelle demande interdite', async () => {
    const id = await publish(2);
    const b = (await svc.requestBooking(store, 'p1', id)).bookingId;
    await svc.respondBooking(store, 'driver', b, false);
    assert.equal(store.read(`bookings/${b}`)!.status, 'rejected');
    await rejects(svc.requestBooking(store, 'p1', id), 'failed-precondition', /refusé/);
  });
});

describe('Annulation (F-20, RG-14, T-06, T-12)', () => {
  it('annuler une réservation acceptée libère la place une seule fois (T-06)', async () => {
    const id = await publish(2);
    const b = (await svc.requestBooking(store, 'p1', id)).bookingId;
    await svc.respondBooking(store, 'driver', b, true);
    assert.equal(store.read(`rides/${id}`)!.seatsAvailable, 1);

    const [r1, r2] = await Promise.all([
      svc.cancelBooking(store, 'p1', b),
      svc.cancelBooking(store, 'p1', b),
    ]);
    const r3 = await svc.cancelBooking(store, 'p1', b);
    assert.equal([r1, r2, r3].filter((r) => r.seatReleased).length, 1);
    assert.equal(store.read(`rides/${id}`)!.seatsAvailable, 2);
    assert.equal(store.read(`trip_sessions/${b}`)!.status, 'cancelled');
    assert.equal(store.read(`bookings/${b}/private/departure`), null, 'code supprimé');
  });

  it('un trajet complet redevient ouvert après annulation', async () => {
    const id = await publish(1);
    const b = (await svc.requestBooking(store, 'p1', id)).bookingId;
    await svc.respondBooking(store, 'driver', b, true);
    assert.equal(store.read(`rides/${id}`)!.status, 'full');
    await svc.cancelBooking(store, 'p1', b);
    assert.equal(store.read(`rides/${id}`)!.status, 'open');
  });

  it('seul le passager annule sa réservation', async () => {
    const id = await publish(2);
    const b = (await svc.requestBooking(store, 'p1', id)).bookingId;
    await rejects(svc.cancelBooking(store, 'p2', b), 'permission-denied');
  });

  it('annulation du trajet : demandes mises à jour, plus de nouvelle demande (T-12, RG-16)', async () => {
    const id = await publish(3);
    const b1 = (await svc.requestBooking(store, 'p1', id)).bookingId;
    const b2 = (await svc.requestBooking(store, 'p2', id)).bookingId;
    await svc.respondBooking(store, 'driver', b1, true);
    await rejects(svc.cancelRide(store, 'p1', id), 'permission-denied');

    const res = await svc.cancelRide(store, 'driver', id);
    assert.equal(res.cancelledBookings, 2);
    assert.equal(store.read(`rides/${id}`)!.status, 'cancelled');
    for (const b of [b1, b2]) {
      const bk = store.read(`bookings/${b}`)!;
      assert.equal(bk.status, 'cancelled');
      assert.equal(bk.cancelReason, 'ride_cancelled');
    }
    assert.equal(store.read(`trip_sessions/${b1}`)!.status, 'cancelled');
    await rejects(svc.requestBooking(store, 'p3', id), 'failed-precondition', /annulé/);
    await rejects(svc.respondBooking(store, 'driver', b2, true), 'failed-precondition');
    // Idempotent
    assert.equal((await svc.cancelRide(store, 'driver', id)).cancelledBookings, 0);
  });
});

describe('Modification (F-09)', () => {
  it('interdite à un autre utilisateur (T-07)', async () => {
    const id = await publish(2);
    await rejects(svc.updateRide(store, 'p1', id, ridePayload({ seats: 4 })), 'permission-denied');
  });

  it('places ≥ passagers acceptés et itinéraire verrouillé', async () => {
    const id = await publish(2);
    const b = (await svc.requestBooking(store, 'p1', id)).bookingId;
    await svc.respondBooking(store, 'driver', b, true);
    await rejects(svc.updateRide(store, 'driver', id, ridePayload({ seats: 2, toCity: 'Msaken' })), 'failed-precondition', /verrou|ne peuvent plus/);
    await svc.updateRide(store, 'driver', id, ridePayload({ seats: 4, meetingPoint: 'Gare de Tunis' }));
    const r = store.read(`rides/${id}`)!;
    assert.equal(r.seatsTotal, 4);
    assert.equal(r.seatsAvailable, 3);
    assert.equal(store.read(`bookings/${b}`)!.meetingPoint, 'Gare de Tunis');
  });
});

describe('Coordonnées (F-21, T-08, T-13)', () => {
  it('masquées avant acceptation, visibles après, jamais pour un tiers', async () => {
    const id = await publish(2);
    const b = (await svc.requestBooking(store, 'p1', id)).bookingId;
    await rejects(svc.getContact(store, 'p1', b), 'permission-denied', /après acceptation/);
    await rejects(svc.getContact(store, 'driver', b), 'permission-denied');
    await svc.respondBooking(store, 'driver', b, true);
    assert.equal((await svc.getContact(store, 'p1', b)).phone, '+21622111111');
    assert.equal((await svc.getContact(store, 'driver', b)).phone, '+21655222222');
    await rejects(svc.getContact(store, 'p2', b), 'permission-denied');
  });
});

describe('Code de départ (F-22, RG-10, T-09)', () => {
  async function accepted(seats = 2) {
    const id = await publish(seats);
    const b = (await svc.requestBooking(store, 'p1', id)).bookingId;
    await svc.respondBooking(store, 'driver', b, true);
    return b;
  }

  it('stocké haché, validé une seule fois', async () => {
    const b = await accepted();
    const code = passengerCode(store, b);
    const session = store.read(`trip_sessions/${b}`)!;
    assert.notEqual(session.codeHash, code);
    assert.ok(!JSON.stringify(session).includes(code), 'le code en clair n’est pas dans la session');

    assert.deepEqual(await svc.confirmDeparture(store, 'driver', b, code.toLowerCase()), { ok: true });
    assert.equal(store.read(`bookings/${b}`)!.departureStatus, 'confirmed');
    const again = await svc.confirmDeparture(store, 'driver', b, code);
    assert.deepEqual(again, { ok: false, reason: 'used', remaining: 0 });
  });

  it('seul le conducteur du trajet peut valider', async () => {
    const b = await accepted();
    const code = passengerCode(store, b);
    await rejects(svc.confirmDeparture(store, 'p1', b, code), 'permission-denied');
    await rejects(svc.confirmDeparture(store, 'p2', b, code), 'permission-denied');
  });

  it('bloqué après 5 essais erronés, les tentatives sont conservées', async () => {
    const b = await accepted();
    const code = passengerCode(store, b);
    const wrong = code === 'AAAAAA' ? 'BBBBBB' : 'AAAAAA';
    for (let i = 1; i <= 4; i++) {
      const r = await svc.confirmDeparture(store, 'driver', b, wrong);
      assert.deepEqual(r, { ok: false, reason: 'wrong', remaining: 5 - i });
      assert.equal(store.read(`trip_sessions/${b}`)!.attempts, i);
    }
    assert.deepEqual(await svc.confirmDeparture(store, 'driver', b, wrong), {
      ok: false,
      reason: 'locked',
      remaining: 0,
    });
    assert.equal(store.read(`bookings/${b}`)!.departureStatus, 'locked');
    // Même le bon code est refusé ensuite.
    assert.equal((await svc.confirmDeparture(store, 'driver', b, code)).ok, false);
  });

  it('refusé après expiration (départ + 2 h)', async () => {
    const b = await accepted();
    const code = passengerCode(store, b);
    store.setNow(new Date(TOMORROW + 2 * 3600 * 1000 + 1000));
    assert.deepEqual(await svc.confirmDeparture(store, 'driver', b, code), {
      ok: false,
      reason: 'expired',
      remaining: 0,
    });
    assert.equal(store.read(`trip_sessions/${b}`)!.status, 'expired');
  });

  it('aucun code pour une demande en attente', async () => {
    const id = await publish(2);
    const b = (await svc.requestBooking(store, 'p1', id)).bookingId;
    assert.equal(store.read(`bookings/${b}/private/departure`), null);
    assert.equal((await svc.confirmDeparture(store, 'driver', b, 'ABCDEF')).ok, false);
  });
});

describe('Règles pures', () => {
  it('code : 6 caractères non ambigus', () => {
    for (let i = 0; i < 200; i++) {
      const c = generateCode();
      assert.equal(c.length, 6);
      for (const ch of c) assert.ok(CODE_ALPHABET.includes(ch));
    }
  });

  it('dateKey en heure de Tunisie (UTC+1)', () => {
    assert.equal(dateKey(new Date('2030-03-01T23:30:00Z')), '2030-03-02');
    assert.equal(dateKey(new Date('2030-03-01T22:30:00Z')), '2030-03-01');
  });

  it('arrondit la contribution au millime', () => {
    const r = parseRideInput(ridePayload({ priceTnd: 12.34567 }), NOW);
    assert.equal(r.priceTnd, 12.346);
  });
});
