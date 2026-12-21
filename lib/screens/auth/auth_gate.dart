import 'package:flutter_marketplace_template/screens/koteka_legal_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_marketplace_template/main.dart';
import 'package:flutter_marketplace_template/screens/auth/welcome_screen.dart';
import 'package:flutter_marketplace_template/screens/main/navigation_screen.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = supabase.auth.currentSession;

        // First launch - wait for data
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator.adaptive()),
          );
        }

        // If there's a session -> HomePage, if not -> LoginPage
        if (session != null) {
          return KotekaTermsGate(key: ValueKey(session.user.id), child: const NavigationScreen());
        } else {
          return WelcomeScreen(); // e.g. login / registration screen
        }
      },
    );
  }
}

