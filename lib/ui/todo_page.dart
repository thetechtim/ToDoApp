import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/app_services.dart';
import '../models/todo.dart';

class TodoPage extends StatefulWidget {
  const TodoPage({required this.services, super.key});

  final AppServices services;

  @override
  State<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends State<TodoPage> with WidgetsBindingObserver {
  List<Todo> _todos = const [];
  bool _includeCompleted = false;
  bool _syncing = false;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reload();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _syncAndReload(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _syncAndReload();
  }

  Future<void> _reload() async {
    final todos = await widget.services.store.getTodos(
      includeCompleted: _includeCompleted,
    );
    if (mounted) setState(() => _todos = todos);
  }

  Future<void> _syncAndReload() async {
    if (_syncing) return;
    _syncing = true;
    await widget.services.sync();
    await widget.services.refreshWidget();
    await _reload();
    _syncing = false;
  }

  Future<void> _createTodo([Todo? existing]) async {
    final result = await showDialog<_TodoDraft>(
      context: context,
      builder: (context) => _TodoEditor(todo: existing),
    );
    if (result == null || result.title.trim().isEmpty) return;
    await widget.services.store.saveTodo(
      title: result.title,
      dueAt: result.dueAt,
      priority: result.priority,
      category: result.category,
      recurrence: result.recurrence,
      id: existing?.id,
      completed: existing?.completed ?? false,
    );
    await _syncAndReload();
  }

  Future<void> _toggle(Todo todo, bool? value) async {
    await widget.services.store.setCompleted(todo, value ?? false);
    await _syncAndReload();
  }

  Future<void> _delete(Todo todo) async {
    await widget.services.store.deleteTodo(todo);
    await _syncAndReload();
  }

  Future<void> _showAccount() async {
    await showDialog<void>(
      context: context,
      builder: (context) => _AccountDialog(services: widget.services),
    );
    await _syncAndReload();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final openCount = _todos.where((todo) => !todo.completed).length;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 20, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Deine Todos',
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '$openCount offen',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: Colors.black54),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Synchronisieren',
                        onPressed: _syncAndReload,
                        icon: _syncing
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.sync_rounded),
                      ),
                      IconButton(
                        tooltip: 'Konto und Server',
                        onPressed: _showAccount,
                        icon: const Icon(Icons.cloud_outlined),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: Row(
                    children: [
                      _SyncBadge(services: widget.services),
                      const Spacer(),
                      FilterChip(
                        selected: _includeCompleted,
                        label: const Text('Erledigte zeigen'),
                        onSelected: (value) {
                          setState(() => _includeCompleted = value);
                          _reload();
                        },
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _todos.isEmpty
                      ? _EmptyState(onAdd: _createTodo)
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 100),
                          itemCount: _todos.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) => _TodoCard(
                            todo: _todos[index],
                            onChanged: (value) => _toggle(_todos[index], value),
                            onEdit: () => _createTodo(_todos[index]),
                            onDelete: () => _delete(_todos[index]),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createTodo,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Todo hinzufügen'),
      ),
    );
  }
}

class _SyncBadge extends StatelessWidget {
  const _SyncBadge({required this.services});
  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final user = services.currentUser;
    final configured = services.isSyncConfigured;
    final label = !configured
        ? 'Lokal gespeichert'
        : user == null
        ? 'Anmeldung nötig'
        : 'Verbunden: ${user.email ?? 'Konto'}';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          configured && user != null
              ? Icons.cloud_done_outlined
              : Icons.phone_iphone_rounded,
          size: 16,
          color: Colors.black54,
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Colors.black54),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.task_alt_rounded,
            size: 54,
            color: Theme.of(context).colorScheme.primary.withValues(alpha: .55),
          ),
          const SizedBox(height: 16),
          Text(
            'Alles im Blick.',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'Lege dein erstes Todo an und starte entspannt.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: const Text('Todo erstellen'),
          ),
        ],
      ),
    ),
  );
}

class _TodoCard extends StatelessWidget {
  const _TodoCard({
    required this.todo,
    required this.onChanged,
    required this.onEdit,
    required this.onDelete,
  });
  final Todo todo;
  final ValueChanged<bool?> onChanged;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final dueText = todo.dueAt == null ? null : _formatDate(todo.dueAt!);
    final priorityColor = switch (todo.priority) {
      TodoPriority.low => Colors.blueGrey,
      TodoPriority.normal => Colors.teal,
      TodoPriority.high => Colors.deepOrange,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Checkbox(value: todo.completed, onChanged: onChanged),
            Expanded(
              child: InkWell(
                onTap: onEdit,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        todo.title,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              decoration: todo.completed
                                  ? TextDecoration.lineThrough
                                  : null,
                              color: todo.completed ? Colors.black45 : null,
                            ),
                      ),
                      if (dueText != null ||
                          todo.category != null ||
                          todo.recurrence != null) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            if (dueText != null)
                              _Meta(
                                icon: Icons.calendar_today_rounded,
                                label: dueText,
                              ),
                            if (todo.category != null)
                              _Meta(
                                icon: Icons.sell_outlined,
                                label: todo.category!,
                              ),
                            if (todo.recurrence != null)
                              _Meta(
                                icon: Icons.repeat_rounded,
                                label: _recurrenceLabel(todo.recurrence!),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Priorität: ${_priorityLabel(todo.priority)}',
              child: Icon(Icons.flag_rounded, color: priorityColor, size: 19),
            ),
            PopupMenuButton<String>(
              tooltip: 'Weitere Aktionen',
              onSelected: (action) => action == 'edit' ? onEdit() : onDelete(),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Bearbeiten')),
                PopupMenuItem(value: 'delete', child: Text('Löschen')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 13, color: Colors.black45),
      const SizedBox(width: 4),
      Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: Colors.black54),
      ),
    ],
  );
}

