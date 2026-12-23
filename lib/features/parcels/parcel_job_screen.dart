// lib/features/parcels/parcel_job_screen.dart
//
// One accepted parcel job, step by step:
//   accepted  : on my way -> arrived -> confirm pickup (collect cash if the sender pays cash)
//   in_transit: start trip -> arrived -> hand over with the receiver's 4-digit code
//               (collect cash if the receiver pays)
// plus "can't do this job" (before pickup) and "couldn't deliver" (after pickup).
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_colors.dart';
import '../../core/services/location_service.dart';
import '../../core/utils/navigation_launcher.dart';
import '../../data/models/parcel_job.dart';
import '../../data/providers/parcel_provider.dart';

class ParcelJobScreen extends ConsumerStatefulWidget {
  final String parcelId; // "P12"
  const ParcelJobScreen({super.key, required this.parcelId});

  @override
  ConsumerState<ParcelJobScreen> createState() => _ParcelJobScreenState();
}

class _ParcelJobScreenState extends ConsumerState<ParcelJobScreen> {
  bool _busy = false;
  bool _loadedOnce = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (ref.read(parcelProvider).byId(widget.parcelId) == null) {
        await ref.read(parcelProvider.notifier).fetchActive();
      }
      if (mounted) setState(() => _loadedOnce = true);
    });
  }

  void _toast(String m, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(m),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? AppColors.error : null,
      ));
  }

  /// Runs a mutation, showing the error (if any). Returns true on success.
  Future<bool> _run(Future<String?> Function() action) async {
    if (_busy) return false;
    setState(() => _busy = true);
    final err = await action();
    if (!mounted) return err == null;
    setState(() => _busy = false);
    if (err != null) _toast(err, error: true);
    return err == null;
  }

  ParcelNotifier get _n => ref.read(parcelProvider.notifier);

  // ── actions ───────────────────────────────────────────────────────────────
  Future<void> _primary(ParcelJob j) async {
    if (_mustCollectEmpty(j)) {
      final ok = await _run(() => _n.sendProgress(j.id, 'collected_empty'));
      if (ok) _toast('Empty cylinder collected. Now head to the shop.');
      return;
    }
    if (j.isAccepted) {
      switch (j.progress) {
        case 'arrived_pickup':
          return _confirmPickup(j);
        case 'en_route_pickup':
          await _run(() => _n.sendProgress(j.id, 'arrived_pickup'));
          return;
        default:
          await _run(() => _n.sendProgress(j.id, 'en_route_pickup'));
          return;
      }
    }
    if (j.isInTransit) {
      switch (j.progress) {
        case 'arrived_dropoff':
          return _handOver(j);
        case 'en_route_dropoff':
          await _run(() => _n.sendProgress(j.id, 'arrived_dropoff'));
          return;
        default:
          await _run(() => _n.sendProgress(j.id, 'en_route_dropoff'));
          return;
      }
    }
  }

  /// Gas refill errands start at the customer: take their empty cylinder, then go to the shop.
  bool _mustCollectEmpty(ParcelJob j) =>
      j.isAccepted && j.isErrand && j.errand!.needsEmpty && !j.errand!.emptyCollected;

  Future<void> _confirmShopping(ParcelJob j) async {
    final cost = await showDialog<double>(
      context: context,
      builder: (_) => _ItemCostDialog(budget: j.errand!.budget),
    );
    if (cost == null || !mounted) return;
    final photo = await _askForPhoto('Photo of the receipt', 'Take a clear photo of the receipt. It is your proof of what you paid.');
    final ok = await _run(() => _n.confirmPickup(j.id, itemCost: cost, photoPath: photo));
    if (ok) _toast('Shopping recorded. Head to the customer.');
  }

  Future<void> _confirmPickup(ParcelJob j) async {
    if (j.isErrand) return _confirmShopping(j);
    double? cash;
    if (j.cashAtPickup) {
      cash = await _confirmCash(j.amountDue, 'the sender');
      if (cash == null) return;
    }
    // Optional proof: a photo of the parcel as collected (protects the rider and the sender).
    final photo = await _askForPhoto('Photo of the parcel', 'Take a quick photo of the parcel before you leave. You can skip this.');
    final ok = await _run(() => _n.confirmPickup(j.id, cashCollected: cash, photoPath: photo));
    if (ok) _toast('Pickup confirmed. Head to the drop-off.');
  }

  Future<void> _handOver(ParcelJob j) async {
    final res = await showModalBottomSheet<_HandOverResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _HandOverSheet(job: j),
    );
    if (res == null) return;
    final pos = await LocationService.instance.getCurrentPosition();
    final ok = await _run(() => _n.deliver(
          j.id,
          code: res.code,
          cashCollected: res.cash,
          photoPath: res.photoPath,
          lat: pos?.latitude,
          lng: pos?.longitude,
        ));
    if (ok && mounted) {
      _toast('Delivery complete. Nice work!');
      Navigator.of(context).pop();
    }
  }

  /// Opens the camera; returns the file path or null (skipped / camera unavailable).
  Future<String?> _takePhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: 1280,
        imageQuality: 70,
      );
      return picked?.path;
    } catch (_) {
      _toast('Could not open the camera. Check the camera permission.', error: true);
      return null;
    }
  }

  Future<String?> _askForPhoto(String title, String body) async {
    final take = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Skip')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Take photo')),
        ],
      ),
    );
    return take == true ? _takePhoto() : null;
  }

  Future<double?> _confirmCash(double due, String from) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Collect KES ${due.toStringAsFixed(0)}'),
        content: Text('Take the cash from $from before continuing. The amount is added to your cash-in-hand.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not yet')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('I have the cash')),
        ],
      ),
    );
    return yes == true ? due : null;
  }

  Future<void> _release(ParcelJob j) async {
    final reason = await _askReason(
      title: "Can't do this job?",
      hint: 'Tell us why (e.g. bike problem)',
      confirm: 'Hand back',
    );
    if (reason == null) return;
    final ok = await _run(() => _n.release(j.id, reason));
    if (ok && mounted) {
      _toast('Handed back. We will find another rider.');
      Navigator.of(context).pop();
    }
  }

  Future<void> _fail(ParcelJob j) async {
    final res = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _FailDialog(errand: j.isErrand),
    );
    if (res == null) return;
    final ok = await _run(() => _n.fail(j.id, reasonCode: res.$1, note: res.$2));
    if (ok && mounted) {
      _toast(j.isErrand ? 'Recorded. Contact support about the items you bought.' : 'Recorded. Please return the parcel to the sender.');
      Navigator.of(context).pop();
    }
  }

  Future<String?> _askReason({required String title, required String hint, required String confirm}) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(controller: ctrl, maxLength: 150, decoration: InputDecoration(hintText: hint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Back')),
          FilledButton(
            onPressed: () => Navigator.pop(c, ctrl.text.trim().isEmpty ? 'Rider unavailable' : ctrl.text.trim()),
            child: Text(confirm),
          ),
        ],
      ),
    );
  }

  // ── UI ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final job = ref.watch(parcelProvider.select((s) => s.byId(widget.parcelId)));
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(job?.number ?? 'Parcel delivery')),
      body: job == null
          ? Center(
              child: !_loadedOnce
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.inventory_2_outlined, size: 48, color: AppColors.textHint),
                        const SizedBox(height: 10),
                        const Text('This parcel is no longer active.', style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back')),
                      ]),
                    ),
            )
          : _body(job),
    );
  }

  String _primaryLabel(ParcelJob j) {
    if (_mustCollectEmpty(j)) return 'I have the empty cylinder';
    if (j.isAccepted) {
      switch (j.progress) {
        case 'arrived_pickup':
          if (j.isErrand) return 'Enter receipt total';
          return j.cashAtPickup ? 'Collect KES ${j.amountDue.toStringAsFixed(0)} & confirm pickup' : 'Confirm pickup';
        case 'en_route_pickup':
          return j.isErrand ? "I've arrived at the shop" : "I've arrived at pickup";
        default:
          return j.isErrand ? "I'm on my way to shop" : "I'm on my way to pickup";
      }
    }
    switch (j.progress) {
      case 'arrived_dropoff':
        return j.isErrand ? 'Hand over shopping' : 'Hand over parcel';
      case 'en_route_dropoff':
        return "I've arrived at drop-off";
      default:
        return 'Start trip to drop-off';
    }
  }

  Widget _body(ParcelJob j) {
    final collectEmpty = _mustCollectEmpty(j);
    final toPickup = j.isAccepted && !collectEmpty;
    final noShopYet = toPickup && j.isErrand && j.errand!.store == null;
    final targetLat = noShopYet ? null : (toPickup ? j.pickupLat : j.dropoffLat);
    final targetLng = toPickup ? j.pickupLng : j.dropoffLng;
    final contactName = toPickup ? j.pickupContactName : j.receiverName;
    final contactPhone = toPickup ? j.pickupContactPhone : j.receiverPhone;

    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(toPickup ? Icons.store_mall_directory_rounded : Icons.flag_rounded, color: AppColors.violet),
              const SizedBox(width: 8),
              Text(collectEmpty ? 'Collect the empty cylinder' : toPickup ? (j.isErrand ? 'Go to the shop' : 'Go to pickup') : (j.isErrand ? 'Deliver to customer' : 'Deliver to receiver'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const Spacer(),
              if (j.earning != null)
                Text('KES ${j.earning!.toStringAsFixed(0)}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.primaryDark)),
            ]),
            const SizedBox(height: 10),
            Text(toPickup ? j.pickupAddress : j.dropoffAddress, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            if ((toPickup ? j.pickupNote : j.dropoffNote)?.isNotEmpty ?? false)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Note: ${toPickup ? j.pickupNote : j.dropoffNote}',
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
              ),
            if (contactName != null && contactName.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('${toPickup ? (j.isErrand ? 'Shop' : 'Sender') : (j.isErrand ? 'Customer' : 'Receiver')}: $contactName',
                  style: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 12),
            Row(children: [
              if (targetLat != null && targetLng != null)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      if (!await launchNavigation(targetLat, targetLng) && mounted) _toast('No maps app found', error: true);
                    },
                    icon: const Icon(Icons.navigation_rounded, size: 18),
                    label: const Text('Navigate'),
                  ),
                ),
              if (targetLat != null && contactPhone != null && contactPhone.isNotEmpty) const SizedBox(width: 10),
              if (contactPhone != null && contactPhone.isNotEmpty)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      if (!await launchPhoneCall(contactPhone) && mounted) _toast('Could not open the dialler', error: true);
                    },
                    icon: const Icon(Icons.call_rounded, size: 18),
                    label: Text(toPickup && j.isErrand ? 'Call customer' : 'Call'),
                  ),
                ),
            ]),
          ])),
          if (j.amountDue > 0) _cashBanner(j),
          if (j.isErrand) _shoppingCard(j.errand!),
          _card(Column(children: [
            if (!j.isErrand) _line('Parcel', '${j.description}${j.fragile ? '  (fragile)' : ''}'),
            _line('Size', j.sizeLabel),
            _line('Distance', '${j.distanceKm.toStringAsFixed(1)} km'),
            _line('From', j.pickupAddress),
            _line('To', j.dropoffAddress),
            _line('Receiver', '${j.receiverName} · ${j.receiverPhone}'),
          ])),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: _busy ? null : (j.isAccepted ? () => _release(j) : () => _fail(j)),
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              child: Text(j.isAccepted ? "I can't do this job" : (j.isErrand ? "I couldn't deliver this shopping" : "I couldn't deliver this parcel")),
            ),
          ),
        ]),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _busy ? null : () => _primary(j),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), backgroundColor: AppColors.primary),
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                : Text(_primaryLabel(j), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
        ),
      ),
    ]);
  }

  Widget _shoppingCard(ErrandInfo e) => _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Shopping list', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 8),
        for (final i in e.items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(i.label, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        const Divider(),
        Text(
          e.itemCost == null
              ? 'Spend no more than KES ${e.budget.toStringAsFixed(0)}. You pay the shop and are paid back after delivery.'
              : 'You paid KES ${e.itemCost!.toStringAsFixed(0)}. It is added to your earnings after delivery.',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
        ),
      ]));

  Widget _cashBanner(ParcelJob j) {
    final when = j.cashCollectAt == 'pickup' ? 'from the sender at pickup' : 'from the receiver at drop-off';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.warning.withOpacity(0.12), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        const Icon(Icons.payments_rounded, color: AppColors.warning),
        const SizedBox(width: 10),
        Expanded(
          child: Text('Collect KES ${j.amountDue.toStringAsFixed(0)} cash $when.',
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }

  Widget _card(Widget child) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.divider),
        ),
        child: child,
      );

  Widget _line(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 78, child: Text(k, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5))),
          Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
        ]),
      );
}

