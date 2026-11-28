import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/async_value_x.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/data/auth_repository.dart';
import '../../bookings/data/booking_repository.dart';
import '../../bookings/domain/booking.dart';

/// Écran 9 (côté passager) — Code ponctuel de confirmation du départ.
///
/// Le code n'est lisible que par le passager d'une réservation acceptée
/// (règles Firestore) ; il est généré côté serveur (F-22, RG-10).
class DepartureCodeScreen extends ConsumerStatefulWidget {
  const DepartureCodeScreen({super.key, required this.bookingId});

  final String bookingId;

  @override
  ConsumerState<DepartureCodeScreen> createState() =>
      _DepartureCodeScreenState();
}

class _DepartureCodeScreenState extends ConsumerState<DepartureCodeScreen> {
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    // Rafraîchit le compte à rebours de l'expiration.
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  String _remaining(DateTime expires) {
    final d = expires.difference(DateTime.now());
    if (d.isNegative) return 'expiré';
    if (d.inDays >= 1) return 'valable encore ${d.inDays} j ${d.inHours % 24} h';
    if (d.inHours >= 1) {
      return 'valable encore ${d.inHours} h ${d.inMinutes % 60} min';
    }
    return 'valable encore ${d.inMinutes} min';
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUidProvider);
    final bookingAsync = ref.watch(bookingProvider(widget.bookingId));
    return Scaffold(
      appBar: AppBar(title: const Text('Code de départ')),
      body: bookingAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (b) {
          if (b == null || b.passengerId != uid) {
            return const EmptyView(
              icon: Icons.lock_rounded,
              title: 'Accès refusé',
              message: 'Ce code est réservé au passager de la réservation.',
            );
          }
          if (b.status != BookingStatus.accepted) {
            return const EmptyView(
              icon: Icons.hourglass_top_rounded,
              title: 'Aucun code disponible',
              message:
                  'Le code de départ n’est disponible que pour une réservation '
                  'acceptée.',
            );
          }
          return _content(b);
        },
      ),
    );
  }

  Widget _content(Booking b) {
    final codeAsync = ref.watch(departureCodeProvider(b.id));
    final code = codeAsync.dataOrNull;

    Widget status;
    switch (b.departureStatus) {
      case DepartureStatus.confirmed:
        status = const InlineMessage(
          type: InlineMessageType.success,
          icon: Icons.verified_rounded,
          message: 'Départ confirmé par le conducteur. Bon voyage !',
        );
      case DepartureStatus.locked:
        status = const InlineMessage(
          message:
              'Trop de tentatives erronées : ce code est bloqué. Contactez le '
              'conducteur ou signalez un problème.',
        );
      case DepartureStatus.cancelled:
        status = const InlineMessage(
          message: 'La réservation a été annulée : ce code n’est plus valable.',
        );
      case DepartureStatus.active:
      case DepartureStatus.none:
        status = (code?.expired ?? b.codeExpired)
            ? const InlineMessage(
                message: 'Ce code a expiré et ne peut plus être validé.',
              )
            : const InlineMessage(
                type: InlineMessageType.info,
                message:
                    'Au point de rencontre, communiquez ce code au conducteur. '
                    'Il le saisit dans son application pour confirmer votre '
                    'départ. Ne le partagez avec personne d’autre.',
              );
    }

    final usable =
        b.departureStatus == DepartureStatus.active &&
        code != null &&
        !code.expired;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
          decoration: BoxDecoration(
            gradient: usable ? AppColors.heroGradient : null,
            color: usable ? null : AppColors.neutralLight,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              Text(
                '${b.fromCity} → ${b.toCity}',
                style: TextStyle(
                  color: usable ? Colors.white70 : AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${Fmt.dateLong(b.departureAt)} · ${Fmt.time(b.departureAt)}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: usable ? Colors.white : AppColors.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 24),
              if (codeAsync.isLoading && code == null)
                const CircularProgressIndicator(color: Colors.white)
              else if (code == null)
                Text(
                  codeAsync.hasError
                      ? 'Code indisponible (connexion ?)'
                      : 'Code en cours de génération…',
                  style: const TextStyle(color: AppColors.textMuted),
                )
              else
                FittedBox(
                  child: Text(
                    code.code.split('').join(' '),
                    style: TextStyle(
                      fontSize: 44,
                      letterSpacing: 4,
                      fontWeight: FontWeight.w800,
                      color: usable ? Colors.white : AppColors.textMuted,
                      decoration: usable ? null : TextDecoration.lineThrough,
                    ),
                  ),
                ),
              if (code != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: usable ? 0.15 : 0.8),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    usable
                        ? '${_remaining(code.expiresAt)} · usage unique'
                        : 'Expire le ${Fmt.dateTime(code.expiresAt)}',
                    style: TextStyle(
                      color: usable ? Colors.white : AppColors.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        status,
        const SizedBox(height: 14),
        const TrustNotice(compact: true),
      ],
    );
  }
}
