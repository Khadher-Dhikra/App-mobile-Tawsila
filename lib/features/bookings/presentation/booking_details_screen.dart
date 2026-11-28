import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/async_value_x.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/governorate_image.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_chip.dart';
import '../../auth/data/auth_repository.dart';
import '../../reports/domain/report.dart';
import '../../reviews/data/review_repository.dart';
import '../data/booking_repository.dart';
import '../domain/booking.dart';
import 'widgets/contact_card.dart';

/// Détail d'une réservation côté passager : état, contact, code de départ,
/// annulation (F-17, F-20, F-21, F-22).
class BookingDetailsScreen extends ConsumerStatefulWidget {
  const BookingDetailsScreen({super.key, required this.bookingId});

  final String bookingId;

  @override
  ConsumerState<BookingDetailsScreen> createState() =>
      _BookingDetailsScreenState();
}

class _BookingDetailsScreenState extends ConsumerState<BookingDetailsScreen> {
  bool _cancelling = false;

  Future<void> _cancel(Booking b) async {
    final ok = await AppFeedback.confirm(
      context,
      title: 'Annuler la réservation ?',
      message: b.status == BookingStatus.accepted
          ? 'Votre place sera libérée pour un autre passager et le conducteur '
                'verra l’annulation. Prévenez-le si possible.'
          : 'Votre demande sera retirée.',
      confirmLabel: 'Annuler la réservation',
      cancelLabel: 'Retour',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _cancelling = true);
    try {
      await ref.read(bookingRepositoryProvider).cancel(b.id);
      if (mounted) AppFeedback.success(context, 'Réservation annulée.');
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(bookingProvider(widget.bookingId));
    final uid = ref.watch(currentUidProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Ma réservation')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(bookingProvider(widget.bookingId)),
        ),
        data: (b) {
          if (b == null || b.passengerId != uid) {
            return const EmptyView(
              icon: Icons.search_off_rounded,
              title: 'Réservation introuvable',
              message: 'Cette réservation n’existe pas ou ne vous appartient pas.',
            );
          }
          return _content(b, uid!);
        },
      ),
    );
  }

  Widget _content(Booking b, String uid) {
    final canReview =
        b.status == BookingStatus.accepted &&
        b.isPast &&
        b.cancelReason == null;
    final reviewed = canReview
        ? (ref
                  .watch(reviewExistsProvider(ReviewKey(b.rideId, uid, b.driverId)))
                  .dataOrNull ??
              false)
        : false;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        RouteImages(
          fromGovernorateId: b.fromGovernorate,
          toGovernorateId: b.toGovernorate,
          fromCity: b.fromCity,
          toCity: b.toCity,
        ),
        const SizedBox(height: 14),
        _StatusBanner(booking: b),
        const SizedBox(height: 14),
        SectionCard(
          title: 'Détails',
          child: Column(
            children: [
              InfoRow(
                icon: Icons.calendar_today_rounded,
                label: 'Départ',
                value:
                    '${Fmt.dateLong(b.departureAt)} à ${Fmt.time(b.departureAt)}',
              ),
              InfoRow(
                icon: Icons.place_rounded,
                label: 'Point de rencontre',
                value: b.meetingPoint,
              ),
              InfoRow(
                icon: Icons.payments_rounded,
                label: 'Contribution (à régler au conducteur)',
                value: Fmt.tnd(b.priceTnd),
              ),
              InfoRow(
                icon: Icons.person_rounded,
                label: 'Conducteur',
                value: b.driverName,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (b.status == BookingStatus.accepted &&
            b.cancelReason == null) ...[
          ContactCard(bookingId: b.id, roleLabel: 'Conducteur'),
          const SizedBox(height: 14),
          if (b.departureStatus == DepartureStatus.confirmed)
            InlineMessage(
              type: InlineMessageType.success,
              icon: Icons.verified_rounded,
              message: b.departureConfirmedAt == null
                  ? 'Départ confirmé.'
                  : 'Départ confirmé le ${Fmt.dateTime(b.departureConfirmedAt!)}.',
            )
          else
            PrimaryButton(
              label: 'Mon code de départ',
              icon: Icons.pin_rounded,
              onPressed: () => context.push(Routes.departureCode(b.id)),
            ),
          const SizedBox(height: 10),
        ] else if (b.status == BookingStatus.pending) ...[
          const InlineMessage(
            type: InlineMessageType.info,
            icon: Icons.lock_outline_rounded,
            message:
                'Les coordonnées du conducteur et le code de départ seront '
                'disponibles après acceptation de votre demande.',
          ),
          const SizedBox(height: 10),
        ],
        if (b.canCancel)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: _cancelling ? null : () => _cancel(b),
            icon: _cancelling
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.close_rounded),
            label: Text(
              b.status == BookingStatus.pending
                  ? 'Retirer ma demande'
                  : 'Annuler ma réservation',
            ),
          ),
        if (canReview && !reviewed) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => context.push(
              Routes.review(
                rideId: b.rideId,
                targetId: b.driverId,
                targetName: b.driverName,
              ),
            ),
            icon: const Icon(Icons.star_outline_rounded),
            label: const Text('Laisser un avis au conducteur'),
          ),
        ],
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: () => context.push(Routes.ride(b.rideId)),
          icon: const Icon(Icons.directions_car_rounded),
          label: const Text('Voir l’annonce du trajet'),
        ),
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: AppColors.textMuted),
          onPressed: () => context.push(
            Routes.report(
              type: ReportTargetType.user,
              id: b.driverId,
              label: b.driverName,
            ),
          ),
          icon: const Icon(Icons.flag_outlined),
          label: const Text('Signaler le conducteur'),
        ),
        const SizedBox(height: 10),
        const TrustNotice(compact: true),
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final (String title, String text) = switch (b.status) {
      BookingStatus.pending => (
        'Demande envoyée',
        'En attente de la réponse du conducteur.',
      ),
      BookingStatus.accepted => (
        'Place confirmée',
        'Le conducteur a accepté votre demande. Bon voyage !',
      ),
      BookingStatus.rejected => (
        'Demande refusée',
        'Le conducteur n’a pas pu accepter votre demande. Cherchez un autre '
            'trajet.',
      ),
      BookingStatus.cancelled => (
        'Réservation annulée',
        b.cancelReason == 'ride_cancelled'
            ? 'Le conducteur a annulé ce trajet.'
            : b.cancelledBy == 'passenger'
            ? 'Vous avez annulé cette réservation.'
            : 'Cette réservation a été annulée.',
      ),
    };
    return SectionCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(text, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 10),
          StatusChip.booking(b.status),
        ],
      ),
    );
  }
}