class _TodoDraft {
  const _TodoDraft({
    required this.title,
    required this.priority,
    this.dueAt,
    this.category,
    this.recurrence,
  });
  final String title;
  final DateTime? dueAt;
  final TodoPriority priority;
  final String? category;
  final Recurrence? recurrence;
}

class _TodoEditor extends StatefulWidget {
  const _TodoEditor({this.todo});
  final Todo? todo;

  @override
  State<_TodoEditor> createState() => _TodoEditorState();
}

class _TodoEditorState extends State<_TodoEditor> {
  late final TextEditingController _title;
  late final TextEditingController _category;
  late TodoPriority _priority;
  late Recurrence? _recurrence;
  DateTime? _dueAt;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.todo?.title ?? '');
    _category = TextEditingController(text: widget.todo?.category ?? '');
    _priority = widget.todo?.priority ?? TodoPriority.normal;
    _recurrence = widget.todo?.recurrence;
    _dueAt = widget.todo?.dueAt;
  }

  @override
  void dispose() {
    _title.dispose();
    _category.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.todo == null ? 'Neues Todo' : 'Todo bearbeiten'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Aufgabe',
                hintText: 'Was möchtest du erledigen?',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _category,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: 'Kategorie',
                hintText: 'Zum Beispiel Arbeit',
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<TodoPriority>(
              initialValue: _priority,
              decoration: const InputDecoration(labelText: 'Priorität'),
              items: TodoPriority.values
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(_priorityLabel(value)),
                    ),
                  )
                  .toList(),
              onChanged: (value) =>
                  setState(() => _priority = value ?? TodoPriority.normal),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<Recurrence?>(
              initialValue: _recurrence,
              decoration: const InputDecoration(labelText: 'Wiederholung'),
              items: [
                const DropdownMenuItem<Recurrence?>(
                  value: null,
                  child: Text('Keine'),
                ),
                ...Recurrence.values.map(
                  (value) => DropdownMenuItem<Recurrence?>(
                    value: value,
                    child: Text(_recurrenceLabel(value)),
                  ),
                ),
              ],
              onChanged: (value) => setState(() => _recurrence = value),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _dueAt == null
                        ? 'Kein Fälligkeitsdatum'
                        : 'Fällig am ${_formatDate(_dueAt!)}',
                  ),
                ),
                TextButton(
                  onPressed: _pickDate,
                  child: const Text('Datum wählen'),
                ),
                if (_dueAt != null)
                  IconButton(
                    tooltip: 'Datum entfernen',
                    onPressed: () => setState(() => _dueAt = null),
                    icon: const Icon(Icons.close, size: 18),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Abbrechen'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(
          context,
          _TodoDraft(
            title: _title.text,
            dueAt: _dueAt,
            priority: _priority,
            category: _category.text,
            recurrence: _recurrence,
          ),
        ),
        child: const Text('Speichern'),
      ),
    ],
  );

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueAt ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 20),
      locale: const Locale('de'),
    );
    if (picked != null) setState(() => _dueAt = picked);
  }
}

class _AccountDialog extends StatefulWidget {
  const _AccountDialog({required this.services});
  final AppServices services;

  @override
  State<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<_AccountDialog> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.services.currentUser;
    return AlertDialog(
      title: const Text('Synchronisierung'),
      content: SizedBox(
        width: 420,
        child: user != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Angemeldet als ${user.email ?? 'Konto'}'),
                  const SizedBox(height: 8),
                  const Text(
                    'Deine Todos werden mit deinem privaten Supabase-Server abgeglichen.',
                  ),
                  if (_error != null)
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
              )
            : !widget.services.isSyncConfigured
            ? const Text(
                'Die App läuft lokal. Für geräteübergreifende Synchronisierung muss SUPABASE_URL und SUPABASE_PUBLISHABLE_KEY beim Start gesetzt werden. Der Server muss über dein VPN erreichbar sein.',
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'E-Mail'),
                  ),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Passwort'),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                ],
              ),
      ),
      actions: user != null
          ? [
              TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('Schließen'),
              ),
              FilledButton.tonal(
                onPressed: _busy ? null : _signOut,
                child: const Text('Abmelden'),
              ),
            ]
          : !widget.services.isSyncConfigured
          ? [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Schließen'),
              ),
            ]
          : [
              TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('Abbrechen'),
              ),
              TextButton(
                onPressed: _busy ? null : _signUp,
                child: const Text('Konto anlegen'),
              ),
              FilledButton(
                onPressed: _busy ? null : _signIn,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Anmelden'),
              ),
            ],
    );
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.services.signIn(_email.text, _password.text);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      setState(() => _error = 'Anmeldung fehlgeschlagen: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signUp() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.services.signUp(_email.text, _password.text);
      setState(
        () => _error = 'Konto angelegt. Prüfe deine E-Mail, falls die Bestätigung aktiviert ist.',
      );
    } catch (error) {
      setState(() => _error = 'Konto konnte nicht angelegt werden: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    await widget.services.signOut();
    if (mounted) Navigator.pop(context);
  }
}

String _priorityLabel(TodoPriority priority) => switch (priority) {
  TodoPriority.low => 'Niedrig',
  TodoPriority.normal => 'Normal',
  TodoPriority.high => 'Hoch',
};

String _recurrenceLabel(Recurrence recurrence) => switch (recurrence) {
  Recurrence.daily => 'Täglich',
  Recurrence.weekly => 'Wöchentlich',
  Recurrence.monthly => 'Monatlich',
};

String _formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}';
