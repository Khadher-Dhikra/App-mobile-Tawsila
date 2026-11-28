import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/governorates.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/async_value_x.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/governorate_image.dart';
import '../../../core/widgets/location_picker.dart';
import '../../../core/widgets/state_views.dart';
import '../../profile/data/profile_repository.dart';
import '../data/ride_repository.dart';
import 'widgets/ride_card.dart';

enum _DateMode { any, today, tomorrow, custom }

/// Écran 3 — Accueil / recherche : départ, arrivée, date et accès à la
/// publication. Les images des gouvernorats changent instantanément.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  PlaceSelection? _from;
  PlaceSelection? _to;
  _DateMode _mode = _DateMode.any;
  DateTime? _customDate;
  String? _error;
  bool _initialisedFromProfile = false;

  static const _popular = [
    ('tunis', 'sousse'),
    ('tunis', 'sfax'),
    ('sousse', 'monastir'),
    ('tunis', 'bizerte'),
    ('sfax', 'gabes'),
    ('tunis', 'nabeul'),
    ('kairouan', 'tunis'),
    ('medenine', 'sfax'),
  ];

  DateTime? get _date {
    final now = DateTime.now();
    return switch (_mode) {
      _DateMode.any => null,
      _DateMode.today => now,
      _DateMode.tomorrow => now.add(const Duration(days: 1)),
      _DateMode.custom => _customDate,
    };
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _customDate ?? now,
      firstDate: DayMath.dateOnly(now),
      lastDate: now.add(const Duration(days: 90)),
      helpText: 'Date du voyage',
    );
    if (picked != null && mounted) {
      setState(() {
        _customDate = picked;
        _mode = _DateMode.custom;
      });
    }
  }

  void _swap() => setState(() {
    final tmp = _from;
    _from = _to;
    _to = tmp;
  });

  void _search() {
    if (_from == null || _to == null) {
      setState(() => _error = 'Choisissez un départ et une arrivée.');
      return;
    }
    if (_from!.governorateId == _to!.governorateId &&
        _from!.city != null &&
        _from!.city == _to!.city) {
      setState(() => _error = 'Le départ et l’arrivée sont identiques.');
      return;
    }
    setState(() => _error = null);
    context.push(
      Routes.searchResults(
        RideSearch(
          fromGovernorate: _from!.governorateId,
          toGovernorate: _to!.governorateId,
          fromCity: _from!.city,
          toCity: _to!.city,
          date: _date,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider).dataOrNull;
    if (!_initialisedFromProfile && profile != null) {
      _initialisedFromProfile = true;
      if (profile.governorate.isNotEmpty) {
        _from = PlaceSelection(governorateId: profile.governorate);
      }
    }
    final upcoming = ref.watch(upcomingRidesProvider);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _header(profile?.firstName)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
            sliver: SliverToBoxAdapter(child: _publishCta()),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
            sliver: SliverToBoxAdapter(child: _popularRoutes()),
          ),
          const SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 18, 16, 0),
            sliver: SliverToBoxAdapter(
              child: SectionTitle('Prochains départs'),
            ),
          ),
          ...upcoming.when<List<Widget>>(
            loading: () => [
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: LoadingView(),
                ),
              ),
            ],
            error: (e, _) => [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: InlineMessage(message: AppException.from(e).message),
                ),
              ),
            ],
            data: (rides) => rides.isEmpty
                ? [
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: InlineMessage(
                          type: InlineMessageType.info,
                          message:
                              'Aucun trajet publié pour le moment. Soyez le '
                              'premier à proposer vos places libres !',
                        ),
                      ),
                    ),
                  ]
                : [
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList.separated(
                        itemCount: rides.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 14),
                        itemBuilder: (_, i) => RideCard(
                          ride: rides[i],
                          onTap: () => context.push(Routes.ride(rides[i].id)),
                        ),
                      ),
                    ),
                  ],
          ),
          const SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 20, 16, 28),
            sliver: SliverToBoxAdapter(child: TrustNotice(compact: true)),
          ),
        ],
      ),
    );
  }

  Widget _header(String? firstName) {
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: top + 160,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              gradient: AppColors.heroGradient,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(28),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, top + 18, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          firstName == null
                              ? 'Bonjour 👋'
                              : 'Bonjour $firstName 👋',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Où allez-vous ?',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.asset(
                      'assets/images/logo.png',
                      width: 46,
                      height: 46,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              _searchCard(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _searchCard() {
    return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryDark.withValues(alpha: 0.12),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              child: (_from == null && _to == null)
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: RouteImages(
                        fromGovernorateId: _from?.governorateId,
                        toGovernorateId: _to?.governorateId,
                        fromCity: _from?.label,
                        toCity: _to?.label,
                        height: 130,
                      ),
                    ),
            ),
            Stack(
              children: [
                Column(
                  children: [
                    PlaceField(
                      label: 'Départ',
                      icon: Icons.trip_origin_rounded,
                      value: _from,
                      allowAnyCity: true,
                      onChanged: (p) => setState(() {
                        _from = p;
                        _error = null;
                      }),
                    ),
                    const SizedBox(height: 10),
                    PlaceField(
                      label: 'Arrivée',
                      icon: Icons.location_on_rounded,
                      value: _to,
                      allowAnyCity: true,
                      onChanged: (p) => setState(() {
                        _to = p;
                        _error = null;
                      }),
                    ),
                  ],
                ),
                Positioned(
                  right: 44,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: Material(
                      color: AppColors.primary,
                      shape: const CircleBorder(),
                      elevation: 2,
                      child: IconButton(
                        tooltip: 'Inverser',
                        onPressed: _swap,
                        icon: const Icon(
                          Icons.swap_vert_rounded,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _dateChip('Toutes dates', _DateMode.any),
                  _dateChip('Aujourd’hui', _DateMode.today),
                  _dateChip('Demain', _DateMode.tomorrow),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: const Icon(Icons.calendar_month_rounded, size: 18),
                      label: Text(
                        _mode == _DateMode.custom && _customDate != null
                            ? Fmt.date(_customDate!)
                            : 'Choisir…',
                      ),
                      selected: _mode == _DateMode.custom,
                      onSelected: (_) => _pickDate(),
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              InlineMessage(message: _error!),
            ],
            const SizedBox(height: 14),
            PrimaryButton(
              label: 'Rechercher un trajet',
              icon: Icons.search_rounded,
              onPressed: _search,
            ),
        ],
      ),
    );
  }

  Widget _dateChip(String label, _DateMode mode) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: _mode == mode,
      onSelected: (_) => setState(() => _mode = mode),
    ),
  );

  Widget _publishCta() {
    return Material(
        color: AppColors.accentLight,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => context.push(Routes.publish),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.add_road_rounded,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Vous conduisez ?',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        'Publiez un trajet et partagez les frais.',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_rounded, color: AppColors.accent),
              ],
            ),
          ),
        ),
    );
  }

  Widget _popularRoutes() {
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Axes populaires'),
          SizedBox(
            height: 116,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _popular.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final (a, b) = _popular[i];
                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    setState(() {
                      _from = PlaceSelection(governorateId: a);
                      _to = PlaceSelection(governorateId: b);
                      _error = null;
                    });
                    _search();
                  },
                  child: SizedBox(
                    width: 170,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        GovernorateImage(governorateId: b),
                        Positioned(
                          left: 10,
                          right: 10,
                          bottom: 10,
                          child: Text(
                            '${governorateName(a)} → ${governorateName(b)}',
                            maxLines: 2,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              shadows: [
                                Shadow(blurRadius: 8, color: Colors.black54),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
    );
  }
}
