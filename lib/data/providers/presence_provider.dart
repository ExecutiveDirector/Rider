// lib/data/providers/presence_provider.dart
//
// Tells the backend whether the rider can receive offers. Until now the Online/Offline switch only
// changed local state, so the backend kept the default "offline" and dispatch could not see the rider.
//   available -> receives offers     on_break -> paused, still signed in     offline -> no offers
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';

/// True while the rider has paused offers with "Take a break".
final onBreakProvider = StateProvider<bool>((_) => false);

class PresenceService {
  PresenceService._();

  /// Best effort: a failed call must never block the rider from going online or offline.
  static Future<void> push(String status) async {
    try {
      await ApiService.instance.put(ApiConstants.riderStatus, data: {'status': status});
    } catch (_) {}
  }
}
