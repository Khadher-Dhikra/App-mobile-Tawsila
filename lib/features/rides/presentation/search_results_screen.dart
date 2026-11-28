import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/governorates.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/governorate_image.dart';
import '../../../core/widgets/state_views.dart';
import '../data/ride_repository.dart';
import 'widgets/ride_card.dart';

/// Écran 4 — Résultats de recherche (F-11 à F-14).
class SearchResultsScreen extends ConsumerWidget {
  const SearchResultsScreen({super.key, required this.search});

  final RideSearch? search;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = search;
    if (s == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Résultats')),
        body: EmptyView(
          icon: Icons.search_off_rounded,
          title: 'Recherche incomplète',
          message: 'Choisissez un départ et une arrivée.',
          actionLabel: 'Retour',
          onAction: () => context.pop(),
        ),
      );
    }
    final fromLabel = s.fromCity ?? governorateName(s.fromGovernorate);
    final toLabel = s.toCity ?? governorateName(s.toGovernorate);
    final results = ref.watch(rideSearchProvider(s));

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$fromLabel → $toLabel', overflow: TextOverflow.ellipsis),
            Text(
              s.date == null ? 'Toutes les dates' : Fmt.dateLong(s.date!),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            sliver: SliverToBoxAdapter(
              child: RouteImages(
                fromGovernorateId: s.fromGovernorate,
                toGovernorateId: s.toGovernorate,
                fromCity: fromLabel,
                toCity: toLabel,
              ),
            ),
          ),
          ...results.when<List<Widget>>(
            loading: () => [
              const SliverFillRemaining(
                hasScrollBody: false,
                child: LoadingView(message: 'Recherche des trajets…'),
              ),
            ],
            error: (e, _) => [
              SliverFillRemaining(
                hasScrollBody: false,
                child: ErrorView(
                  error: e,
                  onRetry: () => ref.invalidate(rideSearchProvider(s)),
                ),
              ),
            ],
            data: (rides) {
              if (rides.isEmpty) {
                return [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyView(
                      icon: Icons.directions_car_filled_outlined,
                      title: 'Aucun trajet trouvé',
                      message: s.date == null
                          ? 'Aucun trajet à venir ne correspond à $fromLabel → '
                                '$toLabel. Revenez plus tard ou publiez ce '
                                'trajet si vous conduisez.'
                          : 'Aucun trajet le ${Fmt.dateLong(s.date!)}. '
                                'Essayez sans date pour voir les autres jours.',
                      actionLabel: s.date == null
                          ? 'Publier ce trajet'
                          : 'Voir toutes les dates',
                      onAction: () => s.date == null
                          ? context.push(Routes.publish)
                          : context.replace(
                              Routes.searchResults(
                                RideSearch(
                                  fromGovernorate: s.fromGovernorate,
                                  toGovernorate: s.toGovernorate,
                                  fromCity: s.fromCity,
                                  toCity: s.toCity,
                                ),
                              ),
                            ),
                    ),
                  ),
                ];
              }
              return [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      rides.length == 1
                          ? '1 trajet disponible'
                          : '${rides.length} trajets disponibles',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  sliver: SliverList.separated(
                    itemCount: rides.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 14),
                    itemBuilder: (_, i) => RideCard(
                      ride: rides[i],
                      onTap: () => context.push(Routes.ride(rides[i].id)),
                    ),
                  ),
                ),
              ];
            },
          ),
        ],
      ),
    );
  }
}
