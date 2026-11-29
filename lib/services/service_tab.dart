import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/service.dart';

/// Desktop Safari user agent. Google refuses sign-in from user agents that
/// look like an embedded web view, so we present as a normal browser.
/// Keep the version current: sites such as Slack block "outdated" browsers.
const _userAgent =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 '
    '(KHTML, like Gecko) Version/26.1 Safari/605.1.15';

/// Signs out of every website: cookies, caches and saved site data. Used on
/// logout so the next SubHub user starts clean.
Future<void> clearWebSessions(Iterable<ServiceTab> tabs) async {
  try {
    for (final tab in tabs) {
      await tab.controller.clearCache();
    }
    // Local storage is shared by all web views, so one controller clears it.
    await (tabs.firstOrNull?.controller ?? WebViewController())
        .clearLocalStorage();
    await WebViewCookieManager().clearCookies();
  } catch (e) {
    // Some platforms don't support every call; logging out must still work.
    debugPrint('Could not fully clear web data: $e');
  }
}

/// A live browser tab for one service. It is created the first time the user
/// opens the service and then kept alive, so switching never reloads it.
class ServiceTab extends ChangeNotifier {
  /// Not final: renaming or recolouring a service updates its open tab.
  Service service;
  final WebViewController controller = WebViewController(
    // Meet asks for camera and microphone. The OS still shows its own prompt.
    onPermissionRequest: (request) => request.grant(),
  );

  double progress = 0;
  bool get isLoading => progress < 1;
  String? errorMessage;
  int unread = 0;

  /// The web page's own title, shown under the service name in the toolbar.
  String pageTitle = '';

  ServiceTab(this.service) {
    controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(_userAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            progress = p / 100;
            notifyListeners();
          },
          onPageStarted: (_) {
            errorMessage = null;
            notifyListeners();
          },
          onPageFinished: (_) {
            progress = 1;
            refreshUnread();
          },
          onWebResourceError: (error) {
            // Only show errors for the page itself, not for images or scripts.
            if (error.isForMainFrame ?? false) {
              errorMessage = error.description;
              notifyListeners();
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(service.url));
  }

  /// Many web apps put the unread count in the page title, e.g.
  /// "Inbox (12) - you@gmail.com" or "(3) Slack". We show it as a badge.
  Future<void> refreshUnread() async {
    try {
      final title = await controller.getTitle() ?? '';
      pageTitle = title;
      final match = RegExp(r'\((\d+)\)').firstMatch(title);
      final count = match == null ? 0 : int.parse(match.group(1)!);
      if (count != unread) {
        unread = count;
      }
    } catch (_) {
      // The page may be navigating. Try again on the next poll.
    }
    notifyListeners();
  }

  Future<void> goHome() => controller.loadRequest(Uri.parse(service.url));
}
