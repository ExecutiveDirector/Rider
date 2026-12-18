// lib/features/home/widgets/document_expiry_banner.dart
//
// Warns the rider when the driving licence or insurance has expired or expires within 30 days.
// Shows nothing when everything is fine or the dates are unknown.
import 'package:flutter/material.dart';
import '../../../core/config/routes.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';

class DocumentExpiryBanner extends StatefulWidget {
  const DocumentExpiryBanner({super.key});

  @override
  State<DocumentExpiryBanner> createState() => _DocumentExpiryBannerState();
}

class _DocumentExpiryBannerState extends State<DocumentExpiryBanner> {
  List<String> _warnings = [];
  bool _expired = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      final res = await ApiService.instance.get(ApiConstants.profile);
      final d = res.data is Map ? (res.data['data'] ?? res.data) : null;
      if (d is! Map) return;
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final warnings = <String>[];
      var expired = false;
      for (final e in {'license_expiry_date': 'Driving licence', 'insurance_expiry_date': 'Insurance'}.entries) {
        final raw = d[e.key];
        if (raw == null) continue;
        final date = DateTime.tryParse(raw.toString());
        if (date == null) continue;
        final days = DateTime(date.year, date.month, date.day).difference(today).inDays;
        if (days < 0) {
          warnings.add('${e.value} expired ${-days} day${days == -1 ? '' : 's'} ago');
          expired = true;
        } else if (days <= 30) {
          warnings.add('${e.value} expires in $days day${days == 1 ? '' : 's'}');
        }
      }
      if (mounted) {
        setState(() {
          _warnings = warnings;
          _expired = expired;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_warnings.isEmpty) return const SizedBox.shrink();
    final color = _expired ? Colors.red : Colors.orange.shade800;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.pushNamed(context, AppRoutes.documents),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withOpacity(0.10),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withOpacity(0.5)),
          ),
          child: Row(children: [
            Icon(Icons.warning_amber_rounded, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Text('${_warnings.join('. ')}. Tap to update.',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ]),
        ),
      ),
    );
  }
}
