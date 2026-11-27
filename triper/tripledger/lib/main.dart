import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:tripapp/AppColors.dart';

import 'api/api.dart';
import 'firebase_options.dart';
import 'auth_gate.dart';
import 'splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool _isReady = false;
  bool _isInitializing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    if (_isInitializing) return;

    setState(() {
      _isInitializing = true;
      _error = null;
    });

    try {
      // Firebase 초기화
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }

      // 소셜 로그인 초기화
      await AuthApi.initSocial();

      // 환율 데이터 로딩
      await RateApi.load();

      if (!mounted) return;

      setState(() {
        _isReady = true;
      });
    } catch (e) {
      debugPrint('앱 초기화 실패: $e');

      if (!mounted) return;

      setState(() {
        _error = '앱을 시작하지 못했습니다.\n잠시 후 다시 시도해주세요.';
      });
    } finally {
      _isInitializing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Triper',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Pretendard',
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
      ),
      home: _isReady
          ? const AuthGate()
          : _error != null
          ? Scaffold(
              backgroundColor: AppColors.bg,
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: _initialize,
                      child: const Text('다시 시도'),
                    ),
                  ],
                ),
              ),
            )
          : const SplashScreen(),
    );
  }
}
