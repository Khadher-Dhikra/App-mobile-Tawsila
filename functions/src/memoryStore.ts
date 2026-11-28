import { DocData, Store, Tx } from './store';

/**
 * Stockage mémoire transactionnel à concurrence optimiste, utilisé par les
 * tests. Il reproduit les deux garanties dont dépend la logique serveur :
 *  1. toutes les lectures doivent précéder les écritures ;
 *  2. une transaction dont les lectures ont été modifiées entre-temps est
 *     rejouée (comme Cloud Firestore).
 */
export class MemoryStore implements Store {
  private docs = new Map<string, { data: DocData; version: number }>();
  private clock: Date;
  public commits = 0;
  public retries = 0;

  constructor(now = new Date('2030-01-01T08:00:00Z')) {
    this.clock = now;
  }

  now(): Date {
    return new Date(this.clock.getTime());
  }

  setNow(d: Date) {
    this.clock = d;
  }

  seed(path: string, data: DocData) {
    this.docs.set(path, { data: structuredClone(data), version: 1 });
  }

  read(path: string): DocData | null {
    const d = this.docs.get(path);
    return d ? structuredClone(d.data) : null;
  }

  list(prefix: string): string[] {
    return [...this.docs.keys()].filter((k) => k.startsWith(prefix));
  }

  async runTransaction<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
    for (let attempt = 0; attempt < 25; attempt++) {
      const readVersions = new Map<string, number>();
      const writes: Array<() => void> = [];
      let wrote = false;
      const self = this;

      const ensureReadPhase = () => {
        if (wrote) throw new Error('Firestore : les lectures doivent précéder les écritures.');
      };

      const tx: Tx = {
        async get(path) {
          ensureReadPhase();
          await new Promise((r) => setImmediate(r)); // permet l'entrelacement
          const d = self.docs.get(path);
          readVersions.set(path, d?.version ?? 0);
          return d ? structuredClone(d.data) : null;
        },
        async queryEq(collection, field, value) {
          ensureReadPhase();
          await new Promise((r) => setImmediate(r));
          const out: Array<{ id: string; data: DocData }> = [];
          for (const [path, d] of self.docs) {
            const parts = path.split('/');
            if (parts.length === 2 && parts[0] === collection && d.data[field] === value) {
              readVersions.set(path, d.version);
              out.push({ id: parts[1], data: structuredClone(d.data) });
            }
          }
          // Une requête est aussi en conflit si un document y entre ensuite.
          readVersions.set(`__query__/${collection}/${field}/${String(value)}`, self.queryVersion);
          return out;
        },
        set(path, data) {
          wrote = true;
          writes.push(() => self.write(path, structuredClone(data)));
        },
        update(path, data) {
          wrote = true;
          writes.push(() => {
            const cur = self.docs.get(path);
            if (!cur) throw new Error(`update: document absent ${path}`);
            self.write(path, { ...cur.data, ...structuredClone(data) });
          });
        },
        delete(path) {
          wrote = true;
          writes.push(() => {
            if (self.docs.delete(path)) self.queryVersion++;
          });
        },
      };

      const result = await fn(tx);

      // Validation optimiste (atomique : aucun await ci-dessous).
      let conflict = false;
      for (const [path, v] of readVersions) {
        if (path.startsWith('__query__/')) {
          if (writes.length > 0 && v !== this.queryVersion) conflict = true;
          continue;
        }
        if ((this.docs.get(path)?.version ?? 0) !== v) conflict = true;
      }
      if (conflict) {
        this.retries++;
        continue;
      }
      for (const w of writes) w();
      this.commits++;
      return result;
    }
    throw new Error('Transaction abandonnée après trop de conflits.');
  }

  private queryVersion = 0;

  private write(path: string, data: DocData) {
    const cur = this.docs.get(path);
    this.docs.set(path, { data, version: (cur?.version ?? 0) + 1 });
    this.queryVersion++;
  }
}
