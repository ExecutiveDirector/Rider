// lib/data/providers/parcel_provider.dart
//
// Parcel jobs for the signed-in rider: the offer on screen, the active jobs
// and the socket events that change them. Mirrors OrderNotifier on purpose.
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/api_service.dart';
import '../../core/services/socket_service.dart';
import '../models/parcel_job.dart';
import '../repositories/parcel_repository.dart';

final parcelRepositoryProvider = Provider((_) => ParcelRepository());

class ParcelState {
  final List<ParcelJob> active;
  final ParcelJob? incoming;
  final List<ParcelJob> queue;
  final bool isLoading;
  final String? error;

  const ParcelState({
    this.active = const [],
    this.incoming,
    this.queue = const [],
    this.isLoading = false,
    this.error,
  });

  ParcelState copyWith({
    List<ParcelJob>? active,
    ParcelJob? incoming,
    bool clearIncoming = false,
    List<ParcelJob>? queue,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) =>
      ParcelState(
        active: active ?? this.active,
        incoming: clearIncoming ? null : (incoming ?? this.incoming),
        queue: queue ?? this.queue,
        isLoading: isLoading ?? this.isLoading,
        error: clearError ? null : (error ?? this.error),
      );

  ParcelJob? byId(String id) {
    for (final p in active) {
      if (p.id == id) return p;
    }
    return null;
  }
}

class ParcelNotifier extends StateNotifier<ParcelState> {
  final ParcelRepository _repo;
  StreamSubscription? _newSub;
  StreamSubscription? _cancelSub;
  StreamSubscription? _updateSub;

  ParcelNotifier(this._repo) : super(const ParcelState()) {
    _listen();
  }

  void _listen() {
    _newSub = SocketService.instance.onNewParcel.listen((data) {
      final raw = data['parcel'] is Map ? Map<String, dynamic>.from(data['parcel'] as Map) : data;
      _offer(ParcelJob.fromJson(raw));
    });

    _cancelSub = SocketService.instance.onParcelCancelled.listen((id) {
      if (id.isEmpty || id == 'P') return;
      final showing = state.incoming?.id == id;
      state = state.copyWith(
        active: state.active.where((p) => p.id != id).toList(),
        queue: state.queue.where((p) => p.id != id).toList(),
        clearIncoming: showing,
      );
      if (showing) _advanceQueueSoon();
      // A cancelled job someone was already working on: refresh so the list is truthful.
    });

    _updateSub = SocketService.instance.onParcelUpdated.listen((data) {
      final id = (data['id'] ?? 'P${data['parcel_id'] ?? data['parcelId'] ?? ''}').toString();
      final st = data['status']?.toString();
      // The event is a light "something changed" ping: drop finished jobs, re-fetch the rest.
      if (st == 'delivered' || st == 'cancelled' || st == 'failed') {
        state = state.copyWith(active: state.active.where((p) => p.id != id).toList());
      } else {
        fetchActive();
      }
    });
  }

  // ── Offers ────────────────────────────────────────────────────────────────
  void _offer(ParcelJob offer) {
    if (offer.id.isEmpty || offer.id == 'P') return;
    if (offer.offerExpiresAt != null && offer.offerSecondsLeft == 0) return; // already lapsed
    if (state.incoming?.id == offer.id) return;
    if (state.queue.any((p) => p.id == offer.id)) return;
    if (state.active.any((p) => p.id == offer.id && !p.isOffer)) return;
    if (state.incoming == null) {
      state = state.copyWith(incoming: offer);
    } else {
      state = state.copyWith(queue: [...state.queue, offer]);
    }
  }

  void _resolveOffer(String id, {List<ParcelJob>? active, String? error}) {
    final showing = state.incoming?.id == id;
    state = state.copyWith(
      active: active,
      queue: state.queue.where((p) => p.id != id).toList(),
      clearIncoming: showing,
      error: error,
    );
    if (showing) _advanceQueueSoon();
  }

