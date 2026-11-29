import 'package:flutter/material.dart';

/// One web app shown in the SubHub sidebar (Gmail, GitHub, Meet, ...).
class Service {
  final String id;
  final String name;
  final String url;
  final int colorValue;

  /// Muted services never show an unread badge.
  final bool muted;

  const Service({
    required this.id,
    required this.name,
    required this.url,
    required this.colorValue,
    this.muted = false,
  });

  Color get color => Color(colorValue);

  Service copyWith({String? name, int? colorValue, bool? muted}) => Service(
    id: id,
    name: name ?? this.name,
    url: url,
    colorValue: colorValue ?? this.colorValue,
    muted: muted ?? this.muted,
  );

  /// Favicon fetched from Google's public favicon endpoint.
  String get iconUrl {
    final host = Uri.tryParse(url)?.host ?? '';
    return 'https://www.google.com/s2/favicons?domain=$host&sz=64';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'url': url,
    'color': colorValue,
    'muted': muted,
  };

  factory Service.fromJson(Map<String, dynamic> json) => Service(
    id: json['id'] as String,
    name: json['name'] as String,
    url: json['url'] as String,
    colorValue: json['color'] as int,
    // Sidebars saved before muting existed have no 'muted' key.
    muted: json['muted'] as bool? ?? false,
  );
}

/// What a new user sees on first launch.
const defaultServices = <Service>[
  Service(
    id: 'gmail',
    name: 'Gmail',
    url: 'https://mail.google.com',
    colorValue: 0xFFEA4335,
  ),
  Service(
    id: 'github',
    name: 'GitHub',
    url: 'https://github.com',
    colorValue: 0xFF6E7681,
  ),
  Service(
    id: 'meet',
    name: 'Google Meet',
    url: 'https://meet.google.com',
    colorValue: 0xFF00897B,
  ),
  Service(
    id: 'calendar',
    name: 'Calendar',
    url: 'https://calendar.google.com',
    colorValue: 0xFF4285F4,
  ),
  Service(
    id: 'slack',
    name: 'Slack',
    url: 'https://app.slack.com/client',
    colorValue: 0xFF611F69,
  ),
  Service(
    id: 'stackoverflow',
    name: 'Stack Overflow',
    url: 'https://stackoverflow.com',
    colorValue: 0xFFF48024,
  ),
];

/// Quick picks in the "Add service" dialog.
const suggestedServices = <Service>[
  Service(
    id: 'jira',
    name: 'Jira',
    url: 'https://www.atlassian.com/software/jira',
    colorValue: 0xFF0052CC,
  ),
  Service(
    id: 'notion',
    name: 'Notion',
    url: 'https://www.notion.so',
    colorValue: 0xFF37352F,
  ),
  Service(
    id: 'linear',
    name: 'Linear',
    url: 'https://linear.app',
    colorValue: 0xFF5E6AD2,
  ),
  Service(
    id: 'gitlab',
    name: 'GitLab',
    url: 'https://gitlab.com',
    colorValue: 0xFFFC6D26,
  ),
  Service(
    id: 'drive',
    name: 'Google Drive',
    url: 'https://drive.google.com',
    colorValue: 0xFF34A853,
  ),
  Service(
    id: 'figma',
    name: 'Figma',
    url: 'https://www.figma.com',
    colorValue: 0xFFA259FF,
  ),
  Service(
    id: 'vercel',
    name: 'Vercel',
    url: 'https://vercel.com/dashboard',
    colorValue: 0xFF000000,
  ),
  Service(
    id: 'claude',
    name: 'Claude',
    url: 'https://claude.ai',
    colorValue: 0xFFD97757,
  ),
];
