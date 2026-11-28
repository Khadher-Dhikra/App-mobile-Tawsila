import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/data/auth_repository.dart';
import '../data/report_repository.dart';
import '../domain/report.dart';

/// Écran 11 — Signalement : catégorie et description (F-23).
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({
    super.key,
    required this.targetType,
    required this.targetId,
    required this.targetLabel,
  });

  final ReportTargetType targetType;
  final String targetId;
  final String targetLabel;

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  final _form = GlobalKey<FormState>();
  final _description = TextEditingController();
  String? _category;
  bool _loading = false;
  String? _error;
  late final String _reportId = ref.read(reportRepositoryProvider).newId();

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_category == null) {
      setState(() => _error = 'Choisissez une catégorie.');
      return;
    }
    if (!_form.currentState!.validate()) return;
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    if (uid == widget.targetId) {
      setState(() => _error = 'Vous ne pouvez pas vous signaler vous-même.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref
          .read(reportRepositoryProvider)
          .create(
            id: _reportId,
            reporterId: uid,
            targetType: widget.targetType,
            targetId: widget.targetId,
            targetLabel: widget.targetLabel,
            category: _category!,
            description: _description.text,
          );
      if (!mounted) return;
      AppFeedback.success(
        context,
        'Signalement envoyé. Un administrateur va l’examiner.',
      );
      context.pop();
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isRide = widget.targetType == ReportTargetType.ride;
    if (widget.targetId.isEmpty) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyView(
          icon: Icons.error_outline_rounded,
          title: 'Signalement impossible',
          message: 'Élément à signaler introuvable.',
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Signaler')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              SectionCard(
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.dangerLight,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isRide ? Icons.directions_car_rounded : Icons.person_rounded,
                        color: AppColors.danger,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isRide ? 'Trajet signalé' : 'Membre signalé',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Text(
                            widget.targetLabel,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const SectionTitle('Catégorie'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in kReportCategories.entries)
                    ChoiceChip(
                      label: Text(e.value),
                      selected: _category == e.key,
                      onSelected: (_) => setState(() {
                        _category = e.key;
                        _error = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _description,
                minLines: 4,
                maxLines: 8,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (t.length < 10) {
                    return 'Décrivez la situation (10 caractères minimum).';
                  }
                  return null;
                },
                decoration: const InputDecoration(
                  labelText: 'Description',
                  hintText: 'Que s’est-il passé ? Date, lieu, faits…',
                  alignLabelWithHint: true,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                InlineMessage(message: _error!),
              ],
              const SizedBox(height: 12),
              const InlineMessage(
                type: InlineMessageType.info,
                message:
                    'Votre signalement est confidentiel et sera examiné par un '
                    'administrateur. Il n’entraîne pas de sanction automatique. '
                    'En cas d’urgence, contactez la police (197) ou la '
                    'protection civile (198).',
              ),
              const SizedBox(height: 20),
              PrimaryButton(
                label: 'Envoyer le signalement',
                icon: Icons.flag_rounded,
                color: AppColors.danger,
                loading: _loading,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
