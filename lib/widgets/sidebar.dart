import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/service.dart';
import '../services/service_tab.dart';
import 'service_avatar.dart';
import 'settings_sheet.dart';

/// The narrow left rail with one icon per service.
class Sidebar extends StatelessWidget {
  final List<Service> services;
  final Map<String, ServiceTab> tabs;
  final String? activeId;
  final ValueChanged<Service> onSelect;
  final ValueChanged<Service> onRemove;
  final ValueChanged<Service> onReload;
  final ValueChanged<Service> onEdit;
  final ValueChanged<Service> onToggleMute;
  final void Function(int oldIndex, int newIndex) onReorder;

  /// Whether the signed-in person may edit, mute, move or remove [Service].
  /// Members can't change team services, only their own.
  final bool Function(Service) canManage;
  final VoidCallback onAdd;
  final VoidCallback onOpenSettings;

  /// The built-in Tasks button above the services.
  final bool tasksActive;
  final VoidCallback onOpenTasks;
  final Listenable tasksListenable;
  final int Function() tasksUnread;

  const Sidebar({
    super.key,
    required this.services,
    required this.tabs,
    required this.activeId,
    required this.onSelect,
    required this.onRemove,
    required this.onReload,
    required this.onEdit,
    required this.onToggleMute,
    required this.onReorder,
    required this.canManage,
    required this.onAdd,
    required this.onOpenSettings,
    required this.tasksActive,
    required this.onOpenTasks,
    required this.tasksListenable,
    required this.tasksUnread,
  });

