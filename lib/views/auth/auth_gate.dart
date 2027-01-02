import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../viewmodels/auth_viewmodel.dart';
import '../../viewmodels/category_viewmodel.dart';
import '../../viewmodels/notification_viewmodel.dart';
import '../../viewmodels/split_viewmodel.dart';
import '../../viewmodels/transaction_viewmodel.dart';
import '../../views/home/home_page.dart';
import 'login_page.dart';
import 'update_password_page.dart';

/// Listens to auth state and routes to [LoginPage], [HomePage], or [UpdatePasswordPage].
///
/// Also resets domain ViewModels whenever the session transitions from signed-in
/// to signed-out to prevent cross-user in-memory data leakage.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  StreamSubscription<bool>? _authSubscription;
  bool? _isAuthenticated;

  @override
  void initState() {
    super.initState();
    final authVM = context.read<AuthViewModel>();
    _authSubscription = authVM.authStateChanges.listen((isAuthenticated) {
      if (!mounted) return;
      if (_isAuthenticated == true && !isAuthenticated) {
        context.read<NotificationViewModel>().reset();
        context.read<TransactionViewModel>().reset();
        context.read<CategoryViewModel>().reset();
        context.read<SplitViewModel>().reset();
      } else if (isAuthenticated && _isAuthenticated != true) {
        context.read<NotificationViewModel>().initializeForUser();
      }
      setState(() => _isAuthenticated = isAuthenticated);
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isInRecoveryMode = context.select<AuthViewModel, bool>(
      (vm) => vm.isInRecoveryMode,
    );

    if (isInRecoveryMode) {
      return const UpdatePasswordPage();
    }

    if (_isAuthenticated == null) {
      return const Scaffold(body: Center(child: LoadingIndicator()));
    }

    return _isAuthenticated! ? const HomePage() : const LoginPage();
  }
}
