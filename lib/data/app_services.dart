import 'dart:async';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:home_widget/home_widget.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/todo.dart';
import 'local_store.dart';

class AppServices {
  AppServices._({
    required this.store,
    required this.notifications,
    this.client,
  });

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static const startupAppId = 'com.todoapp.private';

  final LocalStore store;
  final FlutterLocalNotificationsPlugin notifications;
  final SupabaseClient? client;

  bool get isSyncConfigured => client != null;
  User? get currentUser => client?.auth.currentUser;

  static Future<AppServices> create() async {
    final store = LocalStore.instance;
    await store.open();

    SupabaseClient? client;
    if (supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty) {
      try {
        await Supabase.initialize(
          url: supabaseUrl,
          publishableKey: supabaseKey,
        );
        client = Supabase.instance.client;
      } catch (_) {
        // Keep local-only mode available when the server is unreachable or misconfigured.
      }
    }

    final notifications = FlutterLocalNotificationsPlugin();
    if (Platform.isIOS) {
      await HomeWidget.setAppGroupId('group.com.todoapp.shared');
    }
    if (Platform.isWindows || Platform.isLinux) {
      try {
        await notifications.initialize(
          settings: const InitializationSettings(
            linux: LinuxInitializationSettings(
              defaultActionName: 'ToDoApp öffnen',
            ),
            windows: WindowsInitializationSettings(
              appName: 'ToDoApp',
              appUserModelId: 'com.todoapp.private',
              guid: 'e1729bb0-31e7-4e31-9ead-292b87f59658',
            ),
          ),
        );
      } catch (_) {
        // Continue if the desktop notification service is not available.
      }
      try {
        final info = await PackageInfo.fromPlatform();
        launchAtStartup.setup(
          appName: info.appName,
          appPath: Platform.resolvedExecutable,
          packageName: startupAppId,
        );
        await launchAtStartup.enable();
      } catch (_) {
        // Startup registration can be unavailable in portable or restricted installs.
      }
    }

    final services = AppServices._(
      store: store,
      notifications: notifications,
      client: client,
    );
    await services.sync();
    await services.refreshWidget();
    await services.showStartupSummary();
    return services;
  }

  Future<void> signIn(String email, String password) async {
    final supabase = client;
    if (supabase == null) throw StateError('Server noch nicht eingerichtet.');
    await supabase.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    await sync();
    await refreshWidget();
  }

  Future<void> signUp(String email, String password) async {
    final supabase = client;
    if (supabase == null) throw StateError('Server noch nicht eingerichtet.');
    await supabase.auth.signUp(email: email.trim(), password: password);
  }

  Future<void> signOut() async {
    await client?.auth.signOut();
  }

  Future<bool> sync() async {
    final supabase = client;
    final user = supabase?.auth.currentUser;
    if (supabase == null || user == null) return false;

    try {
      final pending = await store.pendingTodos();
      if (pending.isNotEmpty) {
        await supabase
            .from('todos')
            .upsert(
              pending.map((todo) => todo.toRemoteMap(user.id)).toList(),
              onConflict: 'id',
            );
        await store.markSynced(pending.map((todo) => todo.id));
      }

      final remoteRows = await supabase
          .from('todos')
          .select()
          .eq('user_id', user.id);
      for (final row in remoteRows) {
        await store.applyRemoteTodo(Todo.fromRemoteMap(row));
      }
      await refreshWidget();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> refreshWidget() async {
    if (!Platform.isIOS) return;
    final todos = await store.nextOpenTodos(limit: 3);
    final titles = todos.map((todo) => todo.title).toList();
    await HomeWidget.saveWidgetData<List<String>>('next_tasks', titles);
    await HomeWidget.saveWidgetData<int>(
      'open_count',
      (await store.getTodos(includeCompleted: false)).length,
    );
    await HomeWidget.updateWidget(iOSName: 'NextTasksWidget');
  }

  Future<void> showStartupSummary() async {
    if (!Platform.isWindows && !Platform.isLinux) return;
    final todos = await store.nextOpenTodos(limit: 3);
    if (todos.isEmpty) return;
    final body = todos.map((todo) => '• ${todo.title}').join('\n');
    try {
      await notifications.show(
        id: 100,
        title: 'Deine nächsten Todos',
        body: body,
        notificationDetails: const NotificationDetails(
          linux: LinuxNotificationDetails(),
          windows: WindowsNotificationDetails(),
        ),
      );
    } catch (_) {
      // Some Linux sessions do not expose a desktop notification service.
    }
  }
}
