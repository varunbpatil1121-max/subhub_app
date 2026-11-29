import 'package:flutter/material.dart';

import '../auth/auth_service.dart';
import '../auth/manage_users_screen.dart';
import '../services/settings_store.dart';
import '../theme.dart';

/// Bottom sheet opened from the SubHub logo: account, theme and sidebar.
///
/// Admin-only actions are passed as null for members and then hidden.
Future<void> showSettingsSheet(
  BuildContext context, {
  required AuthService auth,
  required int serviceCount,
  required int unreadCount,
  required VoidCallback onChangePassword,
  required VoidCallback onLogout,
  VoidCallback? onManageUsers,
  VoidCallback? onResetSidebar,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (context) {
      final text = Theme.of(context).textTheme;
      final scheme = Theme.of(context).colorScheme;
      final user = auth.currentUser!;

      /// Closes the sheet, then runs [action].
      VoidCallback close(VoidCallback action) => () {
        Navigator.pop(context);
        action();
      };

      Widget tile(
        IconData icon,
        String title,
        String? subtitle,
        VoidCallback onTap, {
        Color? color,
      }) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: color),
        title: Text(title, style: TextStyle(color: color)),
        subtitle: subtitle == null ? null : Text(subtitle),
        onTap: close(onTap),
      );

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Who is signed in.
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    UserAvatar(email: user.email, size: 48),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              RoleChip(role: user.role),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  '$serviceCount services · '
                                  '${unreadCount == 0 ? 'all caught up' : '$unreadCount unread'}',
                                  overflow: TextOverflow.ellipsis,
                                  style: text.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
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
              const SizedBox(height: 20),
              Text('Account', style: text.labelLarge),
              tile(
                Icons.password_rounded,
                'Change password',
                null,
                onChangePassword,
              ),
              if (onManageUsers != null)
                tile(
                  Icons.group_outlined,
                  'Manage users',
                  '${auth.users.length} '
                      '${auth.users.length == 1 ? 'person' : 'people'} '
                      'on this device',
                  onManageUsers,
                ),
              if (onResetSidebar != null) ...[
                const SizedBox(height: 8),
                Text('Team sidebar', style: text.labelLarge),
                tile(
                  Icons.restart_alt,
                  'Reset to default services',
                  'Removes custom team sites and edits',
                  onResetSidebar,
                ),
              ],
              const SizedBox(height: 4),
              Text(
                user.isAdmin
                    ? 'Tip: long-press an icon to edit, mute or remove it. '
                          'Drag icons to reorder.'
                    : 'Tip: team services are set by your admin. Use + to add '
                          'your own; long-press yours to edit or remove them.',
                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const Divider(height: 28),
              tile(
                Icons.logout_rounded,
                'Log out',
                null,
                onLogout,
                color: scheme.error,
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
