import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/data/auth_repository.dart';
import '../../bookings/data/booking_repository.dart';
import '../../bookings/domain/booking.dart';

/// Écran 9 (côté conducteur) — Saisie et validation du code ponctuel.
/// La vérification (réservation, expiration, usage unique, tentatives,
/// autorisation) est faite par le serveur de manière atomique.
class ConfirmDepartureScreen extends ConsumerStatefulWidget {
  const ConfirmDepartureScreen({super.key, required this.bookingId});

  final String bookingId;

  @override
  ConsumerState<ConfirmDepartureScreen> createState() =>
      _ConfirmDepartureScreenState();
}

class _ConfirmDepartureScreenState
    extends ConsumerState<ConfirmDepartureScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref
          .read(bookingRepositoryProvider)
          .confirmDeparture(widget.bookingId, _code.text);
      // L'écran se met à jour via le flux de la réservation.
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUidProvider);
    final async = ref.watch(bookingProvider(widget.bookingId));
    return Scaffold(
      appBar: AppBar(title: const Text('Confirmer le départ')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (b) {
          if (b == null || b.driverId != uid) {
            return const EmptyView(
              icon: Icons.lock_rounded,
              title: 'Accès refusé',
              message: 'Seul le conducteur du trajet peut confirmer le départ.',
            );
          }
          return _content(b);
        },
      ),
    );
  }

  Widget _content(Booking b) {
    if (b.departureStatus == DepartureStatus.confirmed) {
      return EmptyView(
        icon: Icons.verified_rounded,
        title: 'Départ confirmé',
        message:
            'Le code de ${b.passengerName} a été validé'
            '${b.departureConfirmedAt == null ? '' : ' le ${Fmt.dateTime(b.departureConfirmedAt!)}'}'
            '. Bonne route !',
        actionLabel: 'Terminer',
        onAction: () => Navigator.of(context).maybePop(),
      );
    }
    final blocked =
        b.status != BookingStatus.accepted ||
        b.departureStatus == DepartureStatus.locked ||
        b.departureStatus == DepartureStatus.cancelled ||
        b.codeExpired;

    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SectionCard(
            child: Row(
              children: [
                InitialsAvatar(name: b.passengerName, size: 50),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.passengerName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        '${b.fromCity} → ${b.toCity} · '
                        '${Fmt.time(b.departureAt)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (blocked)
            InlineMessage(
              message: b.departureStatus == DepartureStatus.locked
                  ? 'Code bloqué après trop de tentatives erronées.'
                  : b.codeExpired
                  ? 'Le code de cette réservation a expiré.'
                  : 'Cette réservation ne permet plus de confirmer le départ.',
            )
          else ...[
            const Text(
              'Demandez au passager son code à 6 caractères et saisissez-le '
              'ci-dessous.',
              style: TextStyle(height: 1.45),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _code,
              autofocus: true,
              textAlign: TextAlign.center,
              textCapitalization: TextCapitalization.characters,
              maxLength: 6,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                TextInputFormatter.withFunction(
                  (_, v) => v.copyWith(text: v.text.toUpperCase()),
                ),
              ],
              validator: Validators.departureCode,
              onFieldSubmitted: (_) => _submit(),
              style: const TextStyle(
                fontSize: 30,
                letterSpacing: 10,
                fontWeight: FontWeight.w800,
              ),
              decoration: const InputDecoration(
                hintText: '••••••',
                counterText: '',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              InlineMessage(message: _error!),
            ],
            const SizedBox(height: 18),
            PrimaryButton(
              label: 'Valider le code',
              icon: Icons.verified_rounded,
              loading: _loading,
              onPressed: _submit,
            ),
            const SizedBox(height: 12),
            Text(
              'Le code est à usage unique et se bloque après 5 essais erronés.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 18),
          const TrustNotice(compact: true),
          const SizedBox(height: 8),
          const Text(
            'Ce contrôle confirme que le passager détient le code de sa '
            'réservation ; il ne remplace pas une vérification d’identité.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
