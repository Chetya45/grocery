import 'package:flutter/material.dart';

import 'screens/auth/login_screen.dart';
import 'screens/shell/app_shell.dart';
import 'services/auth_service.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const GeneralStoreApp());
}

class GeneralStoreApp extends StatelessWidget {
  const GeneralStoreApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'General Store Software',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const _AuthGate(),
    );
  }
}

class _AuthGate extends StatefulWidget {
  const _AuthGate();

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  late Future<void> _initFuture;
  String? _loggedInUser;

  @override
  void initState() {
    super.initState();
    _initFuture = AuthService.instance.ensureDefaultUser();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _initFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Text('Startup failed: ${snapshot.error}'),
            ),
          );
        }

        if (_loggedInUser == null) {
          return LoginScreen(
            onLoginSuccess: (user) => setState(() => _loggedInUser = user),
          );
        }

        return AppShell(
          currentUser: _loggedInUser!,
          onLogout: () => setState(() => _loggedInUser = null),
        );
      },
    );
  }
}
