import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/async_value_x.dart';
import '../../../core/widgets/state_views.dart';
import '../../bookings/data/booking_repository.dart';
import '../../bookings/domain/booking.dart';
import '../data/ride_repository.dart';
import '../domain/ride.dart';
import 'widgets/ride_card.dart';

/// Écran 7 — Mes trajets (conducteur) et accès aux demandes reçues.
class MyRidesScreen extends ConsumerWidget {
  const MyRidesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rides = ref.watch(myRidesProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Mes trajets'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'À venir'),
              Tab(text: 'Passés et annulés'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'publish',
          backgroundColor: AppColors.accent,
          foregroundColor: Colors.white,
          onPressed: () => context.push(Routes.publish),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Publier'),
        ),
        body: rides.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(
            error: e,
            onRetry: () => ref.invalidate(myRidesProvider),
          ),
          data: (all) {
            final upcoming =
                all
                    .where(
                      (r) =>
                          r.displayStatus() == RideDisplayStatus.open ||
                          r.displayStatus() == RideDisplayStatus.full,
                    )
                    .toList()
                  ..sort((a, b) => a.departureAt.compareTo(b.departureAt));
            final past = all.where((r) => !upcoming.contains(r)).toList();
            return TabBarView(
              children: [
                _RideList(
                  rides: upcoming,
                  empty: EmptyView(
                    icon: Icons.add_road_rounded,
                    title: 'Aucun trajet à venir',
                    message:
                        'Publiez un trajet pour proposer vos places libres et '
                        'partager les frais.',
                    actionLabel: 'Publier un trajet',
                    onAction: () => context.push(Routes.publish),
                  ),
                ),
                _RideList(
                  rides: past,
                  empty: const EmptyView(
                    icon: Icons.history_rounded,
                    title: 'Aucun historique',
                    message: 'Vos trajets passés ou annulés apparaîtront ici.',
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RideList extends StatelessWidget {
  const _RideList({required this.rides, required this.empty});

  final List<Ride> rides;
  final Widget empty;

  @override
  Widget build(BuildContext context) {
    if (rides.isEmpty) return empty;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      itemCount: rides.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (_, i) => RideCard(
        ride: rides[i],
        showStatus: true,
        onTap: () => context.push(Routes.manageRide(rides[i].id)),
        footer: _RequestsSummary(rideId: rides[i].id),
      ),
    );
  }
}

class _RequestsSummary extends ConsumerWidget {
  const _RequestsSummary({required this.rideId});

  final String rideId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests =
        ref.watch(rideRequestsProvider(rideId)).dataOrNull ?? const <Booking>[];
    final pending = requests
        .where((b) => b.status == BookingStatus.pending)
        .length;
    final accepted = requests
        .where((b) => b.status == BookingStatus.accepted)
        .length;
    return Row(
      children: [
        if (pending > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.warningLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              pending == 1
                  ? '1 demande en attente'
                  : '$pending demandes en attente',
              style: const TextStyle(
                color: AppColors.warning,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
          )
        else
          Text(
            accepted == 0
                ? 'Aucun passager pour l’instant'
                : '$accepted passager${accepted > 1 ? 's' : ''} accepté'
                      '${accepted > 1 ? 's' : ''}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        const Spacer(),
        const Text(
          'Gérer',
          style: TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const Icon(Icons.chevron_right_rounded, color: AppColors.primary),
      ],
    );
  }
}
