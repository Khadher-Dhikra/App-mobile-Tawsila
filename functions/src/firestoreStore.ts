import { Firestore, Timestamp, Transaction } from 'firebase-admin/firestore';

import { DocData, Store, Tx } from './store';

function fromFirestore(data: DocData | undefined): DocData | null {
  if (!data) return null;
  const out: DocData = {};
  for (const [k, v] of Object.entries(data)) {
    out[k] = v instanceof Timestamp ? v.toDate() : v;
  }
  return out;
}

class FirestoreTx implements Tx {
  constructor(
    private readonly db: Firestore,
    private readonly tx: Transaction,
  ) {}

  async get(path: string): Promise<DocData | null> {
    const snap = await this.tx.get(this.db.doc(path));
    return snap.exists ? fromFirestore(snap.data()) : null;
  }

  async queryEq(collection: string, field: string, value: unknown) {
    const snap = await this.tx.get(this.db.collection(collection).where(field, '==', value));
    return snap.docs.map((d) => ({ id: d.id, data: fromFirestore(d.data()) ?? {} }));
  }

  set(path: string, data: DocData): void {
    this.tx.set(this.db.doc(path), data);
  }

  update(path: string, data: DocData): void {
    this.tx.update(this.db.doc(path), data);
  }

  delete(path: string): void {
    this.tx.delete(this.db.doc(path));
  }
}

/** Adaptateur Cloud Firestore : transactions sérialisables côté serveur. */
export class FirestoreStore implements Store {
  constructor(private readonly db: Firestore) {}

  runTransaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    return this.db.runTransaction((tx) => fn(new FirestoreTx(this.db, tx)), {
      maxAttempts: 10,
    });
  }

  now(): Date {
    return new Date();
  }
}