  /// Unread across every service that isn't muted.
  int get totalUnread => services
      .where((s) => !s.muted)
      .fold(0, (sum, s) => sum + (tabs[s.id]?.unread ?? 0));

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 76,
      child: Column(
        children: [
          // Room for the macOS window buttons (red/yellow/green).
          SizedBox(
            height: defaultTargetPlatform == TargetPlatform.macOS ? 36 : 14,
          ),
          ListenableBuilder(
            listenable: Listenable.merge(tabs.values.toList()),
            builder: (context, _) {
              final total = totalUnread;
              return Tooltip(
                message: 'SubHub settings',
                child: GestureDetector(
                  onTap: onOpenSettings,
                  child: Badge(
                    isLabelVisible: total > 0,
                    offset: const Offset(6, -6),
                    label: Text(total > 99 ? '99+' : '$total'),
                    child: const BrandMark(size: 42),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          ListenableBuilder(
            listenable: tasksListenable,
            builder: (context, _) => _TasksButton(
              active: tasksActive,
              unread: tasksUnread(),
              onTap: () {
                HapticFeedback.selectionClick();
                onOpenTasks();
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 4),
            child: Container(
              height: 2,
              decoration: BoxDecoration(
                color: scheme.outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Expanded(
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              padding: const EdgeInsets.symmetric(vertical: 6),
              itemCount: services.length,
              onReorder: (a, b) {
                HapticFeedback.lightImpact();
                onReorder(a, b);
              },
              proxyDecorator: (child, _, _) => Material(
                color: Colors.transparent,
                child: Transform.scale(scale: 1.1, child: child),
              ),
              itemBuilder: (context, i) {
                final s = services[i];
                final manage = canManage(s);
                final icon = _ServiceIcon(
                  service: s,
                  tab: tabs[s.id],
                  shortcut: i < 9 ? '⌘${i + 1}' : null,
                  active: !tasksActive && s.id == activeId,
                  canManage: manage,
                  onTap: () => onSelect(s),
                  onRemove: () => onRemove(s),
                  onReload: () => onReload(s),
                  onEdit: () => onEdit(s),
                  onToggleMute: () => onToggleMute(s),
                );
                // Only services this person manages can be dragged.
                return manage
                    ? ReorderableDragStartListener(
                        key: ValueKey(s.id),
                        index: i,
                        child: icon,
                      )
                    : KeyedSubtree(key: ValueKey(s.id), child: icon);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 14, top: 6),
            child: Tooltip(
              message: 'Add a service',
              child: InkWell(
                onTap: onAdd,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: scheme.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Icon(Icons.add_rounded, color: scheme.primary),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Built-in Tasks entry. Same shape as a service icon so the rail looks even.
class _TasksButton extends StatelessWidget {
  final bool active;
  final int unread;
  final VoidCallback onTap;

  const _TasksButton({
    required this.active,
    required this.unread,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const color = Color(0xFF22C55E);
    return Tooltip(
      message: 'Tasks',
      preferBelow: false,
      child: GestureDetector(
        onTap: onTap,
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 4,
              height: active ? 30 : 0,
              decoration: const BoxDecoration(
                color: color,
                borderRadius: BorderRadius.horizontal(
                  right: Radius.circular(4),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Badge(
              isLabelVisible: unread > 0,
              label: Text(unread > 99 ? '99+' : '$unread'),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: active
                      ? color.withValues(alpha: 0.16)
                      : scheme.surface.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(active ? 16 : 24),
                  border: Border.all(
                    color: active
                        ? color
                        : scheme.outline.withValues(alpha: 0.6),
                    width: active ? 2 : 1,
                  ),
                ),
                child: Icon(
                  Icons.task_alt_rounded,
                  color: active ? color : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServiceIcon extends StatelessWidget {
  final Service service;
  final ServiceTab? tab;
  final String? shortcut;
  final bool active;
  final bool canManage;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final VoidCallback onReload;
  final VoidCallback onEdit;
  final VoidCallback onToggleMute;

  const _ServiceIcon({
    required this.service,
    required this.tab,
    required this.shortcut,
    required this.active,
    required this.canManage,
    required this.onTap,
    required this.onRemove,
    required this.onReload,
    required this.onEdit,
    required this.onToggleMute,
  });

  Future<void> _showMenu(BuildContext context, Offset position) async {
    PopupMenuItem<String> item(
      String value,
      IconData icon,
      String label, {
      Color? color,
    }) => PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(color: color)),
        ],
      ),
    );

    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx,
        position.dy,
      ),
      items: [
        item('reload', Icons.refresh_rounded, 'Reload'),
        if (canManage) ...[
          item('edit', Icons.edit_outlined, 'Edit name & colour'),
          item(
            'mute',
            service.muted
                ? Icons.notifications_active_outlined
                : Icons.notifications_off_outlined,
            service.muted ? 'Unmute badge' : 'Mute badge',
          ),
          const PopupMenuDivider(),
          item(
            'remove',
            Icons.delete_outline_rounded,
            'Remove from sidebar',
            color: Theme.of(context).colorScheme.error,
          ),
        ] else
          PopupMenuItem<String>(
            enabled: false,
            child: Row(
              children: [
                const Icon(Icons.lock_outline_rounded, size: 18),
                const SizedBox(width: 12),
                Text(
                  'Team service · admin manages',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
      ],
    );
    switch (choice) {
      case 'reload':
        onReload();
      case 'edit':
        onEdit();
      case 'mute':
        onToggleMute();
      case 'remove':
        onRemove();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = service.color;

    final icon = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      width: 48,
      height: 48,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: active ? scheme.surface : scheme.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(active ? 16 : 24),
        border: Border.all(
          color: active ? color : scheme.outline.withValues(alpha: 0.6),
          width: active ? 2 : 1,
        ),
        boxShadow: [
          if (active)
            BoxShadow(
              color: color.withValues(alpha: 0.38),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Opacity(
        opacity: active ? 1 : 0.85,
        child: ServiceAvatar(service: service),
      ),
    );

    Widget withBadge(Widget child) {
      if (tab == null) return child;
      return ListenableBuilder(
        listenable: tab!,
        builder: (_, child) => Badge(
          isLabelVisible: !service.muted && tab!.unread > 0,
          label: Text(tab!.unread > 99 ? '99+' : '${tab!.unread}'),
          child: child,
        ),
        child: child,
      );
    }

    return Tooltip(
      message: shortcut == null ? service.name : '${service.name}  $shortcut',
      waitDuration: const Duration(milliseconds: 400),
      preferBelow: false,
      child: GestureDetector(
        onSecondaryTapDown: (d) => _showMenu(context, d.globalPosition),
        // Phones have no right-click, so long-press opens the same menu.
        onLongPressStart: (d) {
          HapticFeedback.mediumImpact();
          _showMenu(context, d.globalPosition);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              // Active indicator bar on the left edge.
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                width: 4,
                height: active ? 30 : 0,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [color, color.withValues(alpha: 0.5)],
                  ),
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(4),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onTap();
                  },
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      withBadge(icon),
                      if (service.muted)
                        Positioned(
                          right: -3,
                          bottom: -3,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHigh,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: scheme.surfaceContainerLowest,
                                width: 2,
                              ),
                            ),
                            child: Icon(
                              Icons.notifications_off_rounded,
                              size: 11,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
