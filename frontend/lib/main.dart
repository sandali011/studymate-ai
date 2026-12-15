import 'package:flutter/material.dart';

import 'screens/login_screen.dart';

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
      home: isLoggedIn
          ? Scaffold(
              appBar: AppBar(
                title: const Text('StudyMate AI'),
                actions: [
                  IconButton(
                    icon: Icon(isDark ? Icons.light_mode : Icons.dark_mode),
                    onPressed: () => setState(() => isDark = !isDark),
                  ),
                ],
              ),
              body: const Center(child: Text('Logged in! 🎉')),
            )
          : LoginScreen(
              onLoginSuccess: () => setState(() => isLoggedIn = true),
            ),
    );
  }
}
