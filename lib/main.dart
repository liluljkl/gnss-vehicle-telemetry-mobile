import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/connection_screen.dart';
import 'screens/speed_display_screen.dart';
import 'services/ble_service.dart';
import 'services/run_log_service.dart';
import 'widgets/speed_display/speed_display_visual_theme.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<BleService>(
          create: (_) => BleService(),
        ),
        ChangeNotifierProxyProvider<BleService, RunLogService>(
          lazy: false,
          create: (_) => RunLogService(),
          update: (_, bleService, runLogService) {
            final service = runLogService ?? RunLogService();
            unawaited(service.attach(bleService));
            return service;
          },
        ),
      ],
      child: MaterialApp(
        title: 'GNSS Speed Tracker',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.blue,
            brightness: Brightness.dark,
          ),
          extensions: const [SpeedDisplayVisualTheme()],
          textTheme: const TextTheme(
            displayLarge: TextStyle(fontSize: 72, fontWeight: FontWeight.bold),
            displayMedium: TextStyle(fontSize: 48, fontWeight: FontWeight.w600),
            headlineMedium: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        home: const HomeScreen(),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    return Consumer<BleService>(
      builder: (context, bleService, child) {
        return bleService.connectionStatus == ConnectionStatus.connected ||
                bleService.connectionStatus == ConnectionStatus.reconnecting
            ? const SpeedDisplayScreen()
            : const ConnectionScreen();
      },
    );
  }
}
