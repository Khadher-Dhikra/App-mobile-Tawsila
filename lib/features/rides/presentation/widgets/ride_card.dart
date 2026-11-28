import 'package:flutter/material.dart';

import '../../../../core/data/governorates.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/common.dart';
import '../../../../core/widgets/governorate_image.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../domain/ride.dart';

/// Carte de trajet : images des deux gouvernorats, horaire, places,
/// contribution, point de rencontre et conducteur (F-13).
class RideCard extends StatelessWidget {
  const RideCard({
    super.key,
    required this.ride,
    required this.onTap,
    this.showStatus = false,
    this.footer,
  });

  final Ride ride;
  final VoidCallback onTap;
  final bool showStatus;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 96,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: GovernorateImage(
                          governorateId: ride.fromGovernorate,
                          radius: 0,
                        ),
                      ),
                      Expanded(
                        child: GovernorateImage(
                          governorateId: ride.toGovernorate,
                          radius: 0,
                        ),
                      ),
                    ],
                  ),
                  Positioned(
                    left: 12,
                    top: 10,
                    child: _Pill(
                      text: Fmt.relativeDay(ride.departureAt),
                      icon: Icons.calendar_today_rounded,
                    ),
                  ),
                  Positioned(
                    right: 12,
                    top: 10,
                    child: showStatus
                        ? StatusChip.ride(ride.displayStatus())
                        : _Pill(
                            text: Fmt.tnd(ride.priceTnd),
                            icon: Icons.payments_rounded,
                            strong: true,
                          ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _Timeline(),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Place(
                              time: Fmt.time(ride.departureAt),
                              city: ride.fromCity,
                              gov: governorateName(ride.fromGovernorate),
                            ),
                            const SizedBox(height: 14),
                            _Place(
                              time: null,
                              city: ride.toCity,
                              gov: governorateName(ride.toGovernorate),
                            ),
                          ],
                        ),
                      ),
                      if (showStatus)
                        Text(
                          Fmt.tnd(ride.priceTnd),
                          style: t.titleMedium?.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(
                        Icons.place_outlined,
                        size: 16,
                        color: AppColors.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          ride.meetingPoint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.bodySmall,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 22),
                  Row(
                    children: [
                      InitialsAvatar(name: ride.driverName, size: 32),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          ride.driverName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Icon(
                        Icons.event_seat_rounded,
                        size: 18,
                        color: ride.seatsAvailable > 0
                            ? AppColors.success
                            : AppColors.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        ride.seatsAvailable > 0
                            ? '${Fmt.seats(ride.seatsAvailable)} libre${ride.seatsAvailable > 1 ? 's' : ''}'
                            : 'Complet',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: ride.seatsAvailable > 0
                              ? AppColors.success
                              : AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  if (footer != null) ...[
                    const SizedBox(height: 12),
                    footer!,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.icon, this.strong = false});

  final String text;
  final IconData icon;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: strong ? AppColors.primary : Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: strong ? Colors.white : AppColors.primary,
          ),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: strong ? Colors.white : AppColors.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Column(
        children: [
          Container(
            width: 11,
            height: 11,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.primary, width: 2.5),
            ),
          ),
          Container(width: 2, height: 30, color: AppColors.border),
          Container(
            width: 11,
            height: 11,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _Place extends StatelessWidget {
  const _Place({required this.time, required this.city, required this.gov});

  final String? time;
  final String city;
  final String gov;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        if (time != null) ...[
          Text(
            time!,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            city,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            gov == city ? '' : gov,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}
