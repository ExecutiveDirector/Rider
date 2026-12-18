// lib/data/providers/auth_provider.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/driver_model.dart';
import '../repositories/auth_repository.dart';
import '../../core/services/api_service.dart';
import '../../core/services/location_service.dart';
import '../../core/services/storage_service.dart';
import 'presence_provider.dart';

final authRepositoryProvider = Provider((_) => AuthRepository());

class AuthState {
  final DriverModel? driver;
  final bool isLoading;
  final String? error;

  const AuthState({this.driver, this.isLoading = false, this.error});

  bool get isAuthenticated => driver != null;

  AuthState copyWith({
    DriverModel? driver,
    bool? isLoading,
    String? error,
  }) {
    return AuthState(
      driver: driver ?? this.driver,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  final AuthRepository _repo;

  AuthNotifier(this._repo) : super(const AuthState());

  Future<void> login(String identifier, String password) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final driver =
          await _repo.login(identifier: identifier, password: password);
      state = AuthState(driver: driver);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: dioErrorMessage(e));
    }
  }

  Future<void> logout() async {
    // Stop streaming this rider's location before the session goes away.
    LocationService.instance.stopTracking();
    // Logging out must never depend on the network: a sleeping or slow server used to freeze this
    // screen for up to a minute. Each server call gets a few seconds, then we clear the session anyway.
    try {
      await PresenceService.push('offline').timeout(const Duration(seconds: 3)); // needs the token
    } catch (_) {}
    try {
      await _repo.logout().timeout(const Duration(seconds: 5));
    } catch (_) {}
    await StorageService.instance.clearAll(); // no-op if the repo already cleared it
    state = const AuthState();
  }

  /// Fetches the rider profile from the API and updates state.
  /// Called on home screen mount and pull-to-refresh.
  Future<void> loadProfile() async {
    state = state.copyWith(isLoading: true);
    try {
      final driver = await _repo.restoreSession();
      if (driver != null) {
        state = AuthState(
            driver: driver.copyWith(isOnline: state.driver?.isOnline ?? false));
      } else {
        state = state.copyWith(isLoading: false);
      }
    } catch (_) {
      state = state.copyWith(isLoading: false);
    }
  }

  void setDriver(DriverModel driver) {
    state = AuthState(driver: driver);
  }

  void toggleOnlineStatus() {
    if (state.driver == null) return;
    state = state.copyWith(
      driver: state.driver!.copyWith(isOnline: !state.driver!.isOnline),
    );
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>(
  (ref) => AuthNotifier(ref.read(authRepositoryProvider)),
);
