import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'data/app_services.dart';
import 'ui/todo_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final services = await AppServices.create();
  runApp(TodoApp(services: services));
}

class TodoApp extends StatelessWidget {
  const TodoApp({required this.services, super.key});

  final AppServices services;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ToDoApp',
    debugShowCheckedModeBanner: false,
    locale: const Locale('de'),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('de')],
    theme: ThemeData(
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFF526D82),
      scaffoldBackgroundColor: const Color(0xFFF6F7F9),
      cardTheme: const CardThemeData(
        elevation: 0,
        color: Colors.white,
        margin: EdgeInsets.zero,
      ),
    ),
    home: TodoPage(services: services),
  );
}
