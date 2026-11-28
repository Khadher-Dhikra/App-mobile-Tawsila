import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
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
import '../../bookings/data/booking_repository.dart';
import '../../bookings/domain/booking.dart';
import '../../bookings/presentation/widgets/contact_card.dart';
import '../../reports/domain/report.dart';
import '../../reviews/data/review_repository.dart';
import '../data/ride_repository.dart';
import '../domain/ride.dart';

/// Gestion d'un trajet par son conducteur : demandes reçues, acceptation /
/// refus, annulation, confirmation du départ (F-09, F-10, F-16, F-18).
class ManageRideScreen extends ConsumerStatefulWidget {
  const ManageRideScreen({super.key, required this.rideId});

  final String rideId;

  @override
  ConsumerState<ManageRideScreen> createState() => _ManageRideScreenState();
}

class _ManageRideScreenState extends ConsumerState<ManageRideScreen> {
  /// Demandes en cours de traitement (évite les doubles clics).
  final Set<String> _busy = {};
  bool _cancelling = false;

  Future<void> _respond(Booking b, bool accept) async {
    if (!accept) {
      final ok = await AppFeedback.confirm(
        context,
        title: 'Refuser la demande ?',
        message: '${b.passengerName} sera informé(e) du refus.',
        confirmLabel: 'Refuser',
        destructive: true,
      );
      if (!ok) return;
    }
    if (!mounted) return;
    setState(() => _busy.add(b.id));
    try {
      await ref.read(bookingRepositoryProvider).respond(b.id, accept: accept);
      if (mounted) {
        AppFeedback.success(
          context,
          accept ? 'Demande acceptée.' : 'Demande refusée.',
        );
      }
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _busy.remove(b.id));
    }
  }

  Future<void> _cancelRide(Ride ride, int activeCount) async {
    final ok = await AppFeedback.confirm(
      context,
      title: 'Annuler ce trajet ?',
      message: activeCount == 0
          ? 'Le trajet ne sera plus visible dans les recherches. Cette action '
                'est définitive.'
          : 'Les $activeCount demande(s) en attente ou acceptée(s) seront '
                'annulées et les passagers le verront dans leurs réservations. '
                'Cette action est définitive.',
      confirmLabel: 'Annuler le trajet',
      cancelLabel: 'Retour',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _cancelling = true);
    try {
      await ref.read(rideRepositoryProvider).cancel(ride.id);
      if (mounted) AppFeedback.success(context, 'Trajet annulé.');
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rideAsync = ref.watch(rideProvider(widget.rideId));
    final uid = ref.watch(currentUidProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Gérer le trajet')),
      body: rideAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(rideProvider(widget.rideId)),
        ),
        data: (ride) {
          if (ride == null) {
            return const EmptyView(
              icon: Icons.search_off_rounded,
              title: 'Trajet introuvable',
              message: 'Ce trajet n’existe plus.',
            );
          }
          if (ride.driverId != uid) {
            return const EmptyView(
              icon: Icons.block_rounded,
              title: 'Accès refusé',
              message: 'Seul le conducteur peut gérer ce trajet.',
            );
          }
          return _content(ride);
        },
      ),
    );
  }

  Widget _content(Ride ride) {
    final requestsAsync = ref.watch(rideRequestsProvider(ride.id));
    final requests = requestsAsync.dataOrNull ?? const <Booking>[];
    final pending = requests
        .where((b) => b.status == BookingStatus.pending)
        .toList();
    final accepted = requests
        .where((b) => b.status == BookingStatus.accepted)
        .toList();
    final others = requests
        .where(
          (b) =>
              b.status == BookingStatus.rejected ||
              b.status == BookingStatus.cancelled,
        )
        .toList();
    final status = ride.displayStatus();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        RouteImages(
          fromGovernorateId: ride.fromGovernorate,
          toGovernorateId: ride.toGovernorate,
          fromCity: ride.fromCity,
          toCity: ride.toCity,
          height: 120,
        ),
        const SizedBox(height: 14),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StatusChip.ride(status),
                  const Spacer(),
                  Text(
                    Fmt.tnd(ride.priceTnd),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              InfoRow(
                icon: Icons.schedule_rounded,
                label: 'Départ',
                value:
                    '${Fmt.dateLong(ride.departureAt)} à ${Fmt.time(ride.departureAt)}',
              ),
              InfoRow(
                icon: Icons.place_rounded,
                label: 'Point de rencontre',
                value: ride.meetingPoint,
              ),
              const SizedBox(height: 8),
              _SeatsBar(ride: ride),
            ],
          ),
        ),
        if (ride.isEditable) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.push(Routes.editRide(ride.id)),
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  label: const Text('Modifier'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  onPressed: _cancelling
                      ? null
                      : () => _cancelRide(
                          ride,
                          pending.length + accepted.length,
                        ),
                  icon: _cancelling
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.block_rounded, size: 18),
                  label: const Text('Annuler'),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        if (requestsAsync.hasError)
          InlineMessage(
            message: AppException.from(requestsAsync.error!).message,
          ),
        if (requestsAsync.isLoading && !requestsAsync.hasValue)
          const Padding(padding: EdgeInsets.all(24), child: LoadingView()),
        SectionTitle('Demandes en attente (${pending.length})'),
        if (pending.isEmpty)
          const InlineMessage(
            type: InlineMessageType.info,
            message: 'Aucune demande en attente.',
          ),
        for (final b in pending) ...[
          _RequestTile(
            booking: b,
            busy: _busy.contains(b.id),
            canAccept: ride.isBookable,
            onAccept: () => _respond(b, true),
            onReject: () => _respond(b, false),
          ),
          const SizedBox(height: 10),
        ],
        SectionTitle('Passagers acceptés (${accepted.length})'),
        if (accepted.isEmpty)
          const InlineMessage(
            type: InlineMessageType.info,
            message: 'Aucun passager accepté pour le moment.',
          ),
        for (final b in accepted) ...[
          _AcceptedTile(booking: b, ride: ride),
          const SizedBox(height: 10),
        ],
        if (others.isNotEmpty) ...[
          const SectionTitle('Historique'),
          for (final b in others)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SectionCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    InitialsAvatar(name: b.passengerName, size: 36),
                    const SizedBox(width: 10),
                    Expanded(child: Text(b.passengerName)),
                    StatusChip.booking(b.status),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _SeatsBar extends StatelessWidget {
  const _SeatsBar({required this.ride});

  final Ride ride;

  @override
  Widget build(BuildContext context) {
    final taken = ride.seatsTaken;
    final total = ride.seatsTotal == 0 ? 1 : ride.seatsTotal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '$taken / ${ride.seatsTotal} places réservées',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            Text(
              '${ride.seatsAvailable} restante${ride.seatsAvailable > 1 ? 's' : ''}',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: ride.seatsAvailable > 0
                    ? AppColors.success
                    : AppColors.warning,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: taken / total,
            minHeight: 10,
            backgroundColor: AppColors.neutralLight,
            color: AppColors.primary,
          ),
        ),
      ],
    );
  }
}

