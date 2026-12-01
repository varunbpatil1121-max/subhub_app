import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'auth/auth_screens.dart';
import 'auth/auth_service.dart';
import 'auth/manage_users_screen.dart';
import 'auth/user_account.dart';
import 'models/service.dart';
import 'services/service_store.dart';
import 'services/service_tab.dart';
import 'services/settings_store.dart';
import 'tasks/task_service.dart';
import 'tasks/tasks_pane.dart';
import 'theme.dart';
import 'widgets/add_service_dialog.dart';
import 'widgets/edit_service_dialog.dart';
import 'widgets/service_avatar.dart';
import 'widgets/settings_sheet.dart';
import 'widgets/sidebar.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Firebase is only configured for Android (android/app/google-services.json).
  // Other platforms need their own config before this can be widened.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    await Firebase.initializeApp();
  }
  // Load the saved theme and accounts first so the app doesn't flash the
  // wrong theme or the login screen for someone already signed in.
  final auth = AuthService();
  final tasks = TaskService();
  await Future.wait([Settings.load(), auth.load(), tasks.load()]);
  runApp(SubHubApp(auth: auth, tasks: tasks));
}

class SubHubApp extends StatelessWidget {
  final AuthService auth;
  final TaskService tasks;
  const SubHubApp({super.key, required this.auth, required this.tasks});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: Settings.themeMode,
      builder: (context, mode, _) => MaterialApp(
        title: 'SubHub',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        home: AuthGate(auth: auth, tasks: tasks),
      ),
    );
  }
}

/// Picks the screen for the current sign-in state.
class AuthGate extends StatelessWidget {
  final AuthService auth;
  final TaskService tasks;
  const AuthGate({super.key, required this.auth, required this.tasks});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        final user = auth.currentUser;
        final Widget screen;
        if (auth.needsSetup) {
          screen = SetupScreen(auth: auth);
        } else if (user == null) {
          screen = LoginScreen(auth: auth);
        } else if (user.mustChangePassword) {
          screen = ChangePasswordScreen(auth: auth, forced: true);
        } else {
          // Keyed by email: a different person gets a fresh workspace.
          screen = Workspace(
            key: ValueKey(user.email),
            auth: auth,
            tasks: tasks,
          );
        }
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: KeyedSubtree(key: ValueKey(screen.runtimeType), child: screen),
        );
      },
    );
  }
}

/// The main window: sidebar on the left, the active service on the right.
class Workspace extends StatefulWidget {
  final AuthService auth;
  final TaskService tasks;
  const Workspace({super.key, required this.auth, required this.tasks});

  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  final _store = ServiceStore();

  /// Team services first, then this person's personal ones.
  List<Service>? _services;

  /// Which of [_services] belong to the team sidebar (admins manage these).
  Set<String> _teamIds = {};
  String? _activeId;

  /// True while the Tasks screen is shown instead of a website.
  bool _showTasks = false;

  /// Tabs that have been opened at least once. They stay alive afterwards.
  final Map<String, ServiceTab> _tabs = {};
  Timer? _unreadPoll;

  UserAccount get _user => widget.auth.currentUser!;
  bool get _isAdmin => _user.isAdmin;

  /// Admins manage everything; members only what they added themselves.
  bool _canManage(Service s) => _isAdmin || !_teamIds.contains(s.id);

  @override
  void initState() {
    super.initState();
    _load();
    // Web apps update their title (and unread count) without reloading.
    _unreadPoll = Timer.periodic(const Duration(seconds: 5), (_) {
      for (final tab in _tabs.values) {
        tab.refreshUnread();
      }
    });
  }

  Future<void> _load() async {
    final team = await _store.load();
    final personal = await _store.loadPersonal(_user.email);
    final teamIds = team.map((s) => s.id).toSet();
    if (!mounted) return;
    setState(() {
      _teamIds = teamIds;
      _services = [
        ...team,
        // A personal copy of something the team now has is redundant.
        ...personal.where((s) => !teamIds.contains(s.id)),
      ];
    });
    if (_services!.isNotEmpty) _select(_services!.first);
    _announceTaskUpdates();
  }

