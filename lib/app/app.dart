import 'package:material_ui/material_ui.dart';

import '../presentation/library/library_page.dart';
import 'app_dependencies.dart';

class EndingArchiveApp extends StatelessWidget {
  const EndingArchiveApp({super.key, required this.dependencies});

  final AppDependencies dependencies;

  static const Color _seed = Color(0xFF6B4F3A);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ending Archive',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      home: LibraryPage(dependencies: dependencies),
    );
  }

  static ThemeData _buildTheme(Brightness brightness) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: _seed,
        brightness: brightness,
      ),
      appBarTheme: const AppBarTheme(centerTitle: false),
    );
  }
}