  void _advanceQueueSoon() {
    Future.delayed(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      if (state.incoming != null || state.queue.isEmpty) return;
      // Skip offers that lapsed while waiting in the queue.
      final live = state.queue.where((p) => p.offerSecondsLeft > 0 || p.offerExpiresAt == null).toList();
      if (live.isEmpty) {
        state = state.copyWith(queue: const []);
        return;
      }
      state = state.copyWith(incoming: live.first, queue: live.sublist(1));
    });
  }

  /// From an FCM push / notification tap (id looks like "P12").
  Future<void> showIncomingById(String id) async {
    if (state.incoming?.id == id || state.queue.any((p) => p.id == id)) return;
    try {
      _offer(await _repo.getById(id));
    } catch (_) {
      await fetchActive();
      final m = state.active.where((p) => p.id == id && p.isOffer);
      if (m.isNotEmpty) _offer(m.first);
    }
  }

  void dismissIncoming() {
    state = state.copyWith(clearIncoming: true);
    _advanceQueueSoon();
  }

  // ── Queries ───────────────────────────────────────────────────────────────
  Future<void> fetchActive() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final list = await _repo.getActive();
      // Offers are handled by the sheet, not the "active" list.
      state = state.copyWith(active: list.where((p) => !p.isOffer).toList(), isLoading: false);
      for (final p in list.where((p) => p.isOffer)) {
        _offer(p);
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, error: dioErrorMessage(e));
    }
  }

  // ── Mutations (each returns an error message, or null on success) ─────────
  Future<bool> accept(String id) async {
    try {
      final job = await _repo.accept(id);
      _resolveOffer(id, active: [job, ...state.active.where((p) => p.id != id)]);
      return true;
    } catch (e) {
      _resolveOffer(id, error: dioErrorMessage(e));
      return false;
    }
  }

  Future<void> decline(String id, {String? reason}) async {
    try {
      await _repo.decline(id, reason: reason);
    } catch (_) {
      // local cleanup below; the sweeper re-offers lapsed parcels anyway
    } finally {
      _resolveOffer(id);
    }
  }

  Future<String?> release(String id, String reason) async {
    try {
      await _repo.release(id, reason);
      state = state.copyWith(active: state.active.where((p) => p.id != id).toList());
      return null;
    } catch (e) {
      return dioErrorMessage(e);
    }
  }

  Future<String?> sendProgress(String id, String step) async {
    try {
      _replace(await _repo.progress(id, step));
      return null;
    } catch (e) {
      return dioErrorMessage(e);
    }
  }

  Future<String?> confirmPickup(String id, {double? cashCollected, double? itemCost, String? photoPath}) async {
    try {
      _replace(await _repo.pickup(id, cashCollected: cashCollected, itemCost: itemCost, photoPath: photoPath));
      return null;
    } catch (e) {
      return dioErrorMessage(e);
    }
  }

  Future<String?> deliver(String id,
      {required String code, double? cashCollected, String? note, double? lat, double? lng, String? photoPath}) async {
    try {
      await _repo.deliver(id, code: code, cashCollected: cashCollected, note: note, lat: lat, lng: lng, photoPath: photoPath);
      state = state.copyWith(active: state.active.where((p) => p.id != id).toList());
      return null;
    } catch (e) {
      return dioErrorMessage(e);
    }
  }

  Future<String?> fail(String id, {required String reasonCode, String? note}) async {
    try {
      await _repo.fail(id, reasonCode: reasonCode, note: note);
      state = state.copyWith(active: state.active.where((p) => p.id != id).toList());
      return null;
    } catch (e) {
      return dioErrorMessage(e);
    }
  }

  void _replace(ParcelJob updated) {
    state = state.copyWith(active: state.active.map((p) => p.id == updated.id ? updated : p).toList());
  }

  void reset() => state = const ParcelState();

  @override
  void dispose() {
    _newSub?.cancel();
    _cancelSub?.cancel();
    _updateSub?.cancel();
    super.dispose();
  }
}

final parcelProvider = StateNotifierProvider<ParcelNotifier, ParcelState>(
  (ref) => ParcelNotifier(ref.read(parcelRepositoryProvider)),
);