  /// The "notification": on opening SubHub, say what changed in tasks since
  /// this person last looked, with a shortcut to see it.
  void _announceTaskUpdates() {
    final unread = widget.tasks.unreadCountFor(_user.email);
    if (unread == 0 || !mounted) return;
    final latest = widget.tasks.noticesFor(_user.email).first;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 10),
        content: Row(
          children: [
            const Icon(Icons.notifications_active_rounded, color: Colors.white),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                unread == 1
                    ? latest.message
                    : '${latest.message} (+${unread - 1} more)',
              ),
            ),
          ],
        ),
        action: SnackBarAction(label: 'View', onPressed: _openTasks),
      ),
    );
  }

  void _openTasks() => setState(() => _showTasks = true);

  /// Saves the team and personal lists, keeping team services first.
  Future<void> _save() async {
    final team = _services!.where((s) => _teamIds.contains(s.id)).toList();
    final personal = _services!.where((s) => !_teamIds.contains(s.id)).toList();
    setState(() => _services = [...team, ...personal]);
    if (_isAdmin) await _store.save(team);
    await _store.savePersonal(_user.email, personal);
  }

  @override
  void dispose() {
    _unreadPoll?.cancel();
    for (final tab in _tabs.values) {
      tab.dispose();
    }
    super.dispose();
  }

  ServiceTab? get _activeTab => _activeId == null ? null : _tabs[_activeId];
  Service? get _activeService =>
      _services?.where((s) => s.id == _activeId).firstOrNull;

  void _select(Service s) {
    setState(() {
      _tabs.putIfAbsent(s.id, () => ServiceTab(s));
      _activeId = s.id;
      _showTasks = false;
    });
  }

  void _selectIndex(int i) {
    final services = _services;
    if (services != null && i < services.length) _select(services[i]);
  }

  Future<void> _add() async {
    final s = await showAddServiceDialog(context, _services ?? []);
    if (s == null) return;
    setState(() {
      // Admins add to the team sidebar; members add for themselves.
      if (_isAdmin) _teamIds = {..._teamIds, s.id};
      _services = [...?_services, s];
    });
    await _save();
    _select(s);
  }

  Future<void> _remove(Service s) async {
    if (!_canManage(s)) return;
    final team = _teamIds.contains(s.id);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${s.name}?'),
        content: Text(
          team
              ? 'It will disappear from the team sidebar for everyone on '
                    'this device.'
              : 'It will disappear from your sidebar. You can add it back '
                    'any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _services = _services!.where((x) => x.id != s.id).toList();
      _teamIds = {..._teamIds}..remove(s.id);
      _tabs.remove(s.id)?.dispose();
      if (_activeId == s.id) {
        _activeId = null;
        if (_services!.isNotEmpty) _select(_services!.first);
      }
    });
    await _save();
  }

  void _reorder(int oldIndex, int newIndex) {
    final list = List.of(_services!);
    if (newIndex > oldIndex) newIndex--;
    list.insert(newIndex, list.removeAt(oldIndex));
    _services = list;
    // _save puts team services back in front, so a member can't drag a
    // personal service in between the team's.
    _save();
  }

  /// Replaces a service in the list and in its open tab, then saves.
  Future<void> _replace(Service updated) async {
    setState(() {
      _services = [
        for (final s in _services!) s.id == updated.id ? updated : s,
      ];
      _tabs[updated.id]?.service = updated;
    });
    await _save();
  }

  Future<void> _edit(Service s) async {
    if (!_canManage(s)) return;
    final updated = await showEditServiceDialog(context, s);
    if (updated != null) await _replace(updated);
  }

  Future<void> _toggleMute(Service s) async {
    if (!_canManage(s)) return;
    await _replace(s.copyWith(muted: !s.muted));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          // With an action, Flutter keeps the snackbar up until dismissed
          // unless told otherwise.
          persist: false,
          content: Text(
            s.muted ? '${s.name} badge unmuted' : '${s.name} badge muted',
          ),
          action: SnackBarAction(label: 'Undo', onPressed: () => _replace(s)),
        ),
      );
  }

  Future<void> _resetSidebar() async {
    if (!_isAdmin) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Reset the team sidebar?'),
        content: const Text(
          'Custom sites, renames and colours in the team sidebar will be '
          "removed. Members' personal services stay.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final personal = _services!.where((s) => !_teamIds.contains(s.id)).toList();
    setState(() {
      for (final tab in _tabs.values) {
        tab.dispose();
      }
      _tabs.clear();
      _activeId = null;
      _teamIds = defaultServices.map((s) => s.id).toSet();
      _services = [
        ...defaultServices,
        ...personal.where((s) => !_teamIds.contains(s.id)),
      ];
    });
    await _save();
    _select(_services!.first);
  }

  /// Signs out of SubHub and of every website opened inside it, so the next
  /// person on this device can't see this person's mail or chats.
  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
          'You will also be signed out of Gmail, Slack and the other '
          'services inside SubHub on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await clearWebSessions(_tabs.values);
    await widget.auth.logout();
  }

  void _openSettings() {
    final services = _services ?? [];
    showSettingsSheet(
      context,
      auth: widget.auth,
      serviceCount: services.length,
      unreadCount: services
          .where((s) => !s.muted)
          .fold(0, (sum, s) => sum + (_tabs[s.id]?.unread ?? 0)),
      onResetSidebar: _isAdmin ? _resetSidebar : null,
      onChangePassword: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ChangePasswordScreen(auth: widget.auth),
        ),
      ),
      onManageUsers: _isAdmin
          ? () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) =>
                    ManageUsersScreen(auth: widget.auth, tasks: widget.tasks),
              ),
            )
          : null,
      onLogout: _logout,
    );
  }

  Future<void> _openInBrowser() async {
    final tab = _activeTab;
    if (tab == null) return;
    final current = await tab.controller.currentUrl() ?? tab.service.url;
    await launchUrl(Uri.parse(current), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final services = _services;
    if (services == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final active = _activeService;
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return CallbackShortcuts(
      bindings: {
        for (var i = 0; i < 9; i++)
          SingleActivator(LogicalKeyboardKey(0x31 + i), meta: true): () =>
              _selectIndex(i),
        const SingleActivator(LogicalKeyboardKey.keyR, meta: true): () =>
            _activeTab?.controller.reload(),
        const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true): () =>
            _activeTab?.controller.goBack(),
        const SingleActivator(
          LogicalKeyboardKey.bracketRight,
          meta: true,
        ): () =>
            _activeTab?.controller.goForward(),
        const SingleActivator(LogicalKeyboardKey.keyN, meta: true, shift: true):
            _add,
      },
      child: Focus(
        autofocus: true,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          // Status bar icons dark on the light theme, light on the dark one.
          value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: Scaffold(
            // Keeps the toolbar below the phone's status bar and above the
            // gesture bar. No effect on desktop.
            body: SafeArea(
              child: Row(
                children: [
                  Sidebar(
                    services: services,
                    tabs: _tabs,
                    activeId: _activeId,
                    onSelect: _select,
                    onRemove: _remove,
                    onReload: (s) => _tabs[s.id]?.controller.reload(),
                    onEdit: _edit,
                    onToggleMute: _toggleMute,
                    onReorder: _reorder,
                    canManage: _canManage,
                    onAdd: _add,
                    onOpenSettings: _openSettings,
                    tasksActive: _showTasks,
                    onOpenTasks: _openTasks,
                    tasksUnread: () => widget.tasks.unreadCountFor(_user.email),
                    tasksListenable: widget.tasks,
                  ),
                  // The active service sits on a raised, rounded card.
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 8, 8, 8),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: scheme.outline),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: dark ? 0.35 : 0.06,
                              ),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(21),
                          // Websites stay mounted under the Tasks screen so a
                          // call or sign-in isn't lost while checking tasks.
                          child: Stack(
                            children: [
                              Offstage(
                                offstage: _showTasks,
                                child: active == null
                                    ? _EmptyState(onAdd: _add)
                                    : Column(
                                        children: [
                                          _Toolbar(
                                            tab: _activeTab!,
                                            onOpenInBrowser: _openInBrowser,
                                            onEdit: _canManage(active)
                                                ? () => _edit(active)
                                                : null,
                                          ),
                                          Expanded(
                                            child: _buildStack(services),
                                          ),
                                        ],
                                      ),
                              ),
                              if (_showTasks)
                                TasksPane(
                                  tasks: widget.tasks,
                                  auth: widget.auth,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Every opened service stays mounted; only the active one is visible.
  /// This is what keeps you signed in and keeps a Meet call running while
  /// you check GitHub.
  Widget _buildStack(List<Service> services) {
    final opened = services.where((s) => _tabs.containsKey(s.id)).toList();
    final index = opened.indexWhere((s) => s.id == _activeId);
    return IndexedStack(
      index: index < 0 ? 0 : index,
      children: [
        for (final s in opened)
          KeyedSubtree(
            key: ValueKey(s.id),
            child: _WebPane(tab: _tabs[s.id]!),
          ),
      ],
    );
  }
}

class _WebPane extends StatelessWidget {
  final ServiceTab tab;
  const _WebPane({required this.tab});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tab,
      builder: (context, child) {
        if (tab.errorMessage != null) {
          return _StatusMessage(
            icon: Icons.cloud_off_rounded,
            color: tab.service.color,
            title: "Couldn't load ${tab.service.name}",
            message: tab.errorMessage!,
            actionIcon: Icons.refresh_rounded,
            actionLabel: 'Try again',
            onAction: tab.goHome,
          );
        }
        return child!;
      },
      child: WebViewWidget(controller: tab.controller),
    );
  }
}

class _Toolbar extends StatelessWidget {
  final ServiceTab tab;
  final VoidCallback onOpenInBrowser;
  final VoidCallback? onEdit;

  const _Toolbar({
    required this.tab,
    required this.onOpenInBrowser,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    Widget button(IconData icon, String tooltip, VoidCallback onPressed) =>
        IconButton(
          tooltip: tooltip,
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(
            foregroundColor: scheme.onSurfaceVariant,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          icon: Icon(icon, size: 20),
          onPressed: onPressed,
        );

    return ListenableBuilder(
      listenable: tab,
      builder: (context, _) {
        final service = tab.service;
        // The page title often repeats the service name; only show it when
        // it adds something.
        final subtitle =
            tab.pageTitle.isNotEmpty &&
                tab.pageTitle.toLowerCase() != service.name.toLowerCase()
            ? tab.pageTitle
            : Uri.tryParse(service.url)?.host ?? '';

        return Container(
          decoration: BoxDecoration(
            // A faint wash of the service's colour behind the toolbar.
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [service.color.withValues(alpha: 0.10), scheme.surface],
            ),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 58,
                child: Row(
                  children: [
                    const SizedBox(width: 12),
                    Container(
                      width: 34,
                      height: 34,
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: service.color.withValues(alpha: 0.5),
                        ),
                      ),
                      child: ServiceAvatar(service: service),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            service.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (subtitle.isNotEmpty)
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    button(
                      Icons.arrow_back_rounded,
                      'Back  ⌘[',
                      tab.controller.goBack,
                    ),
                    button(
                      Icons.arrow_forward_rounded,
                      'Forward  ⌘]',
                      tab.controller.goForward,
                    ),
                    button(
                      Icons.refresh_rounded,
                      'Reload  ⌘R',
                      tab.controller.reload,
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'More',
                      icon: Icon(
                        Icons.more_vert_rounded,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
                      onSelected: (v) {
                        if (v == 'home') tab.goHome();
                        if (v == 'browser') onOpenInBrowser();
                        if (v == 'edit') onEdit?.call();
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'home',
                          child: _MenuRow(
                            Icons.home_outlined,
                            'Go to ${service.name} home',
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'browser',
                          child: _MenuRow(
                            Icons.open_in_new_rounded,
                            'Open in your browser',
                          ),
                        ),
                        // Members can't edit team services.
                        if (onEdit != null)
                          const PopupMenuItem(
                            value: 'edit',
                            child: _MenuRow(
                              Icons.edit_outlined,
                              'Edit name & colour',
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
              // Loading bar in the service's colour; a hairline when idle.
              SizedBox(
                height: 2,
                child: tab.isLoading
                    ? LinearProgressIndicator(
                        value: tab.progress == 0 ? null : tab.progress,
                        color: service.color,
                        backgroundColor: service.color.withValues(alpha: 0.12),
                      )
                    : Divider(height: 2, color: scheme.outline),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  const _MenuRow(this.icon, this.label);

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 20),
      const SizedBox(width: 12),
      Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
    ],
  );
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) => _StatusMessage(
    icon: Icons.hub_rounded,
    color: AppTheme.brand,
    title: 'Your sidebar is empty',
    message: 'Add Gmail, GitHub, Slack or any website to get started.',
    actionIcon: Icons.add_rounded,
    actionLabel: 'Add a service',
    onAction: onAdd,
  );
}

/// Centered icon, title, message and one action. Used for empty and error
/// screens so they look the same.
class _StatusMessage extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String message;
  final IconData actionIcon;
  final String actionLabel;
  final VoidCallback onAction;

  const _StatusMessage({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
    required this.actionIcon,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    color.withValues(alpha: 0.28),
                    color.withValues(alpha: 0.06),
                  ],
                ),
              ),
              child: Icon(icon, size: 40, color: color),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAction,
              icon: Icon(actionIcon),
              label: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}
