/// A piece of work an admin assigns to someone.
class Task {
  final String id;
  final String title;
  final String notes;
  final String assignee;
  final String createdBy;
  final DateTime createdAt;
  final DateTime? due;
  final DateTime? completedAt;
  final String? completedBy;

  const Task({
    required this.id,
    required this.title,
    this.notes = '',
    required this.assignee,
    required this.createdBy,
    required this.createdAt,
    this.due,
    this.completedAt,
    this.completedBy,
  });

  bool get isDone => completedAt != null;

  /// Past its due day and still open.
  bool isOverdue(DateTime now) {
    final d = due;
    if (d == null || isDone) return false;
    return DateTime(
      now.year,
      now.month,
      now.day,
    ).isAfter(DateTime(d.year, d.month, d.day));
  }

  Task copyWith({
    String? title,
    String? notes,
    String? assignee,
    DateTime? due,
    bool clearDue = false,
  }) => Task(
    id: id,
    title: title ?? this.title,
    notes: notes ?? this.notes,
    assignee: assignee ?? this.assignee,
    createdBy: createdBy,
    createdAt: createdAt,
    due: clearDue ? null : (due ?? this.due),
    completedAt: completedAt,
    completedBy: completedBy,
  );

  Task completed(String by, DateTime at) => Task(
    id: id,
    title: title,
    notes: notes,
    assignee: assignee,
    createdBy: createdBy,
    createdAt: createdAt,
    due: due,
    completedAt: at,
    completedBy: by,
  );

  Task reopened() => Task(
    id: id,
    title: title,
    notes: notes,
    assignee: assignee,
    createdBy: createdBy,
    createdAt: createdAt,
    due: due,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'notes': notes,
    'assignee': assignee,
    'createdBy': createdBy,
    'createdAt': createdAt.toIso8601String(),
    'due': due?.toIso8601String(),
    'completedAt': completedAt?.toIso8601String(),
    'completedBy': completedBy,
  };

  factory Task.fromJson(Map<String, dynamic> j) => Task(
    id: j['id'] as String,
    title: j['title'] as String,
    notes: j['notes'] as String? ?? '',
    assignee: j['assignee'] as String,
    createdBy: j['createdBy'] as String,
    createdAt: DateTime.parse(j['createdAt'] as String),
    due: _date(j['due']),
    completedAt: _date(j['completedAt']),
    completedBy: j['completedBy'] as String?,
  );

  static DateTime? _date(Object? v) =>
      v == null ? null : DateTime.parse(v as String);
}

enum NoticeKind { assigned, completed, reopened }

/// A message for one person about a task, e.g. "dev@… completed 'X'".
class TaskNotice {
  final String id;
  final String recipient;
  final NoticeKind kind;
  final String taskId;
  final String taskTitle;
  final String actor;
  final DateTime at;
  final bool read;

  const TaskNotice({
    required this.id,
    required this.recipient,
    required this.kind,
    required this.taskId,
    required this.taskTitle,
    required this.actor,
    required this.at,
    this.read = false,
  });

  String get message => switch (kind) {
    NoticeKind.assigned => '$actor gave you a task: "$taskTitle"',
    NoticeKind.completed => '$actor completed "$taskTitle"',
    NoticeKind.reopened => '$actor reopened "$taskTitle"',
  };

  TaskNotice markRead() => TaskNotice(
    id: id,
    recipient: recipient,
    kind: kind,
    taskId: taskId,
    taskTitle: taskTitle,
    actor: actor,
    at: at,
    read: true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'recipient': recipient,
    'kind': kind.name,
    'taskId': taskId,
    'taskTitle': taskTitle,
    'actor': actor,
    'at': at.toIso8601String(),
    'read': read,
  };

  factory TaskNotice.fromJson(Map<String, dynamic> j) => TaskNotice(
    id: j['id'] as String,
    recipient: j['recipient'] as String,
    kind: NoticeKind.values.byName(j['kind'] as String),
    taskId: j['taskId'] as String,
    taskTitle: j['taskTitle'] as String,
    actor: j['actor'] as String,
    at: DateTime.parse(j['at'] as String),
    read: j['read'] as bool? ?? false,
  );
}
