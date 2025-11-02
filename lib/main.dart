import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'firebase_options.dart';
import "pages/login_page.dart";
import 'pages/contacts_page.dart';
import 'pages/chat_list_page.dart';
import 'pages/profile_setup_page.dart';
import 'server/api_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const SecureChatApp());
}

class SecureChatApp extends StatelessWidget {
  const SecureChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OrbitChat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: const Color(0xFF6B46C1),
        scaffoldBackgroundColor: const Color(0xFFF5F5F5),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6B46C1)).copyWith(
          secondary: const Color(0xFF8B5CF6),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF6B46C1),
          elevation: 0,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 24,
          ),
          iconTheme: IconThemeData(color: Colors.white),
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: Color(0xFF6B46C1),
        ),
        textTheme: const TextTheme(
          bodyLarge: TextStyle(color: Color(0xFF1F2937)),
          bodyMedium: TextStyle(color: Color(0xFF374151)),
        ),
      ),
      routes: {
        '/contacts': (context) => const ContactsPage(),
        '/login': (context) => const LoginPage(),
        '/chatlist': (context) => const ChatListPage(),
      },
      home: const _StartupGate(),
    );
  }
}

class _StartupGate extends StatefulWidget {
  const _StartupGate();
  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    // Firebase Auth automatically persists the user session
    // This will return the logged-in user even after app restart/uninstall
    final user = FirebaseAuth.instance.currentUser;
    
    if (user == null) {
      // No user logged in, show login page
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      );
      return;
    }
    
    // User is logged in - restore backend session
    try {
      await ApiService.restoreSessionIfPossible();
      // If restore failed, try to create new session
      if (!mounted) return;
      try {
        await ApiService.createSessionFromFirebase();
      } catch (e) {
        // Backend session creation failed, but Firebase auth is still valid
        // User will stay logged in, backend will re-authenticate on next API call
        print('Backend session creation failed: $e');
      }
    } catch (e) {
      print('Session restore error: $e');
    }

    // Navigate based on registration status
    if (!mounted) return;
    final phone = user.phoneNumber ?? '';
    
    try {
      final isRegistered = phone.isNotEmpty ? await ApiService.isUserRegistered(phone) : false;
      if (!mounted) return;
      
      if (isRegistered) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const ChatListPage()),
        );
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => ProfileSetupPage(phoneNumber: phone)),
        );
      }
    } catch (e) {
      // If registration check fails, assume not registered and go to profile setup
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => ProfileSetupPage(phoneNumber: phone)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFF6B46C1),
              const Color(0xFF8B5CF6),
              const Color(0xFF7C3AED),
            ],
          ),
        ),
        child: const Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
          ),
        ),
      ),
    );
  }
}