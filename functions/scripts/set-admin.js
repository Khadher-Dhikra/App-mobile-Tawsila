#!/usr/bin/env node
/**
 * Donne (ou retire) le rôle administrateur à un compte (F-24).
 *
 *   # Avec une clé de compte de service téléchargée depuis la console
 *   # Firebase (Paramètres du projet > Comptes de service) — ne JAMAIS la
 *   # committer (NFR-05) :
 *   export GOOGLE_APPLICATION_CREDENTIALS=/chemin/vers/cle.json
 *   node scripts/set-admin.js admin@exemple.com          # ajoute le rôle
 *   node scripts/set-admin.js admin@exemple.com --remove # retire le rôle
 *
 * L'utilisateur doit se déconnecter puis se reconnecter pour que le rôle
 * soit pris en compte dans l'application.
 */
const { initializeApp, applicationDefault } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');

async function main() {
  const email = process.argv[2];
  const remove = process.argv.includes('--remove');
  if (!email) {
    console.error('Usage : node scripts/set-admin.js <email> [--remove]');
    process.exit(1);
  }
  initializeApp({ credential: applicationDefault() });
  const user = await getAuth().getUserByEmail(email);
  const claims = { ...(user.customClaims || {}) };
  if (remove) delete claims.admin;
  else claims.admin = true;
  await getAuth().setCustomUserClaims(user.uid, claims);
  console.log(`${remove ? 'Rôle retiré à' : 'Rôle administrateur donné à'} ${email} (${user.uid}).`);
}

main().catch((e) => {
  console.error(e.message || e);
  process.exit(1);
});
