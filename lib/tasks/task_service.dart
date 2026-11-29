import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_service.dart';
import '../auth/user_account.dart';
import 'task.dart';

/// Tasks and task notifications, stored on this device.
///
/// Rules:
/// - Only admins create, edit and delete tasks.
/// - The assignee (or an admin) ticks a task done, or un-ticks it.
/// - Completing a task notifies the admin who created it; assigning one
///   notifies the assignee. Nobody is notified about their own action.
class TaskService extends ChangeNotifier {
  static const _tasksKey = 'subhub.tasks';
  static const _noticesKey = 'subhub.taskNotices';

  /// Lets tests use a fixed clock.
  final DateTime Function() _now;
  TaskService({DateTime Function()? now}) : _now = now ?? DateTime.now;

  List<Task> _tasks = [];
  List<TaskNotice> _notices = [];

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _tasks = _decode(prefs.getString(_tasksKey), Task.fromJson);
    _notices = _decode(prefs.getString(_noticesKey), TaskNotice.fromJson);
    notifyListeners();
  }

  // ---- Reading -------------------------------------------------------------

  /// What [user] should see: everything for admins, their own for members.
  /// Open tasks first (soonest due first), then completed (newest first).
  List<Task> visibleTo(UserAccount user) {
    final list = user.isAdmin
        ? [..._tasks]
        : _tasks.where((t) => t.assignee == user.email).toList();
    list.sort((a, b) {
      if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
      if (a.isDone) return b.completedAt!.compareTo(a.completedAt!);
      final ad = a.due, bd = b.due;
      if (ad != null && bd != null) return ad.compareTo(bd);
      if (ad != null) return -1;
      if (bd != null) return 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  int openCountFor(String email) =>
      _tasks.where((t) => t.assignee == email && !t.isDone).length;

  /// Newest first.
  List<TaskNotice> noticesFor(String email) =>
      _notices.where((n) => n.recipient == email).toList()
        ..sort((a, b) => b.at.compareTo(a.at));

  int unreadCountFor(String email) =>
      _notices.where((n) => n.recipient == email && !n.read).length;

  // ---- Admin: create, edit, delete ----------------------------------------

  Future<Task> create(
    UserAccount actor, {
    required String title,
    String notes = '',
    required String assignee,
    DateTime? due,
  }) async {
    _requireAdmin(actor);
    final t = title.trim();
    if (t.isEmpty) throw const AuthException('Give the task a title');
    final task = Task(
      id: _id(),
      title: t,
      notes: notes.trim(),
      assignee: AuthService.normalizeEmail(assignee),
      createdBy: actor.email,
      createdAt: _now(),
      due: due,
    );
    _tasks = [..._tasks, task];
    _notify(task.assignee, NoticeKind.assigned, task, actor.email);
    await _save();
    return task;
  }

  Future<void> edit(
    UserAccount actor,
    String taskId, {
    required String title,
    required String notes,
    required String assignee,
    DateTime? due,
  }) async {
    _requireAdmin(actor);
    final old = _find(taskId);
    final t = title.trim();
    if (t.isEmpty) throw const AuthException('Give the task a title');
    final updated = old.copyWith(
      title: t,
      notes: notes.trim(),
      assignee: AuthService.normalizeEmail(assignee),
      due: due,
      clearDue: due == null,
    );
    _replace(updated);
    // Handing a task to someone new is a fresh assignment for them.
    if (updated.assignee != old.assignee) {
      _notify(updated.assignee, NoticeKind.assigned, updated, actor.email);
    }
    await _save();
  }

  Future<void> delete(UserAccount actor, String taskId) async {
    _requireAdmin(actor);
    _find(taskId);
    _tasks = _tasks.where((t) => t.id != taskId).toList();
    _notices = _notices.where((n) => n.taskId != taskId).toList();
    await _save();
  }

  // ---- Ticking -------------------------------------------------------------

  Future<void> setDone(UserAccount actor, String taskId, bool done) async {
    final task = _find(taskId);
    if (!actor.isAdmin && task.assignee != actor.email) {
      throw const AuthException(
        'Only the person it is assigned to can tick it',
      );
    }
    if (task.isDone == done) return;
    _replace(done ? task.completed(actor.email, _now()) : task.reopened());
    _notify(
      task.createdBy,
      done ? NoticeKind.completed : NoticeKind.reopened,
      task,
      actor.email,
    );
    await _save();
  }

  // ---- Notifications -------------------------------------------------------

  Future<void> markAllRead(String email) async {
    if (unreadCountFor(email) == 0) return;
    _notices = [
      for (final n in _notices)
        n.recipient == email && !n.read ? n.markRead() : n,
    ];
    await _save();
  }

  /// When an account is deleted, its tasks and notifications go with it.
  Future<void> removePerson(String email) async {
    _tasks = _tasks.where((t) => t.assignee != email).toList();
    _notices = _notices
        .where((n) => n.recipient != email && n.actor != email)
        .toList();
    await _save();
  }

  // ---- Internals -----------------------------------------------------------

  void _notify(String recipient, NoticeKind kind, Task task, String actor) {
    if (recipient == actor) return;
    _notices = [
      ..._notices,
      TaskNotice(
        id: _id(),
        recipient: recipient,
        kind: kind,
        taskId: task.id,
        taskTitle: task.title,
        actor: actor,
        at: _now(),
      ),
    ];
  }

  void _requireAdmin(UserAccount actor) {
    if (!actor.isAdmin) throw const AuthException('Only admins can do that');
  }

  Task _find(String id) =>
      _tasks.where((t) => t.id == id).firstOrNull ??
      (throw const AuthException('That task no longer exists'));

  void _replace(Task updated) =>
      _tasks = [for (final t in _tasks) t.id == updated.id ? updated : t];

  static final _rnd = Random();
  String _id() => '${_now().microsecondsSinceEpoch}-${_rnd.nextInt(1 << 32)}';

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _tasksKey,
      jsonEncode(_tasks.map((t) => t.toJson()).toList()),
    );
    await prefs.setString(
      _noticesKey,
      jsonEncode(_notices.map((n) => n.toJson()).toList()),
    );
    notifyListeners();
  }

  static List<T> _decode<T>(
    String? raw,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((e) => fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
