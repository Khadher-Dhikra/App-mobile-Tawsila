/**
 * Tests des règles de sécurité Firestore avec plusieurs comptes (NFR-06).
 *
 * Exécution (Java 11+ requis pour l'émulateur) :
 *   cd firestore-tests && npm install
 *   npx firebase emulators:exec --only firestore --project demo-tawsila "npm test"
 */
const { readFileSync } = require('node:fs');
const path = require('node:path');
const { after, before, beforeEach, describe, it } = require('node:test');
const {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} = require('@firebase/rules-unit-testing');
const {
  doc,
  getDoc,
  setDoc,
  updateDoc,
  collection,
  query,
  where,
  getDocs,
  serverTimestamp,
  Timestamp,
} = require('firebase/firestore');

let env;
const PAST = Timestamp.fromDate(new Date(Date.now() - 3 * 24 * 3600 * 1000));
const FUTURE = Timestamp.fromDate(new Date(Date.now() + 3 * 24 * 3600 * 1000));

const db = (uid, claims = {}) =>
  uid ? env.authenticatedContext(uid, { email: `${uid}@test.tn`, ...claims }).firestore()
      : env.unauthenticatedContext().firestore();

const profile = (over = {}) => ({
  firstName: 'Eya',
  lastName: 'Boukadida',
  governorate: 'tunis',
  city: 'Tunis',
  phone: '+21622123456',
  email: 'alice@test.tn',
  createdAt: serverTimestamp(),
  updatedAt: serverTimestamp(),
  ...over,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-tawsila',
    firestore: { rules: readFileSync(path.join(__dirname, '..', 'firestore.rules'), 'utf8') },
  });
});

after(async () => env && env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const a = ctx.firestore();
    await setDoc(doc(a, 'users/bob'), { firstName: 'Bob', lastName: 'B', phone: '+21655111222' });
    await setDoc(doc(a, 'rides/r1'), {
      driverId: 'driver', status: 'open', seatsTotal: 2, seatsAvailable: 2, departureAt: FUTURE,
    });
    await setDoc(doc(a, 'rides/past'), {
      driverId: 'driver', status: 'open', seatsTotal: 2, seatsAvailable: 1, departureAt: PAST,
    });
    await setDoc(doc(a, 'bookings/r1_alice'), { rideId: 'r1', passengerId: 'alice', driverId: 'driver', status: 'pending' });
    await setDoc(doc(a, 'bookings/past_alice'), { rideId: 'past', passengerId: 'alice', driverId: 'driver', status: 'accepted' });
    await setDoc(doc(a, 'bookings/past_alice/private/departure'), { code: 'ABC234', passengerId: 'alice' });
    await setDoc(doc(a, 'trip_sessions/past_alice'), { codeHash: 'x', attempts: 0 });
    await setDoc(doc(a, 'reports/rep1'), { reporterId: 'alice', status: 'open', targetType: 'user', targetId: 'bob' });
  });
});

describe('Profils et coordonnées (T-08, T-13)', () => {
  it('un utilisateur crée et lit son propre profil', async () => {
    await assertSucceeds(setDoc(doc(db('alice'), 'users/alice'), profile()));
    await assertSucceeds(getDoc(doc(db('alice'), 'users/alice')));
  });
  it('impossible de lire le profil privé (téléphone) d’un autre', async () => {
    await assertFails(getDoc(doc(db('alice'), 'users/bob')));
    await assertFails(getDoc(doc(db(null), 'users/bob')));
  });
  it('impossible d’écrire le profil d’un autre ou un téléphone invalide', async () => {
    await assertFails(setDoc(doc(db('alice'), 'users/bob'), profile()));
    await assertFails(setDoc(doc(db('alice'), 'users/alice'), profile({ phone: '123' })));
    await assertFails(setDoc(doc(db('alice'), 'users/alice'), profile({ role: 'admin' })));
  });
});

describe('Trajets (T-07)', () => {
  it('lecture pour les connectés uniquement', async () => {
    await assertSucceeds(getDoc(doc(db('alice'), 'rides/r1')));
    await assertFails(getDoc(doc(db(null), 'rides/r1')));
  });
  it('aucune écriture directe, même par le conducteur', async () => {
    await assertFails(updateDoc(doc(db('alice'), 'rides/r1'), { seatsAvailable: 99 }));
    await assertFails(updateDoc(doc(db('driver'), 'rides/r1'), { seatsAvailable: 99 }));
    await assertFails(setDoc(doc(db('alice'), 'rides/new'), { driverId: 'alice' }));
  });
});

