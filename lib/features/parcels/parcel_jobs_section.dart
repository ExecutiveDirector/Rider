// lib/features/parcels/parcel_jobs_section.dart
//
// "Parcel deliveries" block for the rider's Home screen: the parcel jobs the
// rider has accepted and is still working on. Renders nothing when there are none.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/routes.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/parcel_job.dart';
import '../../data/providers/parcel_provider.dart';

class ParcelJobsSection extends ConsumerWidget {
  const ParcelJobsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobs = ref.watch(parcelProvider.select((s) => s.active));
    if (jobs.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        const Text('Parcel deliveries',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        const SizedBox(height: 12),
        ...jobs.map((j) => _ParcelTile(job: j)),
      ],
    );
  }
}

class _ParcelTile extends StatelessWidget {
  final ParcelJob job;
  const _ParcelTile({required this.job});

  String get _next {
    if (job.isInTransit) return 'Deliver to ${job.receiverName}';
    return job.isErrand ? 'Buy the items' : 'Pick up parcel';
  }

  @override
  Widget build(BuildContext context) {
    final dest = job.isInTransit ? job.dropoffAddress : job.pickupAddress;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => Navigator.pushNamed(context, AppRoutes.parcelJob, arguments: job.id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.violet.withOpacity(0.35)),
        ),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: AppColors.violet.withOpacity(0.12), shape: BoxShape.circle),
            child: const Icon(Icons.inventory_2_rounded, color: AppColors.violet),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(job.number, style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                Text(job.isErrand ? 'ERRAND' : 'PARCEL', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.violet)),
              ]),
              const SizedBox(height: 2),
              Text(_next, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.primaryDark)),
              Text(dest, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ]),
          ),
          if (job.earning != null)
            Text('KES ${job.earning!.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.w800)),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textHint),
        ]),
      ),
    );
  }
}
