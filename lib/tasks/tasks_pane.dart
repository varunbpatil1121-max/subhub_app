import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auth/auth_service.dart';
import '../auth/manage_users_screen.dart';
import '../auth/user_account.dart';
import '../theme.dart';
import 'task.dart';
import 'task_service.dart';

/// Shown in the main card when the Tasks button in the sidebar is selected.
class TasksPane extends StatefulWidget {
  final TaskService tasks;
  final AuthService auth;

  const TasksPane({super.key, required this.tasks, required this.auth});

  @override
  State<TasksPane> createState() => _TasksPaneState();
}

enum _Filter { open, done, all }

class _TasksPaneState extends State<TasksPane> {
  _Filter _filter = _Filter.open;

  /// Notices that were unread when the pane opened stay highlighted until
  /// the pane closes, even though they're marked read straight away.
  late final Set<String> _freshNoticeIds;

  UserAccount get _me => widget.auth.currentUser!;

  @override
  void initState() {
    super.initState();
    _freshNoticeIds = widget.tasks
        .noticesFor(_me.email)
        .where((n) => !n.read)
        .map((n) => n.id)
        .toSet();
    // Opening the pane counts as seeing the notifications.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.tasks.markAllRead(_me.email),
    );
  }

  Future<void> _run(Future<void> Function() f) async {
    try {
      await f();
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _toggle(Task t) async {
    HapticFeedback.mediumImpact();
    await _run(() => widget.tasks.setDone(_me, t.id, !t.isDone));
    if (!mounted || _me.isAdmin || t.isDone) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          content: Text('Nice! Your admin will see "${t.title}" is done.'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => _run(() => widget.tasks.setDone(_me, t.id, false)),
          ),
        ),
      );
  }

  Future<void> _create() async {
    final members = widget.auth.users.where((u) => !u.isAdmin).toList();
    if (members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add a member first (Settings → Manage users).'),
        ),
      );
      return;
    }
    final draft = await showTaskDialog(context, people: members);
    if (draft == null) return;
    await _run(
      () => widget.tasks.create(
        _me,
        title: draft.title,
        notes: draft.notes,
        assignee: draft.assignee,
        due: draft.due,
      ),
    );
  }

  Future<void> _edit(Task t) async {
    final draft = await showTaskDialog(
      context,
      people: widget.auth.users.where((u) => !u.isAdmin).toList(),
      existing: t,
    );
    if (draft == null) return;
    await _run(
      () => widget.tasks.edit(
        _me,
        t.id,
        title: draft.title,
        notes: draft.notes,
        assignee: draft.assignee,
        due: draft.due,
      ),
    );
  }

  Future<void> _delete(Task t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this task?'),
        content: Text('"${t.title}" will be removed for everyone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(c).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) await _run(() => widget.tasks.delete(_me, t.id));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: widget.tasks,
      builder: (context, _) {
        final all = widget.tasks.visibleTo(_me);
        final open = all.where((t) => !t.isDone).length;
        final done = all.length - open;
        final shown = switch (_filter) {
          _Filter.open => all.where((t) => !t.isDone).toList(),
          _Filter.done => all.where((t) => t.isDone).toList(),
          _Filter.all => all,
        };
        final notices = widget.tasks.noticesFor(_me.email).take(6).toList();

        return Scaffold(
          backgroundColor: scheme.surface,
          floatingActionButton: _me.isAdmin
              ? FloatingActionButton.extended(
                  onPressed: _create,
                  icon: const Icon(Icons.add_task_rounded),
                  label: const Text('New task'),
                )
              : null,
          body: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: _Header(isAdmin: _me.isAdmin, open: open, done: done),
              ),
              if (notices.isNotEmpty)
                SliverToBoxAdapter(
                  child: _ActivityCard(
                    title: _me.isAdmin ? 'Activity' : 'Updates for you',
                    notices: notices,
                    fresh: _freshNoticeIds,
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: SegmentedButton<_Filter>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      ButtonSegment(
                        value: _Filter.open,
                        label: Text('To do ($open)'),
                      ),
                      ButtonSegment(
                        value: _Filter.done,
                        label: Text('Done ($done)'),
                      ),
                      const ButtonSegment(
                        value: _Filter.all,
                        label: Text('All'),
                      ),
                    ],
                    selected: {_filter},
                    onSelectionChanged: (s) =>
                        setState(() => _filter = s.first),
                  ),
                ),
              ),
              if (shown.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _Empty(
                    message: switch (_filter) {
                      _Filter.open when _me.isAdmin =>
                        'No open tasks. Tap "New task" to assign one.',
                      _Filter.open => "You're all caught up 🎉",
                      _Filter.done => 'Nothing completed yet.',
                      _Filter.all when _me.isAdmin =>
                        'No tasks yet. Tap "New task" to assign one.',
                      _Filter.all => 'No tasks assigned to you yet.',
                    },
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
                  sliver: SliverList.builder(
                    itemCount: shown.length,
                    itemBuilder: (context, i) {
                      final t = shown[i];
                      final canTick = _me.isAdmin || t.assignee == _me.email;
                      return _TaskTile(
                        task: t,
                        showAssignee: _me.isAdmin,
                        onToggle: canTick ? () => _toggle(t) : null,
                        onEdit: _me.isAdmin ? () => _edit(t) : null,
                        onDelete: _me.isAdmin ? () => _delete(t) : null,
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  final bool isAdmin;
  final int open;
  final int done;
  const _Header({
    required this.isAdmin,
    required this.open,
    required this.done,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final total = open + done;
    final progress = total == 0 ? 0.0 : done / total;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppTheme.brandGradient,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 54,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 5,
                  strokeCap: StrokeCap.round,
                  color: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: 0.25),
                ),
                Center(
                  child: Text(
                    '${(progress * 100).round()}%',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAdmin ? 'Team tasks' : 'My tasks',
                  style: text.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  total == 0
                      ? (isAdmin
                            ? 'Assign work to your members'
                            : 'Nothing assigned yet')
                      : '$open to do · $done done',
                  style: text.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.task_alt_rounded,
            color: scheme.onPrimary.withValues(alpha: 0.5),
            size: 30,
          ),
        ],
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  final String title;
  final List<TaskNotice> notices;
  final Set<String> fresh;

  const _ActivityCard({
    required this.title,
    required this.notices,
    required this.fresh,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notifications_rounded,
                size: 18,
                color: scheme.primary,
              ),
              const SizedBox(width: 6),
              Text(title, style: text.labelLarge),
            ],
          ),
          const SizedBox(height: 6),
          for (final n in notices)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: _kindColor(n.kind).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _kindIcon(n.kind),
                      size: 17,
                      color: _kindColor(n.kind),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          n.message,
                          style: text.bodyMedium?.copyWith(
                            fontWeight: fresh.contains(n.id)
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                        Text(
                          timeAgo(n.at),
                          style: text.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (fresh.contains(n.id))
                    Container(
                      margin: const EdgeInsets.only(top: 6, left: 6),
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFF4D6D),
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static IconData _kindIcon(NoticeKind k) => switch (k) {
    NoticeKind.assigned => Icons.assignment_ind_rounded,
    NoticeKind.completed => Icons.check_circle_rounded,
    NoticeKind.reopened => Icons.replay_rounded,
  };

  static Color _kindColor(NoticeKind k) => switch (k) {
    NoticeKind.assigned => AppTheme.brand,
    NoticeKind.completed => const Color(0xFF22C55E),
    NoticeKind.reopened => const Color(0xFFF59E0B),
  };
}

class _TaskTile extends StatelessWidget {
  final Task task;
  final bool showAssignee;
  final VoidCallback? onToggle;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _TaskTile({
    required this.task,
    required this.showAssignee,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final done = task.isDone;
    final overdue = task.isOverdue(DateTime.now());
    const green = Color(0xFF22C55E);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      margin: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: done ? green.withValues(alpha: 0.06) : scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: done
              ? green.withValues(alpha: 0.35)
              : overdue
              ? scheme.error.withValues(alpha: 0.5)
              : scheme.outline,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 10, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _TickButton(done: done, onTap: onToggle),
            const SizedBox(width: 4),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        decoration: done ? TextDecoration.lineThrough : null,
                        color: done ? scheme.onSurfaceVariant : null,
                      ),
                    ),
                    if (task.notes.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        task.notes,
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (showAssignee)
                          _Pill(
                            leading: UserAvatar(email: task.assignee, size: 16),
                            label: task.assignee,
                          ),
                        if (task.due != null && !done)
                          _Pill(
                            icon: Icons.event_rounded,
                            label: overdue
                                ? 'Overdue · ${shortDate(task.due!)}'
                                : 'Due ${shortDate(task.due!)}',
                            color: overdue ? scheme.error : null,
                          ),
                        if (done)
                          _Pill(
                            icon: Icons.check_rounded,
                            label:
                                'Done ${timeAgo(task.completedAt!)}'
                                '${showAssignee ? ' by ${task.completedBy}' : ''}',
                            color: green,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (onEdit != null)
              PopupMenuButton<String>(
                tooltip: 'Task options',
                icon: Icon(
                  Icons.more_vert_rounded,
                  color: scheme.onSurfaceVariant,
                ),
                onSelected: (v) => v == 'edit' ? onEdit!() : onDelete!(),
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      'Delete',
                      style: TextStyle(color: scheme.error),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// The round tick. Empty ring when open, filled green check when done.
class _TickButton extends StatelessWidget {
  final bool done;
  final VoidCallback? onTap;
  const _TickButton({required this.done, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const green = Color(0xFF22C55E);
    return Tooltip(
      message: onTap == null
          ? 'Only the assignee can tick this'
          : done
          ? 'Mark as not done'
          : 'Mark as done',
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutBack,
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? green : Colors.transparent,
              border: Border.all(
                color: done
                    ? green
                    : scheme.onSurfaceVariant.withValues(alpha: 0.6),
                width: 2.2,
              ),
              boxShadow: [
                if (done)
                  BoxShadow(
                    color: green.withValues(alpha: 0.4),
                    blurRadius: 10,
                  ),
              ],
            ),
            child: AnimatedScale(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              scale: done ? 1 : 0,
              child: const Icon(
                Icons.check_rounded,
                size: 20,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final String label;
  final Color? color;
  const _Pill({this.icon, this.leading, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = color ?? scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: (color ?? scheme.surfaceContainerHigh).withValues(
          alpha: color == null ? 1 : 0.12,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ?leading,
          if (icon != null) Icon(icon, size: 13, color: c),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: c,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final String message;
  const _Empty({required this.message});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_rounded, size: 44, color: scheme.onSurfaceVariant),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

// ---- Create / edit dialog -----------------------------------------------------

class TaskDraft {
  final String title;
  final String notes;
  final String assignee;
  final DateTime? due;
  const TaskDraft(this.title, this.notes, this.assignee, this.due);
}

Future<TaskDraft?> showTaskDialog(
  BuildContext context, {
  required List<UserAccount> people,
  Task? existing,
}) => showDialog<TaskDraft>(
  context: context,
  builder: (_) => _TaskDialog(people: people, existing: existing),
);

class _TaskDialog extends StatefulWidget {
  final List<UserAccount> people;
  final Task? existing;
  const _TaskDialog({required this.people, this.existing});

  @override
  State<_TaskDialog> createState() => _TaskDialogState();
}

class _TaskDialogState extends State<_TaskDialog> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _notes = TextEditingController(text: widget.existing?.notes);
  late String? _assignee =
      widget.existing?.assignee ??
      (widget.people.length == 1 ? widget.people.first.email : null);
  late DateTime? _due = widget.existing?.due;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked != null) setState(() => _due = picked);
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      TaskDraft(_title.text, _notes.text, _assignee!, _due),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Keep the current assignee selectable even if they're now an admin.
    final emails = {
      ...widget.people.map((p) => p.email),
      if (widget.existing != null) widget.existing!.assignee,
    }.toList();

    return AlertDialog(
      title: Text(widget.existing == null ? 'New task' : 'Edit task'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _title,
                  autofocus: widget.existing == null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Task'),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'What needs doing?' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notes,
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Details (optional)',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _assignee,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Assign to'),
                  items: [
                    for (final e in emails)
                      DropdownMenuItem(
                        value: e,
                        child: Row(
                          children: [
                            UserAvatar(email: e, size: 22),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(e, overflow: TextOverflow.ellipsis),
                            ),
                          ],
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _assignee = v),
                  validator: (v) => v == null ? 'Pick a member' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickDue,
                        icon: const Icon(Icons.event_rounded),
                        label: Text(
                          _due == null
                              ? 'Add due date'
                              : 'Due ${shortDate(_due!)}',
                        ),
                      ),
                    ),
                    if (_due != null)
                      IconButton(
                        tooltip: 'Remove due date',
                        onPressed: () => setState(() => _due = null),
                        icon: const Icon(Icons.close_rounded),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(widget.existing == null ? 'Assign task' : 'Save'),
        ),
      ],
    );
  }
}

// ---- Dates --------------------------------------------------------------------

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Today", "Tomorrow" or "3 Dec".
String shortDate(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final days = DateTime(
    d.year,
    d.month,
    d.day,
  ).difference(DateTime(n.year, n.month, n.day)).inDays;
  if (days == 0) return 'today';
  if (days == 1) return 'tomorrow';
  if (days == -1) return 'yesterday';
  return '${d.day} ${_months[d.month - 1]}';
}

/// "just now", "5 min ago", "3 h ago", "yesterday", "3 Dec".
String timeAgo(DateTime t, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(t);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inHours < 1) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays < 2) return 'yesterday';
  return '${t.day} ${_months[t.month - 1]}';
}
