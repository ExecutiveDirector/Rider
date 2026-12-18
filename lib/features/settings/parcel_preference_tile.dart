// lib/features/settings/parcel_preference_tile.dart
//
// "Accept parcel deliveries" switch. Saved on the server, so dispatch skips riders who turn it off.
import 'package:flutter/material.dart';
import '../../core/services/api_service.dart';

class ParcelPreferenceTile extends StatefulWidget {
  const ParcelPreferenceTile({super.key});

  @override
  State<ParcelPreferenceTile> createState() => _ParcelPreferenceTileState();
}

class _ParcelPreferenceTileState extends State<ParcelPreferenceTile> {
  static const _path = '/riders/me/preferences';
  bool _value = true;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ApiService.instance.get(_path);
      final d = res.data is Map ? res.data['data'] : null;
      if (d is Map && mounted) setState(() => _value = d['accepts_parcels'] != false);
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _set(bool v) async {
    final before = _value;
    setState(() {
      _value = v;
      _busy = true;
    });
    try {
      await ApiService.instance.put(_path, data: {'accepts_parcels': v});
    } catch (_) {
      if (mounted) {
        setState(() => _value = before);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save. Try again.')));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
        secondary: const Icon(Icons.local_shipping_outlined),
        title: const Text('Accept parcel deliveries'),
        subtitle: const Text('Turn off to only receive gas orders'),
        value: _value,
        onChanged: _busy ? null : _set,
      );
}
