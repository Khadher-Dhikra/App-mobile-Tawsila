import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/governorates.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/async_value_x.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/governorate_image.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/data/auth_repository.dart';
import '../../reviews/domain/review.dart';
import '../../reviews/data/review_repository.dart';
import '../../reviews/presentation/widgets/rating_widgets.dart';
import '../data/profile_repository.dart';

/// Écran 10 — Profil : informations personnelles et déconnexion.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final ok = await AppFeedback.confirm(
      context,
      title: 'Se déconnecter ?',
      message: 'Vous devrez saisir à nouveau vos identifiants.',
      confirmLabel: 'Déconnexion',
      destructive: true,
    );
    if (ok) await ref.read(authRepositoryProvider).signOut();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(currentProfileProvider);
    final isAdmin = ref.watch(isAdminProvider).dataOrNull ?? false;

    return Scaffold(
      body: profileAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(currentProfileProvider),
        ),
        data: (p) {
          if (p == null) return const LoadingView();
          final reviews =
              ref.watch(userReviewsProvider(p.uid)).dataOrNull ?? const <Review>[];
          final summary = RatingSummary.from(reviews);
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Stack(
                  children: [
                    GovernorateImage(
                      governorateId: p.governorate,
                      height: 200 + MediaQuery.paddingOf(context).top,
                      radius: 0,
                    ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.05),
                              AppColors.primaryDark.withValues(alpha: 0.85),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 20,
                      right: 20,
                      bottom: 20,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: InitialsAvatar(name: p.fullName, size: 64),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.fullName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 21,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${p.city} · ${governorateName(p.governorate)}',
                                  style: const TextStyle(color: Colors.white70),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                sliver: SliverList.list(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _Stat(
                            icon: Icons.star_rounded,
                            value: summary.count == 0
                                ? '—'
                                : summary.average.toStringAsFixed(1),
                            label: summary.count == 0
                                ? 'Pas encore d’avis'
                                : '${summary.count} avis',
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _Stat(
                            icon: Icons.calendar_month_rounded,
                            value: p.createdAt == null
                                ? '—'
                                : Fmt.dateShort(p.createdAt!),
                            label: 'Membre depuis',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SectionCard(
                      title: 'Mes informations',
                      trailing: TextButton.icon(
                        onPressed: () => context.push(Routes.editProfile),
                        icon: const Icon(Icons.edit_rounded, size: 18),
                        label: const Text('Modifier'),
                      ),
                      child: Column(
                        children: [
                          InfoRow(
                            icon: Icons.alternate_email_rounded,
                            label: 'E-mail',
                            value: p.email,
                          ),
                          InfoRow(
                            icon: Icons.phone_rounded,
                            label: 'Téléphone (privé)',
                            value: Fmt.phone(p.phone),
                          ),
                          InfoRow(
                            icon: Icons.location_on_rounded,
                            label: 'Ville',
                            value: p.city,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (reviews.isNotEmpty) ...[
                      SectionCard(
                        title: 'Avis reçus',
                        child: Column(
                          children: [
                            for (final r in reviews.take(5)) ReviewTile(review: r),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          _Action(
                            icon: Icons.shield_outlined,
                            label: 'Sécurité, confiance et confidentialité',
                            onTap: () => context.push(Routes.about),
                          ),
                          if (isAdmin) ...[
                            const Divider(),
                            _Action(
                              icon: Icons.admin_panel_settings_outlined,
                              label: 'Administration : signalements',
                              onTap: () => context.push(Routes.adminReports),
                            ),
                          ],
                          const Divider(),
                          _Action(
                            icon: Icons.logout_rounded,
                            label: 'Se déconnecter',
                            color: AppColors.danger,
                            onTap: () => _logout(context, ref),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Center(
                      child: Text(
                        'Tawsila · MVP 1.0',
                        style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Row(
        children: [
          Icon(icon, color: AppColors.warning, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: color ?? AppColors.primary),
      title: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w500,
          color: color ?? AppColors.text,
        ),
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}
