import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_providers.dart';

final emailAuthControllerProvider =
    AsyncNotifierProvider<EmailAuthController, void>(EmailAuthController.new);

class EmailAuthController extends AsyncNotifier<void> {
  @override
  void build() {}

  Future<bool> _run(Future<void> Function() action) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(action);
    return !state.hasError;
  }

  Future<bool> signIn({required String email, required String password}) {
    return _run(
      () => ref
          .read(authRepositoryProvider)
          .signInWithEmail(email: email, password: password),
    );
  }

  Future<bool> register({required String email, required String password}) {
    return _run(
      () => ref
          .read(authRepositoryProvider)
          .registerWithEmail(email: email, password: password),
    );
  }

  Future<bool> sendPasswordReset(String email) {
    return _run(
      () => ref.read(authRepositoryProvider).sendPasswordResetEmail(email),
    );
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) {
    return _run(
      () => ref.read(authRepositoryProvider).changePassword(
            currentPassword: currentPassword,
            newPassword: newPassword,
          ),
    );
  }

  Future<bool> linkEmail({required String email, required String password}) {
    return _run(
      () => ref
          .read(authRepositoryProvider)
          .linkEmail(email: email, password: password),
    );
  }

  void clearError() {
    if (state.hasError) state = const AsyncValue.data(null);
  }
}
