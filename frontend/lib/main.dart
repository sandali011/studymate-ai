import 'package:flutter/material.dart';
import 'services/api_service.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';

void main() {
  runApp(const StudyMateApp());
}

class StudyMateApp extends StatefulWidget {
  const StudyMateApp({super.key});

  @override
  State<StudyMateApp> createState() => _StudyMateAppState();
}

class _StudyMateAppState extends State<StudyMateApp> {
  bool isDark = false;
  bool isLoggedIn = false;
  bool checkingAuth = true;

  @override
  void initState() {
    super.initState();
    _checkLogin();
  }

  Future<void> _checkLogin() async {
    final token = await ApiService.getToken();
    if (!mounted) return;
    setState(() {
      isLoggedIn = token != null;
      checkingAuth = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'StudyMate AI',
      debugShowCheckedModeBanner: false,
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      home: checkingAuth
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : isLoggedIn
              ? HomeScreen(
                  isDark: isDark,
                  onToggleTheme: () => setState(() => isDark = !isDark),
                  onLogout: () => setState(() => isLoggedIn = false),
                )
              : LoginScreen(
                  isDark: isDark,
                  onToggleTheme: () => setState(() => isDark = !isDark),
                  onLoginSuccess: () => setState(() => isLoggedIn = true),
                ),
    );
  }
}
