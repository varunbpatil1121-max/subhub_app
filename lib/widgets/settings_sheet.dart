import 'package:flutter/material.dart';

import '../services/settings_store.dart';
import '../theme.dart';

/// Bottom sheet opened from the SubHub logo: theme, and resetting the sidebar.
Future<void> showSettingsSheet(
  BuildContext context, {
  required int serviceCount,
  required int unreadCount,
  required VoidCallback onResetSidebar,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (context) {
      final text = Theme.of(context).textTheme;
      final scheme = Theme.of(context).colorScheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const BrandMark(size: 48),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SubHub',
                        style: text.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '$serviceCount services · '
                        '${unreadCount == 0 ? 'all caught up' : '$unreadCount unread'}',
                        style: text.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Text('Appearance', style: text.labelLarge),
              const SizedBox(height: 10),
              ValueListenableBuilder(
                valueListenable: Settings.themeMode,
                builder: (context, mode, _) => SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(Icons.brightness_auto_outlined),
                        label: Text('System'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(Icons.light_mode_outlined),
                        label: Text('Light'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(Icons.dark_mode_outlined),
                        label: Text('Dark'),
                      ),
                    ],
                    selected: {mode},
                    onSelectionChanged: (s) => Settings.setThemeMode(s.first),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text('Sidebar', style: text.labelLarge),
              const SizedBox(height: 6),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.restart_alt),
                title: const Text('Reset to default services'),
                subtitle: const Text('Removes custom sites and edits'),
                onTap: () {
                  Navigator.pop(context);
                  onResetSidebar();
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.touch_app_outlined),
                title: const Text('Tip'),
                subtitle: const Text(
                  'Long-press an icon to edit, mute or remove it. '
                  'Drag icons to reorder.',
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// The SubHub logo: a gradient tile with the hub glyph.
class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppTheme.brandGradient,
        borderRadius: BorderRadius.circular(size * 0.3),
        boxShadow: [
          BoxShadow(
            color: AppTheme.brand.withValues(alpha: 0.35),
            blurRadius: size * 0.35,
            offset: Offset(0, size * 0.12),
          ),
        ],
      ),
      child: Icon(Icons.hub_rounded, color: Colors.white, size: size * 0.58),
    );
  }
}
