/**
 * Règles métier pures (sans accès aux données) : validation des trajets,
 * clé de date, génération et hachage des codes de départ.
 */
import { createHash, randomBytes, randomInt, timingSafeEqual } from 'node:crypto';

import { GOVERNORATE_CITIES } from './governorates';
import { ServiceError } from './store';

/** Paramètres du code de départ (cahier des charges §4, RG-10). */
export const CODE_LENGTH = 6;
export const CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; // sans 0/O/1/I/L
export const CODE_MAX_ATTEMPTS = 5;
/** Le code expire 2 heures après l'heure de départ prévue. */
export const CODE_VALIDITY_AFTER_DEPARTURE_MS = 2 * 60 * 60 * 1000;

export const MIN_LEAD_MS = 15 * 60 * 1000;
export const MAX_AHEAD_MS = 90 * 24 * 60 * 60 * 1000;
/** Tunisie : UTC+1 toute l'année. */
export const TUNISIA_OFFSET_MS = 60 * 60 * 1000;

export interface RideInput {
  fromGov: string;
  fromCity: string;
  toGov: string;
  toCity: string;
  departureAt: Date;
  seats: number;
  priceTnd: number;
  meetingPoint: string;
  description: string;
}

function str(v: unknown, field: string, max: number, min = 1): string {
  if (typeof v !== 'string') {
    throw new ServiceError('invalid-argument', `Champ « ${field} » manquant.`);
  }
  const t = v.trim();
  if (t.length < min) {
    throw new ServiceError('invalid-argument', `Champ « ${field} » trop court.`);
  }
  if (t.length > max) {
    throw new ServiceError('invalid-argument', `Champ « ${field} » trop long.`);
  }
  return t;
}

/**
 * Valide les données d'un trajet (F-06, F-07, RG-03). Lève une
 * ServiceError avec un message en français.
 */
export function parseRideInput(raw: Record<string, unknown>, now: Date): RideInput {
  const fromGov = str(raw.fromGov, 'gouvernorat de départ', 40);
  const toGov = str(raw.toGov, 'gouvernorat d’arrivée', 40);
  const fromCity = str(raw.fromCity, 'ville de départ', 60);
  const toCity = str(raw.toCity, 'ville d’arrivée', 60);
  if (!GOVERNORATE_CITIES[fromGov]?.includes(fromCity)) {
    throw new ServiceError('invalid-argument', 'Ville de départ inconnue.');
  }
  if (!GOVERNORATE_CITIES[toGov]?.includes(toCity)) {
    throw new ServiceError('invalid-argument', 'Ville d’arrivée inconnue.');
  }
  if (fromGov === toGov && fromCity === toCity) {
    throw new ServiceError(
      'invalid-argument',
      'La ville de départ et la ville d’arrivée sont identiques.',
    );
  }
  const ms = raw.departureAt;
  if (typeof ms !== 'number' || !Number.isFinite(ms)) {
    throw new ServiceError('invalid-argument', 'Date de départ invalide.');
  }
  const departureAt = new Date(ms);
  if (departureAt.getTime() < now.getTime() + MIN_LEAD_MS) {
    throw new ServiceError(
      'invalid-argument',
      'Le départ doit être dans le futur (au moins 15 minutes).',
    );
  }
  if (departureAt.getTime() > now.getTime() + MAX_AHEAD_MS) {
    throw new ServiceError(
      'invalid-argument',
      'Le départ doit avoir lieu dans les 90 prochains jours.',
    );
  }
  const seats = raw.seats;
  if (typeof seats !== 'number' || !Number.isInteger(seats) || seats < 1 || seats > 8) {
    throw new ServiceError('invalid-argument', 'Le nombre de places doit être entre 1 et 8.');
  }
  const price = raw.priceTnd;
  if (typeof price !== 'number' || !Number.isFinite(price) || price < 0 || price > 500) {
    throw new ServiceError(
      'invalid-argument',
      'La contribution doit être comprise entre 0 et 500 TND.',
    );
  }
  const priceTnd = Math.round(price * 1000) / 1000;
  const meetingPoint = str(raw.meetingPoint, 'point de rencontre', 120, 3);
  const description =
    raw.description === undefined || raw.description === null
      ? ''
      : typeof raw.description === 'string'
        ? raw.description.trim()
        : '';
  if (description.length > 500) {
    throw new ServiceError('invalid-argument', 'Description : 500 caractères maximum.');
  }
  return {
    fromGov,
    fromCity,
    toGov,
    toCity,
    departureAt,
    seats,
    priceTnd,
    meetingPoint,
    description,
  };
}

/** Clé `yyyy-MM-dd` en heure de Tunisie, utilisée pour la recherche par date. */
export function dateKey(d: Date): string {
  const t = new Date(d.getTime() + TUNISIA_OFFSET_MS);
  const y = t.getUTCFullYear();
  const m = String(t.getUTCMonth() + 1).padStart(2, '0');
  const day = String(t.getUTCDate()).padStart(2, '0');
  return `${y}-${m}-${day}`;
}

/** Code aléatoire cryptographiquement sûr. */
export function generateCode(): string {
  let out = '';
  for (let i = 0; i < CODE_LENGTH; i++) {
    out += CODE_ALPHABET[randomInt(CODE_ALPHABET.length)];
  }
  return out;
}

export function newSalt(): string {
  return randomBytes(16).toString('hex');
}

export function hashCode(code: string, salt: string): string {
  return createHash('sha256').update(`${salt}:${normalizeCode(code)}`).digest('hex');
}

/** Empreinte non salée, utilisée uniquement pour garantir l'unicité. */
export function codeFingerprint(code: string): string {
  return createHash('sha256').update(`tawsila-code:${normalizeCode(code)}`).digest('hex');
}

export function normalizeCode(code: string): string {
  return code.trim().toUpperCase();
}

export function safeEqualHex(a: string, b: string): boolean {
  const ba = Buffer.from(a, 'hex');
  const bb = Buffer.from(b, 'hex');
  return ba.length === bb.length && timingSafeEqual(ba, bb);
}

export function publicName(first: unknown, last: unknown): string {
  const f = typeof first === 'string' ? first.trim() : '';
  const l = typeof last === 'string' ? last.trim() : '';
  if (!f) return 'Membre';
  return l ? `${f} ${l[0].toUpperCase()}.` : f;
}
