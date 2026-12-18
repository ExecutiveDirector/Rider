// lib/features/stock/stock_check_screen.dart
//
// Gas stock check: the rider records the cylinders they loaded at the start of a shift and the
// ones they hand back at the end, so full/empty counts can be reconciled.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/services/api_service.dart';

class StockCheckScreen extends StatefulWidget {
  const StockCheckScreen({super.key});

  @override
  State<StockCheckScreen> createState() => _StockCheckScreenState();
}

class _StockCheckScreenState extends State<StockCheckScreen> {
  static const _path = '/riders/stock-checks';
  String _kind = 'load';
  final _full = TextEditingController(text: '0');
  final _empty = TextEditingController(text: '0');
  final _note = TextEditingController();
  bool _saving = false;
  bool _loading = true;
  List<Map<String, dynamic>> _history = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _full.dispose();
    _empty.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final res = await ApiService.instance.get(_path);
      final raw = res.data is Map ? res.data['data'] : res.data;
      final list = (raw as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (mounted) setState(() => _history = list);
    } catch (_) {
      // History is a nice-to-have; saving still works.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(String m, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(m),
      backgroundColor: error ? AppColors.error : null,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<void> _save() async {
    final full = int.tryParse(_full.text.trim());
    final empty = int.tryParse(_empty.text.trim());
    if (full == null || empty == null) {
      _toast('Enter whole numbers for both counts', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await ApiService.instance.post(_path, data: {
        'kind': _kind,
        'full_cylinders': full,
        'empty_cylinders': empty,
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
      });
      if (!mounted) return;
      _toast('Stock check saved');
      _note.clear();
      await _loadHistory();
    } catch (_) {
      if (mounted) _toast('Could not save. Check your connection and try again.', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _count(String label, TextEditingController c) => Expanded(
        child: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Gas stock check')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'load', label: Text('Loaded'), icon: Icon(Icons.upload_rounded)),
              ButtonSegment(value: 'return', label: Text('Returned'), icon: Icon(Icons.download_rounded)),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
          const SizedBox(height: 6),
          Text(
            _kind == 'load'
                ? 'Count the cylinders on your vehicle before you start.'
                : 'Count what you are handing back at the end of your shift.',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          Row(children: [_count('Full cylinders', _full), const SizedBox(width: 12), _count('Empty cylinders', _empty)]),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLength: 300,
            decoration: const InputDecoration(labelText: 'Note (optional)', border: OutlineInputBorder()),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: AppColors.primary),
            child: _saving
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Save stock check', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 24),
          const Text('Recent checks', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
          else if (_history.isEmpty)
            const Text('Nothing recorded yet.', style: TextStyle(color: AppColors.textSecondary))
          else
            ..._history.map((h) {
              final loaded = h['kind'] == 'load';
              final when = DateTime.tryParse('${h['created_at']}')?.toLocal();
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(loaded ? Icons.upload_rounded : Icons.download_rounded, color: AppColors.primary),
                title: Text('${loaded ? 'Loaded' : 'Returned'}: ${h['full_cylinders']} full, ${h['empty_cylinders']} empty'),
                subtitle: Text([
                  if (when != null)
                    '${when.day}/${when.month}/${when.year} ${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}',
                  if ((h['note'] ?? '').toString().isNotEmpty) h['note'].toString(),
                ].join('  -  ')),
              );
            }),
        ],
      ),
    );
  }
}
