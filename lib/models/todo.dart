enum Recurrence { daily, weekly, monthly }

enum TodoPriority { low, normal, high }

class Todo {
  const Todo({
    required this.id,
    required this.title,
    required this.priority,
    required this.completed,
    required this.updatedAt,
    this.dueAt,
    this.category,
    this.recurrence,
    this.deletedAt,
  });

  final String id;
  final String title;
  final DateTime? dueAt;
  final TodoPriority priority;
  final String? category;
  final Recurrence? recurrence;
  final bool completed;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  Todo copyWith({
    String? title,
    DateTime? dueAt,
    bool clearDueAt = false,
    TodoPriority? priority,
    String? category,
    bool clearCategory = false,
    Recurrence? recurrence,
    bool clearRecurrence = false,
    bool? completed,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) => Todo(
    id: id,
    title: title ?? this.title,
    dueAt: clearDueAt ? null : (dueAt ?? this.dueAt),
    priority: priority ?? this.priority,
    category: clearCategory ? null : (category ?? this.category),
    recurrence: clearRecurrence ? null : (recurrence ?? this.recurrence),
    completed: completed ?? this.completed,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt ?? this.deletedAt,
  );

  Map<String, Object?> toLocalMap({bool pending = true}) => {
    'id': id,
    'title': title,
    'due_at': dueAt?.toUtc().toIso8601String(),
    'priority': priority.index,
    'category': category,
    'recurrence': recurrence?.name,
    'completed': completed ? 1 : 0,
    'deleted_at': deletedAt?.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'sync_status': pending ? 1 : 0,
  };

  factory Todo.fromLocalMap(Map<String, Object?> map) => Todo(
    id: map['id']! as String,
    title: map['title']! as String,
    dueAt: _date(map['due_at']),
    priority: TodoPriority.values[(map['priority'] as int?) ?? 1],
    category: map['category'] as String?,
    recurrence: _recurrence(map['recurrence']),
    completed: (map['completed'] as int? ?? 0) == 1,
    deletedAt: _date(map['deleted_at']),
    updatedAt:
        _date(map['updated_at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
  );

  factory Todo.fromRemoteMap(Map<String, dynamic> map) => Todo(
    id: map['id'] as String,
    title: map['title'] as String,
    dueAt: _date(map['due_at']),
    priority: TodoPriority.values[(map['priority'] as num?)?.toInt() ?? 1],
    category: map['category'] as String?,
    recurrence: _recurrence(map['recurrence']),
    completed: map['completed'] as bool? ?? false,
    deletedAt: _date(map['deleted_at']),
    updatedAt:
        _date(map['updated_at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
  );

  Map<String, Object?> toRemoteMap(String userId) => {
    'id': id,
    'user_id': userId,
    'title': title,
    'due_at': dueAt?.toUtc().toIso8601String(),
    'priority': priority.index,
    'category': category,
    'recurrence': recurrence?.name,
    'completed': completed,
    'deleted_at': deletedAt?.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
  };

  static DateTime? _date(Object? value) =>
      value == null ? null : DateTime.tryParse(value.toString())?.toLocal();

  static Recurrence? _recurrence(Object? value) {
    for (final item in Recurrence.values) {
      if (item.name == value) return item;
    }
    return null;
  }
}
