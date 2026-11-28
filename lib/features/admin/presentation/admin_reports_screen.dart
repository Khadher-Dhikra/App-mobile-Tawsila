import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_chip.dart';
import '../../auth/data/auth_repository.dart';
import '../../reports/data/report_repository.dart';
import '../../reports/domain/report.dart';

/// Console administrateur à accès restreint (F-24) : consultation et
/// documentation des signalements. L'accès est contrôlé par la revendication
/// `admin` et par les règles Firestore.
class AdminReportsScreen extends ConsumerWidget {
  const AdminReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAdminProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Signalements')),
      body: isAdmin.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (ok) {
          if (!ok) {
            return const EmptyView(
              icon: Icons.admin_panel_settings_outlined,
              title: 'Accès réservé',
              message: 'Cette page est réservée aux administrateurs.',
            );
          }
          final reports = ref.watch(allReportsProvider);
          return reports.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(
              error: e,
              onRetry: () => ref.invalidate(allReportsProvider),
            ),
            data: (list) => list.isEmpty
                ? const EmptyView(
                    icon: Icons.inbox_rounded,
                    title: 'Aucun signalement',
                    message: 'Les nouveaux signalements apparaîtront ici.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => _ReportTile(report: list[i]),
                  ),
          );
        },
      ),
    );
  }
}

StatusChip _statusChip(ReportStatus s) => switch (s) {
  ReportStatus.open => const StatusChip(
    label: 'Nouveau',
    color: AppColors.danger,
    background: AppColors.dangerLight,
  ),
  ReportStatus.reviewing => const StatusChip(
    label: 'En examen',
    color: AppColors.warning,
    background: AppColors.warningLight,
  ),
  ReportStatus.closed => const StatusChip(
    label: 'Clôturé',
    color: AppColors.success,
    background: AppColors.successLight,
  ),
};

class _ReportTile extends ConsumerWidget {
  const _ReportTile({required this.report});

  final Report report;

  Future<void> _review(BuildContext context, WidgetRef ref) async {
    final note = TextEditingController(text: report.adminNote ?? '');
    var status = report.status == ReportStatus.open
        ? ReportStatus.reviewing
        : report.status;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Documenter le signalement',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final s in ReportStatus.values)
                    ChoiceChip(
                      label: Text(switch (s) {
                        ReportStatus.open => 'Nouveau',
                        ReportStatus.reviewing => 'En examen',
                        ReportStatus.closed => 'Clôturé',
                      }),
                      selected: status == s,
                      onSelected: (_) => setSheet(() => status = s),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Mesures prises / décision',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Enregistrer'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == true) {
      try {
        await ref
            .read(reportRepositoryProvider)
            .review(report.id, status, note.text);
        if (context.mounted) {
          AppFeedback.success(context, 'Signalement mis à jour.');
        }
      } catch (e) {
        if (context.mounted) AppFeedback.error(context, e);
      }
    }
    note.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = report;
    return SectionCard(
      onTap: () => _review(context, ref),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                r.targetType == ReportTargetType.ride
                    ? Icons.directions_car_rounded
                    : Icons.person_rounded,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  r.targetLabel.isEmpty ? r.targetId : r.targetLabel,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              _statusChip(r.status),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            r.categoryLabel,
            style: const TextStyle(
              color: AppColors.danger,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(r.description),
          const SizedBox(height: 6),
          Text(
            [
              if (r.createdAt != null) 'Reçu le ${Fmt.dateTime(r.createdAt!)}',
              'cible : ${r.targetType.name}/${r.targetId}',
            ].join(' · '),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if ((r.adminNote ?? '').isNotEmpty) ...[
            const Divider(height: 18),
            Text(
              'Note admin : ${r.adminNote}',
              style: const TextStyle(fontStyle: FontStyle.italic),
            ),
          ],
        ],
      ),
    );
  }
}