class _RequestTile extends StatelessWidget {
  const _RequestTile({
    required this.booking,
    required this.busy,
    required this.canAccept,
    required this.onAccept,
    required this.onReject,
  });

  final Booking booking;
  final bool busy;
  final bool canAccept;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InitialsAvatar(name: booking.passengerName),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      booking.passengerName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15.5,
                      ),
                    ),
                    if (booking.createdAt != null)
                      Text(
                        'Demande du ${Fmt.dateTime(booking.createdAt!)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Signaler',
                onPressed: () => context.push(
                  Routes.report(
                    type: ReportTargetType.user,
                    id: booking.passengerId,
                    label: booking.passengerName,
                  ),
                ),
                icon: const Icon(Icons.flag_outlined),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!canAccept)
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: InlineMessage(
                type: InlineMessageType.warning,
                message: 'Plus de place disponible : vous ne pouvez que refuser.',
              ),
            ),
          busy
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: CircularProgressIndicator(),
                  ),
                )
              : Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          minimumSize: const Size(64, 46),
                        ),
                        onPressed: onReject,
                        child: const Text('Refuser'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.success,
                          minimumSize: const Size(64, 46),
                        ),
                        onPressed: canAccept ? onAccept : null,
                        child: const Text('Accepter'),
                      ),
                    ),
                  ],
                ),
        ],
      ),
    );
  }
}

class _AcceptedTile extends ConsumerWidget {
  const _AcceptedTile({required this.booking, required this.ride});

  final Booking booking;
  final Ride ride;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(currentUidProvider) ?? '';
    final confirmed = booking.departureStatus == DepartureStatus.confirmed;
    final canReview = ride.isPast() && ride.status != RideStatus.cancelled;
    final reviewed = canReview
        ? (ref
                  .watch(
                    reviewExistsProvider(
                      ReviewKey(ride.id, uid, booking.passengerId),
                    ),
                  )
                  .dataOrNull ??
              false)
        : false;

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InitialsAvatar(name: booking.passengerName),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  booking.passengerName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15.5,
                  ),
                ),
              ),
              _DepartureBadge(status: booking.departureStatus),
            ],
          ),
          const SizedBox(height: 10),
          ContactCard(bookingId: booking.id, roleLabel: 'Passager'),
          const SizedBox(height: 10),
          if (!confirmed &&
              booking.departureStatus == DepartureStatus.active &&
              !booking.codeExpired)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () =>
                    context.push(Routes.confirmDeparture(booking.id)),
                icon: const Icon(Icons.pin_rounded),
                label: const Text('Confirmer le départ (code)'),
              ),
            ),
          if (canReview && !reviewed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => context.push(
                    Routes.review(
                      rideId: ride.id,
                      targetId: booking.passengerId,
                      targetName: booking.passengerName,
                    ),
                  ),
                  icon: const Icon(Icons.star_outline_rounded),
                  label: const Text('Laisser un avis'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DepartureBadge extends StatelessWidget {
  const _DepartureBadge({required this.status});

  final DepartureStatus status;

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      DepartureStatus.confirmed => const StatusChip(
        label: 'Départ confirmé',
        color: AppColors.success,
        background: AppColors.successLight,
        icon: Icons.verified_rounded,
      ),
      DepartureStatus.locked => const StatusChip(
        label: 'Code bloqué',
        color: AppColors.danger,
        background: AppColors.dangerLight,
        icon: Icons.lock_rounded,
      ),
      _ => const StatusChip(
        label: 'Acceptée',
        color: AppColors.success,
        background: AppColors.successLight,
        icon: Icons.check_circle_rounded,
      ),
    };
  }
}