class _HandOverResult {
  final String code;
  final double? cash;
  final String? photoPath;
  const _HandOverResult(this.code, this.cash, [this.photoPath]);
}

/// Receiver's 4-digit code (+ cash confirmation when the receiver pays).
class _HandOverSheet extends StatefulWidget {
  final ParcelJob job;
  const _HandOverSheet({required this.job});

  @override
  State<_HandOverSheet> createState() => _HandOverSheetState();
}

class _HandOverSheetState extends State<_HandOverSheet> {
  final _code = TextEditingController();
  bool _cashOk = false;
  String? _photoPath;

  Future<void> _snap() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: 1280,
        imageQuality: 70,
      );
      if (picked != null && mounted) setState(() => _photoPath = picked.path);
    } catch (_) {}
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final needCash = widget.job.cashAtDropoff;
    final ready = _code.text.length == 4 && (!needCash || _cashOk);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.job.isErrand ? 'Hand over the shopping' : 'Hand over the parcel', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Ask ${widget.job.receiverName} for the 4-digit delivery code from their app or SMS.',
                style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 14),
            TextField(
              controller: _code,
              autofocus: true,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 4,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: 12),
              decoration: const InputDecoration(counterText: '', hintText: '••••'),
              onChanged: (_) => setState(() {}),
            ),
            if (needCash)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _cashOk,
                onChanged: (v) => setState(() => _cashOk = v ?? false),
                title: Text('I collected KES ${widget.job.amountDue.toStringAsFixed(0)} cash',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                controlAffinity: ListTileControlAffinity.leading,
              ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: _snap,
              icon: Icon(_photoPath == null ? Icons.photo_camera_outlined : Icons.check_circle, size: 18),
              label: Text(_photoPath == null ? 'Add a photo at hand-over (optional)' : 'Photo added - tap to retake'),
            ),
            if (_photoPath != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(File(_photoPath!), height: 90, width: double.infinity, fit: BoxFit.cover),
                ),
              ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: ready ? () => Navigator.pop(context, _HandOverResult(_code.text, needCash ? widget.job.amountDue : null, _photoPath)) : null,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: AppColors.primary),
              child: const Text('Complete delivery', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _FailDialog extends StatefulWidget {
  final bool errand;
  const _FailDialog({required this.errand});

  @override
  State<_FailDialog> createState() => _FailDialogState();
}

class _FailDialogState extends State<_FailDialog> {
  String? _code;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final needNote = _code == 'other';
    final ok = _code != null && (!needNote || _note.text.trim().isNotEmpty);
    return AlertDialog(
      title: const Text("Couldn't deliver"),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final e in kParcelFailReasons.entries)
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: e.key,
              groupValue: _code,
              onChanged: (v) => setState(() => _code = v),
              title: Text(e.value, style: const TextStyle(fontSize: 14)),
            ),
          TextField(
            controller: _note,
            maxLength: 200,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: needNote ? 'Note (required)' : 'Note (optional)'),
          ),
          Text(widget.errand ? 'Keep the receipt and contact support to be paid back.' : 'Return the parcel to the sender after reporting.',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
        FilledButton(
          onPressed: ok ? () => Navigator.pop(context, (_code!, _note.text.trim())) : null,
          child: const Text('Report'),
        ),
      ],
    );
  }
}

/// Receipt total for an errand. Returns null if the rider backs out.
class _ItemCostDialog extends StatefulWidget {
  final double budget;
  const _ItemCostDialog({required this.budget});

  @override
  State<_ItemCostDialog> createState() => _ItemCostDialogState();
}

class _ItemCostDialogState extends State<_ItemCostDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cost = double.tryParse(_ctrl.text);
    final over = cost != null && cost > widget.budget;
    return AlertDialog(
      title: const Text('Receipt total'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          prefixText: 'KES ',
          helperText: 'Budget: KES ${widget.budget.toStringAsFixed(0)}',
          errorText: over ? 'Over budget. Call the customer or remove something.' : null,
          errorMaxLines: 2,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
        FilledButton(
          onPressed: cost != null && cost > 0 && !over ? () => Navigator.pop(context, cost) : null,
          child: const Text('Confirm'),
        ),
      ],
    );
  }
}
