// lib/features/float/float_screen.dart
//
// The rider's float: money they spent at the shop on "Shop for me" errands, paid back here.
// Withdrawing it needs admin approval (it becomes a pending payout, same as earnings).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/config/routes.dart';
import '../../core/constants/app_colors.dart';
import '../../core/services/api_service.dart';
import '../../core/utils/json_utils.dart';

class FloatScreen extends StatefulWidget {
  const FloatScreen({super.key});

  @override
  State<FloatScreen> createState() => _FloatScreenState();
}

class _FloatScreenState extends State<FloatScreen> {
  bool _loading = true;
  String? _error;
  double _balance = 0;
  double _pending = 0;
  double _min = 100;
  List<Map<String, dynamic>> _repayments = [];
  List<Map<String, dynamic>> _withdrawals = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final res = await ApiService.instance.get('/riders/float');
      final d = Map<String, dynamic>.from((res.data is Map ? res.data['data'] : null) as Map? ?? const {});
      List<Map<String, dynamic>> list(dynamic v) =>
          (v as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      if (!mounted) return;
      setState(() {
        _balance = asDoubleOr(d['balance']);
        _pending = asDoubleOr(d['pending_approval']);
        _min = asDoubleOr(d['min_withdraw'], 100);
        _repayments = list(d['repayments']);
        _withdrawals = list(d['withdrawals']);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = dioErrorMessage(e);
          _loading = false;
        });
      }
    }
  }

  void _toast(String m, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(m),
        backgroundColor: error ? AppColors.error : null,
        behavior: SnackBarBehavior.floating,
      ));
  }

  Future<void> _withdraw() async {
    final amountCtrl = TextEditingController(text: _balance.toStringAsFixed(0));
    final phoneCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Withdraw from float'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
            controller: amountCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: 'Amount (KES)', helperText: 'Minimum KES ${_min.toStringAsFixed(0)}'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'M-Pesa number (optional)', helperText: 'Leave empty to use your number on file'),
          ),
          const SizedBox(height: 10),
          const Text('An admin must approve this before it is paid.', style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Request')),
        ],
      ),
    );
    final amount = double.tryParse(amountCtrl.text.trim());
    final phone = phoneCtrl.text.trim();
    amountCtrl.dispose();
    phoneCtrl.dispose();
    if (ok != true) return;
    if (amount == null || amount <= 0) {
      _toast('Enter an amount', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ApiService.instance.post('/riders/float/withdraw', data: {
        'amount': amount,
        'method': 'mpesa',
        if (phone.isNotEmpty) 'mpesa_phone': phone,
      });
      _toast('Requested. Waiting for admin approval.');
      await _load();
    } catch (e) {
      _toast(dioErrorMessage(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _date(dynamic v) {
    final d = DateTime.tryParse('$v')?.toLocal();
    return d == null ? '' : '${d.day}/${d.month}/${d.year}';
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'completed':
      case 'approved':
        return AppColors.success;
      case 'rejected':
      case 'failed':
        return AppColors.error;
      default:
        return AppColors.warning;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('My float')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, style: const TextStyle(color: AppColors.error)),
                    TextButton(onPressed: _load, child: const Text('Retry')),
                  ]),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(color: AppColors.primaryDark, borderRadius: BorderRadius.circular(20)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('FLOAT BALANCE', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 11.5, letterSpacing: 0.6)),
                        const SizedBox(height: 6),
                        Text('KES ${_balance.toStringAsFixed(0)}',
                            style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900)),
                        if (_pending > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text('KES ${_pending.toStringAsFixed(0)} waiting for admin approval',
                                style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                          ),
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: _busy || _balance < _min ? null : _withdraw,
                          style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.primaryDark),
                          child: Text(_balance < _min ? 'Minimum KES ${_min.toStringAsFixed(0)} to withdraw' : 'Request withdrawal'),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'When you buy items for a "Shop for me" errand with your own money, the cost is paid back here after delivery. '
                      'Your delivery fee goes to your normal earnings. Withdrawals from the float are paid once an admin approves them.',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.35),
                    ),
                    const SizedBox(height: 18),
                    const Text('Withdrawals', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 6),
                    if (_withdrawals.isEmpty)
                      const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('No withdrawals yet.', style: TextStyle(color: AppColors.textSecondary)))
                    else
                      for (final w in _withdrawals)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('KES ${asDoubleOr(w['amount']).toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(
                              '${_date(w['date'])}${(w['rejection_reason'] ?? '').toString().isEmpty ? '' : ' · ${w['rejection_reason']}'}'),
                          trailing: Text('${w['status']}'.toUpperCase(),
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: _statusColor('${w['status']}'))),
                        ),
                    const SizedBox(height: 14),
                    const Text('Errand repayments', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 6),
                    if (_repayments.isEmpty)
                      const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Repayments for items you bought will show here.', style: TextStyle(color: AppColors.textSecondary)))
                    else
                      for (final r in _repayments)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.shopping_bag_rounded, color: AppColors.violet),
                          title: Text('${r['number']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('${r['store'] ?? 'Shop'} · ${_date(r['date'])}'),
                          trailing: Text('+KES ${asDoubleOr(r['amount']).toStringAsFixed(0)}',
                              style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.success)),
                        ),
                  ]),
                ),
    );
  }
}

/// Entry card for the Earnings > Cash & payouts screen.
class FloatEntryCard extends StatelessWidget {
  const FloatEntryCard({super.key});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => Navigator.pushNamed(context, AppRoutes.riderFloat),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.divider),
        ),
        child: const Row(children: [
          Icon(Icons.account_balance_wallet_rounded, color: AppColors.violet),
          SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('My float', style: TextStyle(fontWeight: FontWeight.w800)),
              Text('Repayments for items you bought on errands', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded),
        ]),
      ),
    );
  }
}
