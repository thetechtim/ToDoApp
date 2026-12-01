import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../models/todo.dart';

class LocalStore {
  LocalStore._();

  static final LocalStore instance = LocalStore._();
  static const _uuid = Uuid();
  Database? _database;

  Future<void> open() async {
    if (_database != null) return;
    databaseFactory = sqfliteDatabaseFactoryFfi;
    final directory = await getApplicationSupportDirectory();
    _database = await openDatabase(
      p.join(directory.path, 'todos.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE todos (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            due_at TEXT,
            priority INTEGER NOT NULL DEFAULT 1,
            category TEXT,
            recurrence TEXT,
            completed INTEGER NOT NULL DEFAULT 0,
            deleted_at TEXT,
            updated_at TEXT NOT NULL,
            sync_status INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute(
          'CREATE INDEX todos_open_due ON todos(completed, due_at)',
        );
      },
    );
  }

  Database get _db => _database!;

  Future<List<Todo>> getTodos({bool includeCompleted = true}) async {
    final where = includeCompleted
        ? 'deleted_at IS NULL'
        : 'deleted_at IS NULL AND completed = 0';
    final rows = await _db.query(
      'todos',
      where: where,
      orderBy: 'completed ASC, CASE WHEN due_at IS NULL THEN 1 ELSE 0 END, due_at ASC, priority DESC, updated_at DESC',
    );
    return rows.map(Todo.fromLocalMap).toList();
  }

  Future<List<Todo>> nextOpenTodos({int limit = 3}) async {
    final rows = await _db.query(
      'todos',
      where: 'deleted_at IS NULL AND completed = 0',
      orderBy: 'CASE WHEN due_at IS NULL THEN 1 ELSE 0 END, due_at ASC, priority DESC, updated_at DESC',
      limit: limit,
    );
    return rows.map(Todo.fromLocalMap).toList();
  }

  Future<List<Todo>> pendingTodos() async {
    final rows = await _db.query('todos', where: 'sync_status = 1');
    return rows.map(Todo.fromLocalMap).toList();
  }

  Future<Todo> saveTodo({
    required String title,
    DateTime? dueAt,
    required TodoPriority priority,
    String? category,
    Recurrence? recurrence,
    String? id,
    bool completed = false,
  }) async {
    final now = DateTime.now();
    final todo = Todo(
      id: id ?? _uuid.v4(),
      title: title.trim(),
      dueAt: dueAt,
      priority: priority,
      category: _clean(category),
      recurrence: recurrence,
      completed: completed,
      updatedAt: now,
    );
    await _db.insert(
      'todos',
      todo.toLocalMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return todo;
  }

  Future<void> setCompleted(Todo todo, bool completed) async {
    final now = DateTime.now();
    await _db.update(
      'todos',
      {
        'completed': completed ? 1 : 0,
        'updated_at': now.toUtc().toIso8601String(),
        'sync_status': 1,
      },
      where: 'id = ?',
      whereArgs: [todo.id],
    );
    if (completed && todo.recurrence != null) {
      final today = DateTime(now.year, now.month, now.day);
      final previousDue = todo.dueAt ?? today;
      final recurrenceBase = previousDue.isBefore(today) ? today : previousDue;
      final nextDue = _nextDue(recurrenceBase, todo.recurrence!);
      final next = Todo(
        id: _uuid.v4(),
        title: todo.title,
        dueAt: nextDue,
        priority: todo.priority,
        category: todo.category,
        recurrence: todo.recurrence,
        completed: false,
        updatedAt: now,
      );
      await _db.insert('todos', next.toLocalMap());
    }
  }

  Future<void> deleteTodo(Todo todo) async {
    final now = DateTime.now();
    await _db.update(
      'todos',
      {
        'deleted_at': now.toUtc().toIso8601String(),
        'updated_at': now.toUtc().toIso8601String(),
        'sync_status': 1,
      },
      where: 'id = ?',
      whereArgs: [todo.id],
    );
  }

  Future<void> markSynced(Iterable<String> ids) async {
    for (final id in ids) {
      await _db.update(
        'todos',
        {'sync_status': 0},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  }

  Future<void> applyRemoteTodo(Todo remote) async {
    final localRows = await _db.query(
      'todos',
      where: 'id = ?',
      whereArgs: [remote.id],
      limit: 1,
    );
    if (localRows.isNotEmpty) {
      final local = Todo.fromLocalMap(localRows.first);
      final pending = (localRows.first['sync_status'] as int?) == 1;
      if (pending && local.updatedAt.isAfter(remote.updatedAt)) return;
      if (local.updatedAt.isAfter(remote.updatedAt)) return;
    }
    await _db.insert(
      'todos',
      remote.toLocalMap(pending: false),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }

  static String? _clean(String? value) {
    final cleaned = value?.trim();
    return cleaned == null || cleaned.isEmpty ? null : cleaned;
  }

  static DateTime _nextDue(DateTime due, Recurrence recurrence) =>
      switch (recurrence) {
        Recurrence.daily => due.add(const Duration(days: 1)),
        Recurrence.weekly => due.add(const Duration(days: 7)),
        Recurrence.monthly => _sameDayNextMonth(due),
      };

  static DateTime _sameDayNextMonth(DateTime due) {
    final firstOfNextMonth = DateTime(
      due.year,
      due.month + 1,
      1,
      due.hour,
      due.minute,
    );
    final lastDay = DateTime(
      firstOfNextMonth.year,
      firstOfNextMonth.month + 1,
      0,
    ).day;
    return DateTime(
      firstOfNextMonth.year,
      firstOfNextMonth.month,
      due.day.clamp(1, lastDay),
      due.hour,
      due.minute,
    );
  }
}
