import 'package:flutter/material.dart';

import '../../features/bookings/domain/booking.dart';
import '../../features/rides/domain/ride.dart';
import '../theme/app_colors.dart';

class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    required this.color,
    required this.background,
    this.icon,
  });

  final String label;
  final Color color;
  final Color background;
  final IconData? icon;

  factory StatusChip.ride(RideDisplayStatus s) => switch (s) {
    RideDisplayStatus.open => const StatusChip(
      label: 'Ouvert',
      color: AppColors.success,
      background: AppColors.successLight,
      icon: Icons.event_available_rounded,
    ),
    RideDisplayStatus.full => const StatusChip(
      label: 'Complet',
      color: AppColors.warning,
      background: AppColors.warningLight,
      icon: Icons.event_seat_rounded,
    ),
    RideDisplayStatus.cancelled => const StatusChip(
      label: 'Annulé',
      color: AppColors.danger,
      background: AppColors.dangerLight,
      icon: Icons.block_rounded,
    ),
    RideDisplayStatus.past => const StatusChip(
      label: 'Passé',
      color: AppColors.textMuted,
      background: AppColors.neutralLight,
      icon: Icons.history_rounded,
    ),
  };

  factory StatusChip.booking(BookingStatus s) => switch (s) {
    BookingStatus.pending => const StatusChip(
      label: 'En attente',
      color: AppColors.warning,
      background: AppColors.warningLight,
      icon: Icons.hourglass_top_rounded,
    ),
    BookingStatus.accepted => const StatusChip(
      label: 'Acceptée',
      color: AppColors.success,
      background: AppColors.successLight,
      icon: Icons.check_circle_rounded,
    ),
    BookingStatus.rejected => const StatusChip(
      label: 'Refusée',
      color: AppColors.danger,
      background: AppColors.dangerLight,
      icon: Icons.cancel_rounded,
    ),
    BookingStatus.cancelled => const StatusChip(
      label: 'Annulée',
      color: AppColors.textMuted,
      background: AppColors.neutralLight,
      icon: Icons.do_not_disturb_on_rounded,
    ),
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
