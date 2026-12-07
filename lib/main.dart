import 'package:flutter/material.dart';

import 'app_state.dart';
import 'screens/library_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppState.I.init();
  runApp(const LeitorApp());
}

class LeitorApp extends StatelessWidget {
  const LeitorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) => MaterialApp(
        title: 'Re:Novel',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(AppState.I.palette),
        home: const LibraryScreen(),
      ),
    );
  }
}
