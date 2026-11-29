import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subhub/auth/auth_service.dart';
import 'package:subhub/auth/user_account.dart';
import 'package:subhub/tasks/task.dart';
import 'package:subhub/tasks/task_service.dart';

const admin = UserAccount(
  email: 'admin@x.test',
  role: Role.admin,
  salt: '',
  passwordHash: '',
);
const dev = UserAccount(
  email: 'dev@x.test',
  role: Role.member,
  salt: '',
  passwordHash: '',
);
const qa = UserAccount(
  email: 'qa@x.test',
  role: Role.member,
  salt: '',
  passwordHash: '',
);

Future<TaskService> fresh() async {
  SharedPreferences.setMockInitialValues({});
  final s = TaskService();
  await s.load();
  return s;
}

Matcher refused(String message) =>
    throwsA(isA<AuthException>().having((e) => e.message, 'message', message));

void main() {
  test('admin assigns a task; the member sees it and is notified', () async {
    final s = await fresh();
    await s.create(admin, title: ' Fix login ', assignee: 'DEV@x.test');

    final mine = s.visibleTo(dev);
    expect(mine.single.title, 'Fix login');
    expect(mine.single.assignee, 'dev@x.test');
    expect(s.visibleTo(qa), isEmpty);

    expect(s.unreadCountFor('dev@x.test'), 1);
    expect(
      s.noticesFor('dev@x.test').single.message,
      'admin@x.test gave you a task: "Fix login"',
    );
    // The admin isn't notified about their own action.
    expect(s.unreadCountFor('admin@x.test'), 0);
  });

  test('member ticks done -> admin gets a "completed" notification', () async {
    final s = await fresh();
    final t = await s.create(admin, title: 'Write docs', assignee: dev.email);

    await s.setDone(dev, t.id, true);

    final task = s.visibleTo(admin).single;
    expect(task.isDone, isTrue);
    expect(task.completedBy, 'dev@x.test');
    expect(s.unreadCountFor('admin@x.test'), 1);
    expect(
      s.noticesFor('admin@x.test').first.message,
      'dev@x.test completed "Write docs"',
    );

    await s.markAllRead('admin@x.test');
    expect(s.unreadCountFor('admin@x.test'), 0);
  });

  test('un-ticking reopens the task and tells the admin', () async {
    final s = await fresh();
    final t = await s.create(admin, title: 'Deploy', assignee: dev.email);
    await s.setDone(dev, t.id, true);
    await s.setDone(dev, t.id, false);

    expect(s.visibleTo(dev).single.isDone, isFalse);
    expect(
      s.noticesFor('admin@x.test').first.message,
      'dev@x.test reopened "Deploy"',
    );
  });

  test('members cannot create, edit, delete, or tick others\' tasks', () async {
    final s = await fresh();
    final t = await s.create(admin, title: 'Secret', assignee: dev.email);

    await expectLater(
      s.create(dev, title: 'Self-assigned', assignee: dev.email),
      refused('Only admins can do that'),
    );
    await expectLater(
      s.edit(dev, t.id, title: 'x', notes: '', assignee: dev.email),
      refused('Only admins can do that'),
    );
    await expectLater(s.delete(dev, t.id), refused('Only admins can do that'));
    await expectLater(
      s.setDone(qa, t.id, true),
      refused('Only the person it is assigned to can tick it'),
    );
  });

  test('tasks and notifications survive an app restart', () async {
    final s = await fresh();
    final t = await s.create(admin, title: 'Persist me', assignee: dev.email);
    await s.setDone(dev, t.id, true);

    final again = TaskService();
    await again.load();
    expect(again.visibleTo(admin).single.isDone, isTrue);
    expect(again.unreadCountFor('admin@x.test'), 1);
  });

  test('open tasks come first, soonest due first', () async {
    final s = await fresh();
    final now = DateTime.now();
    final late = await s.create(
      admin,
      title: 'Later',
      assignee: dev.email,
      due: now.add(const Duration(days: 5)),
    );
    await s.create(
      admin,
      title: 'Soon',
      assignee: dev.email,
      due: now.add(const Duration(days: 1)),
    );
    await s.create(admin, title: 'Whenever', assignee: dev.email);
    await s.setDone(dev, late.id, true);

    expect(s.visibleTo(dev).map((t) => t.title), ['Soon', 'Whenever', 'Later']);
  });

  test(
    'reassigning notifies the new person; deleting removes notices',
    () async {
      final s = await fresh();
      final t = await s.create(admin, title: 'Review', assignee: dev.email);
      await s.edit(admin, t.id, title: 'Review', notes: '', assignee: qa.email);

      expect(s.visibleTo(qa).single.title, 'Review');
      expect(s.unreadCountFor('qa@x.test'), 1);

      await s.delete(admin, t.id);
      expect(s.visibleTo(admin), isEmpty);
      expect(s.noticesFor('qa@x.test'), isEmpty);
    },
  );

  test('overdue only when past the due day and still open', () {
    final now = DateTime(2026, 11, 30, 15);
    Task due(DateTime d) => Task(
      id: '1',
      title: 't',
      assignee: 'a',
      createdBy: 'b',
      createdAt: now,
      due: d,
    );
    expect(due(DateTime(2026, 11, 30)).isOverdue(now), isFalse);
    expect(due(DateTime(2026, 11, 29)).isOverdue(now), isTrue);
    expect(
      due(DateTime(2026, 11, 29)).completed('a', now).isOverdue(now),
      isFalse,
    );
  });
}
