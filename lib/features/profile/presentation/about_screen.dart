import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';

/// Sécurité, confiance, conditions d'utilisation et confidentialité
/// (F-26, NFR-08). Texte simple, à faire valider avant toute mise en service.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget section(String title, List<String> lines) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SectionCard(
        title: title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 7),
                      child: Icon(
                        Icons.circle,
                        size: 6,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(l, style: const TextStyle(height: 1.45)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Sécurité et confidentialité')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const TrustNotice(),
          const SizedBox(height: 16),
          section('Ce que fait Tawsila', [
            'Met en relation des conducteurs disposant de places libres et des '
                'passagers pour des trajets interurbains en Tunisie.',
            'La contribution est affichée en dinars tunisiens (TND) et réglée '
                'directement entre participants : aucun paiement n’est géré '
                'dans l’application.',
            'Chaque demande concerne une seule place. Le serveur garantit '
                'qu’une même place ne peut pas être attribuée deux fois.',
          ]),
          section('Protection des coordonnées', [
            'Votre numéro de téléphone n’est jamais public. Il n’est communiqué '
                'qu’au conducteur et au passager d’une réservation acceptée.',
            'Les autres membres ne voient que votre prénom, l’initiale de votre '
                'nom et votre ville.',
          ]),
          section('Code de départ', [
            'Après acceptation, le passager reçoit un code unique à 6 caractères.',
            'Au point de rencontre, le passager communique ce code au '
                'conducteur, qui le saisit pour confirmer le départ.',
            'Le code expire 2 heures après l’heure de départ prévue, ne peut '
                'être validé qu’une seule fois et se bloque après 5 essais '
                'erronés.',
            'Ce mécanisme aide à vérifier que vous montez avec la bonne '
                'personne, mais ne constitue pas une vérification officielle '
                'd’identité.',
          ]),
          section('Signalements', [
            'Vous pouvez signaler un compte ou un trajet. Chaque signalement '
                'est examiné par un administrateur ; il n’entraîne pas de '
                'sanction automatique.',
          ]),
          section('Conditions d’utilisation (résumé)', [
            'Utilisez des informations exactes et respectez vos engagements '
                '(horaires, annulation au plus tôt).',
            'Respectez le code de la route et les règles applicables au '
                'covoiturage en Tunisie.',
            'Tout comportement abusif peut entraîner la suspension du compte '
                'après examen.',
          ]),
          section('Politique de confidentialité (résumé)', [
            'Données collectées : e-mail, prénom, nom, ville, téléphone, trajets, '
                'réservations, signalements et avis.',
            'Elles servent uniquement au fonctionnement du service et ne sont '
                'ni vendues ni partagées avec des tiers.',
            'Vous pouvez demander la suppression de votre compte et de vos '
                'données auprès de l’équipe Tawsila.',
          ]),
          const Text(
            'Projet académique (MVP) — Dhikra Khadher et Eya Boukadida, '
            'encadrante Sabrine Brahmi. Ces textes doivent être validés avant '
            'toute utilisation réelle.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