describe('Réservations et code (F-21, F-22)', () => {
  it('visibles par le passager et le conducteur seulement', async () => {
    await assertSucceeds(getDoc(doc(db('alice'), 'bookings/r1_alice')));
    await assertSucceeds(getDoc(doc(db('driver'), 'bookings/r1_alice')));
    await assertFails(getDoc(doc(db('bob'), 'bookings/r1_alice')));
  });
  it('requêtes autorisées seulement sur ses propres données', async () => {
    await assertSucceeds(getDocs(query(collection(db('alice'), 'bookings'), where('passengerId', '==', 'alice'))));
    await assertSucceeds(getDocs(query(collection(db('driver'), 'bookings'), where('rideId', '==', 'r1'), where('driverId', '==', 'driver'))));
    await assertFails(getDocs(query(collection(db('bob'), 'bookings'), where('rideId', '==', 'r1'))));
  });
  it('aucune modification directe du statut', async () => {
    await assertFails(updateDoc(doc(db('driver'), 'bookings/r1_alice'), { status: 'accepted' }));
    await assertFails(updateDoc(doc(db('alice'), 'bookings/r1_alice'), { status: 'accepted' }));
  });
  it('code lisible par le passager seul ; sessions inaccessibles', async () => {
    await assertSucceeds(getDoc(doc(db('alice'), 'bookings/past_alice/private/departure')));
    await assertFails(getDoc(doc(db('driver'), 'bookings/past_alice/private/departure')));
    await assertFails(getDoc(doc(db('bob'), 'bookings/past_alice/private/departure')));
    await assertFails(getDoc(doc(db('alice'), 'trip_sessions/past_alice')));
    await assertFails(getDoc(doc(db('driver'), 'trip_sessions/past_alice')));
  });
});

describe('Signalements (T-10)', () => {
  const report = (over = {}) => ({
    reporterId: 'alice', targetType: 'user', targetId: 'bob', targetLabel: 'Bob B.',
    category: 'behavior', description: 'Comportement inapproprié pendant le trajet.',
    status: 'open', createdAt: serverTimestamp(), ...over,
  });
  it('création par l’auteur', async () => {
    await assertSucceeds(setDoc(doc(db('alice'), 'reports/rep2'), report()));
    await assertFails(setDoc(doc(db('alice'), 'reports/rep3'), report({ reporterId: 'bob' })));
    await assertFails(setDoc(doc(db('alice'), 'reports/rep4'), report({ targetId: 'alice' })));
    await assertFails(setDoc(doc(db('alice'), 'reports/rep5'), report({ status: 'closed' })));
  });
  it('consultation réservée à l’administrateur', async () => {
    await assertFails(getDocs(collection(db('bob'), 'reports')));
    await assertFails(getDoc(doc(db('bob'), 'reports/rep1')));
    await assertSucceeds(getDocs(collection(db('admin', { admin: true }), 'reports')));
    await assertSucceeds(updateDoc(doc(db('admin', { admin: true }), 'reports/rep1'), {
      status: 'closed', adminNote: 'Examiné', reviewedAt: serverTimestamp(),
    }));
    await assertFails(updateDoc(doc(db('alice'), 'reports/rep1'), { status: 'closed' }));
  });
});

describe('Avis (T-11)', () => {
  const review = (over = {}) => ({
    rideId: 'past', authorId: 'alice', authorName: 'Eya B.', targetUserId: 'driver',
    rating: 5, comment: 'Parfait', createdAt: serverTimestamp(), ...over,
  });
  it('autorisé pour un passager accepté d’un trajet passé, une seule fois', async () => {
    await assertSucceeds(setDoc(doc(db('alice'), 'reviews/past_alice_driver'), review()));
    await assertFails(setDoc(doc(db('alice'), 'reviews/past_alice_driver'), review({ rating: 1 })));
  });
  it('refusé sans réservation admissible', async () => {
    await assertFails(setDoc(doc(db('bob'), 'reviews/past_bob_driver'), review({ authorId: 'bob' })));
    await assertFails(setDoc(doc(db('alice'), 'reviews/r1_alice_driver'), review({ rideId: 'r1' })));
  });
});
