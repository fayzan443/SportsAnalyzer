import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/config.dart';
import 'core/router.dart';
import 'core/theme.dart';
import 'providers/auth_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ApiConfig.init();
  final authProvider = AuthProvider();
  runApp(EkkoUApp(authProvider: authProvider));
}

class EkkoUApp extends StatelessWidget {
  const EkkoUApp({super.key, required this.authProvider});
  final AuthProvider authProvider;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: authProvider..init(),
      child: MaterialApp.router(
        title: 'EkkoU',
        theme: AppTheme.dark,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.dark,
        routerConfig: createAppRouter(authProvider),
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}
