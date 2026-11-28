/**
 * Abstraction minimale de stockage transactionnel.
 *
 * - En production : adaptateur Cloud Firestore (firestoreStore.ts).
 * - En test : implémentation mémoire à concurrence optimiste (memoryStore.ts),
 *   qui reproduit la contrainte Firestore « toutes les lectures avant les
 *   écritures » et rejoue les transactions en conflit.
 */

export type DocData = Record<string, unknown>;

export interface Tx {
  get(path: string): Promise<DocData | null>;
  /** Documents d'une collection dont `field` vaut `value`. */
  queryEq(
    collection: string,
    field: string,
    value: unknown,
  ): Promise<Array<{ id: string; data: DocData }>>;
  set(path: string, data: DocData): void;
  update(path: string, data: DocData): void;
  delete(path: string): void;
}

export interface Store {
  runTransaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T>;
  now(): Date;
}

/** Erreur métier, convertie en HttpsError par la couche Cloud Functions. */
export class ServiceError extends Error {
  constructor(
    public readonly code:
      | 'invalid-argument'
      | 'failed-precondition'
      | 'permission-denied'
      | 'not-found'
      | 'already-exists'
      | 'resource-exhausted'
      | 'unauthenticated',
    message: string,
  ) {
    super(message);
  }
}
