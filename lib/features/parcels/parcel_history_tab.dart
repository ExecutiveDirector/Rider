// lib/features/parcels/parcel_history_tab.dart
//
// The rider's delivered parcels (GET /riders/parcels/completed), newest first, with a summary
// strip and a read-only detail sheet. The live job screen only handles active jobs, so history
// opens its own sheet instead of navigating there.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_colors.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/models/parcel_job.dart';
import '../../data/providers/parcel_provider.dart';

class ParcelHistoryTab extends ConsumerStatefulWidget {
  const ParcelHistoryTab({super.key});

  @override
  ConsumerState<ParcelHistoryTab> createState() => _ParcelHistoryTabState();
}

class _ParcelHistoryTabState extends ConsumerState<ParcelHistoryTab> with AutomaticKeepAliveClientMixin {
  final _scroll = ScrollController();
  final List<ParcelJob> _jobs = [];
  int _page = 1;
  bool _loading = true;
  bool _more = true;
  bool _loadingMore = false;
  bool _failed = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 200) _loadMore();
    });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _jobs.isEmpty;
      _failed = false;
    });
    try {
      final first = await ref.read(parcelRepositoryProvider).getCompleted(page: 1);
      if (!mounted) return;
      setState(() {
        _jobs
          ..clear()
          ..addAll(first);
        _page = 1;
        _more = first.length >= 20;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = _jobs.isEmpty;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (!_more || _loadingMore || _loading) return;
    setState(() => _loadingMore = true);
    try {
      final next = await ref.read(parcelRepositoryProvider).getCompleted(page: _page + 1);
      if (!mounted) return;
      setState(() {
        _page++;
        _jobs.addAll(next);
        _more = next.length >= 20;
      });
    } catch (_) {
      // Keep what we have; the next scroll retries.
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_failed) {
      return AppEmptyState(
        icon: Icons.cloud_off_rounded,
        title: "Couldn't load parcel history",
        message: 'Check your connection and try again.',
        actionLabel: 'Retry',
        onAction: _load,
      );
    }
    if (_jobs.isEmpty) {
      return const AppEmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'No delivered parcels yet',
        message: 'Parcels you deliver will be listed here.',
      );
    }
    final earned = _jobs.fold<double>(0, (a, j) => a + (j.earning ?? 0));
    final km = _jobs.fold<double>(0, (a, j) => a + j.distanceKm);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _summary(earned, km),
          const SizedBox(height: 14),
          ..._jobs.map((j) => _tile(context, j)),
          if (_loadingMore) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
        ],
      ),
    );
  }

  Widget _summary(double earned, double km) {
    Widget cell(String value, String label) => Expanded(
          child: Column(children: [
            Text(value, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 11.5, fontWeight: FontWeight.w600)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(gradient: AppColors.heroGradient, borderRadius: BorderRadius.circular(20)),
      child: Row(children: [
        cell('${_jobs.length}${_more ? '+' : ''}', 'Parcels'),
        cell('KES ${earned.toStringAsFixed(0)}', 'Earned'),
        cell('${km.toStringAsFixed(0)} km', 'Distance'),
      ]),
    );
  }

  String _when(ParcelJob j) {
    final d = j.deliveredAt ?? j.createdAt;
    return d == null ? '' : DateFormat('d MMM, h:mm a').format(d);
  }

  Widget _tile(BuildContext context, ParcelJob j) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _showDetail(context, j),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.divider),
        ),
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: AppColors.violet.withOpacity(0.12), borderRadius: BorderRadius.circular(13)),
            child: const Icon(Icons.inventory_2_rounded, color: AppColors.violet),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(j.number, style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
              const SizedBox(height: 2),
              Text('To ${j.receiverName.isEmpty ? 'receiver' : j.receiverName}',
                  style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
              Text(j.dropoffAddress,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.textHint)),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(j.earning == null ? '--' : 'KES ${j.earning!.toStringAsFixed(0)}',
                style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary, fontSize: 15)),
            const SizedBox(height: 4),
            Text(_when(j), style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
          ]),
        ]),
      ),
    );
  }

  void _showDetail(BuildContext context, ParcelJob j) {
    Widget row(IconData icon, String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 18, color: AppColors.textSecondary),
            const SizedBox(width: 10),
            SizedBox(width: 84, child: Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13))),
            Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5))),
          ]),
        );
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(j.number, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: AppColors.success.withOpacity(0.12), borderRadius: BorderRadius.circular(12)),
                child: const Text('Delivered', style: TextStyle(color: AppColors.success, fontWeight: FontWeight.w800, fontSize: 12)),
              ),
            ]),
            const SizedBox(height: 10),
            row(Icons.trip_origin_rounded, 'Pickup', j.pickupAddress),
            row(Icons.location_on_rounded, 'Drop-off', j.dropoffAddress),
            row(Icons.person_outline_rounded, 'Receiver', '${j.receiverName}${j.receiverPhone.isEmpty ? '' : '  -  ${j.receiverPhone}'}'),
            if (j.errand?.itemCost != null) row(Icons.receipt_long_rounded, 'Items paid', 'KES ${j.errand!.itemCost!.toStringAsFixed(0)} (paid back to you)'),
            if (j.description.isNotEmpty) row(Icons.inventory_2_outlined, j.isErrand ? 'Errand' : 'Parcel', '${j.sizeLabel}${j.fragile ? ' (fragile)' : ''}  -  ${j.description}'),
            row(Icons.route_rounded, 'Distance', '${j.distanceKm.toStringAsFixed(1)} km${j.durationMin == null ? '' : '  -  ${j.durationMin} min'}'),
            row(Icons.payments_outlined, 'Payment', '${j.paymentMethod.isEmpty ? '--' : j.paymentMethod}  (${j.paymentStatus.isEmpty ? '--' : j.paymentStatus})'),
            row(Icons.schedule_rounded, 'Delivered', _when(j)),
            const Divider(height: 22),
            Row(children: [
              const Expanded(child: Text('You earned', style: TextStyle(fontWeight: FontWeight.w700))),
              Text(j.earning == null ? '--' : 'KES ${j.earning!.toStringAsFixed(0)}',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.primary)),
            ]),
          ]),
        ),
      ),
    );
  }
}
