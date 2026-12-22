// lib/features/parcels/parcel_offer_sheet.dart
//
// Accept / decline sheet for an incoming parcel delivery, with the same
// ringing + countdown behaviour as the order offer sheet.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/routes.dart';
import '../../core/constants/app_colors.dart';
import '../../core/services/order_alert_sound_service.dart';
import '../../data/models/parcel_job.dart';
import '../../data/providers/parcel_provider.dart';

class ParcelOfferSheet extends ConsumerStatefulWidget {
  final ParcelJob parcel;
  const ParcelOfferSheet({super.key, required this.parcel});

  @override
  ConsumerState<ParcelOfferSheet> createState() => _ParcelOfferSheetState();
}

class _ParcelOfferSheetState extends ConsumerState<ParcelOfferSheet> {
  static const _defaultSeconds = 20;
  late final DateTime _deadline;
  late final int _total;
  int _remaining = _defaultSeconds;
  Timer? _timer;
  bool _busy = false;
  bool _handled = false;

  @override
  void initState() {
    super.initState();
    OrderAlertSoundService.instance.play();
    var secs = _defaultSeconds;
    final left = widget.parcel.offerSecondsLeft;
    if (widget.parcel.offerExpiresAt != null) secs = left.clamp(5, 45).toInt();
    _total = secs;
    _deadline = DateTime.now().add(Duration(seconds: secs));
    _remaining = secs;
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      final r = _deadline.difference(DateTime.now()).inSeconds + 1;
      if (!mounted) return;
      if (r <= 0) {
        _timer?.cancel();
        _decline(auto: true);
      } else if (r != _remaining) {
        setState(() => _remaining = r > _total ? _total : r);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    OrderAlertSoundService.instance.stop();
    super.dispose();
  }

  Future<void> _accept() async {
    if (_handled || _busy) return;
    setState(() => _busy = true);
    _handled = true;
    _timer?.cancel();
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final notifier = ref.read(parcelProvider.notifier);
    final id = widget.parcel.id;
    final ok = await notifier.accept(id);
    // Read everything from `ref` before popping: this widget is disposed afterwards.
    final err = notifier.state.error ?? 'This parcel is no longer available';
    if (nav.canPop()) nav.pop();
    if (ok) {
      nav.pushNamed(AppRoutes.parcelJob, arguments: id);
    } else {
      messenger?.showSnackBar(SnackBar(content: Text(err), behavior: SnackBarBehavior.floating));
    }
  }

  Future<void> _decline({bool auto = false}) async {
    if (_handled) return;
    _handled = true;
    _timer?.cancel();
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
    await ref.read(parcelProvider.notifier).decline(widget.parcel.id, reason: auto ? 'No response' : 'Declined by rider');
  }

  @override
  Widget build(BuildContext context) {
    // Closed from outside (customer cancelled, offer taken back): close with it.
    ref.listen(parcelProvider.select((s) => s.incoming?.id), (prev, next) {
      if (prev == widget.parcel.id && next != widget.parcel.id && !_handled) {
        _handled = true;
        _timer?.cancel();
        if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
      }
    });

    final p = widget.parcel;
    final progress = _total == 0 ? 0.0 : (_remaining / _total).clamp(0.0, 1.0);
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: AppColors.violet.withOpacity(0.14), borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(p.isErrand ? Icons.shopping_basket_rounded : Icons.inventory_2_rounded, size: 15, color: AppColors.violet),
                  const SizedBox(width: 6),
                  Text(p.isErrand ? 'SHOP FOR ME' : 'PARCEL DELIVERY',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.violet, letterSpacing: 0.4)),
                ]),
              ),
              const Spacer(),
              Text('${_remaining}s', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ]),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                color: _remaining <= 5 ? AppColors.error : AppColors.primary,
                backgroundColor: AppColors.divider,
              ),
            ),
            const SizedBox(height: 14),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(
                p.earning != null ? 'KES ${p.earning!.toStringAsFixed(0)}' : 'KES ${p.total.toStringAsFixed(0)}',
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: AppColors.primaryDark),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(p.earning != null ? 'you earn' : 'fare',
                    style: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
              ),
              const Spacer(),
              Text('${p.distanceKm.toStringAsFixed(1)} km${p.durationMin != null ? ' · ~${p.durationMin} min' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 14),
            _stop(AppColors.primary, false, p.isErrand ? 'SHOP' : 'PICKUP', p.pickupAddress),
            _stop(AppColors.error, true, 'DROP-OFF', p.dropoffAddress),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 6, children: [
              if (p.isErrand)
                _chip(Icons.account_balance_wallet_rounded, 'You pay up to KES ${p.errand!.budget.toStringAsFixed(0)} for items',
                    color: AppColors.warning)
              else
                _chip(Icons.straighten_rounded, '${p.sizeLabel} parcel'),
              if (p.fragile) _chip(Icons.warning_amber_rounded, 'Fragile', color: AppColors.warning),
              if (p.amountDue > 0)
                _chip(Icons.payments_rounded,
                    'Collect KES ${p.amountDue.toStringAsFixed(0)} ${p.cashCollectAt == 'pickup' ? 'at pickup' : 'at drop-off'}',
                    color: AppColors.error)
              else
                _chip(Icons.check_circle_outline_rounded, 'Already paid', color: AppColors.success),
            ]),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _decline(),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  child: const Text('Decline'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: _busy ? null : _accept,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: AppColors.primary),
                  child: _busy
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                      : Text(p.isErrand ? 'Accept errand' : 'Accept parcel', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _stop(Color c, bool square, String label, String addr) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                  color: c, shape: square ? BoxShape.rectangle : BoxShape.circle, borderRadius: square ? BorderRadius.circular(2) : null),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.textHint, letterSpacing: 0.5)),
              Text(addr, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
      );

  Widget _chip(IconData i, String t, {Color color = AppColors.textSecondary}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(color: color.withOpacity(0.10), borderRadius: BorderRadius.circular(18)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 14, color: color),
          const SizedBox(width: 5),
          Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
        ]),
      );
}
