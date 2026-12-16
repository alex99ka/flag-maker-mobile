import 'dart:async';

import 'package:flutter/material.dart';

import '../config.dart';
import '../core/app_info.dart';
import '../core/errors.dart';
import '../core/home_widgets.dart';
import '../core/lock.dart';
import '../core/notifications.dart';
import '../core/tour.dart';
import '../core/update.dart';
import '../flag/api.dart';
import '../flag/editor_screen.dart';
import '../core/web_update.dart';
import 'settings_page.dart';
import 'skeleton.dart';
import 'update_banner.dart';

/// The CRM's open flag requests. Tapping one opens its design.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Map<String, dynamic>>> _requests = _fetch();
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<Uri?>? _widgetTaps;

  @override
  void initState() {
    super.initState();
    // Updates: at launch, and on coming back to the app.
    _checkUpdates();
    _lifecycle = AppLifecycleListener(onResume: _checkUpdates);
    WidgetsBinding.instance.addPostFrameCallback((_) => _afterFirstFrame());
    // A tap on a home widget opens the list, fresh; "last" goes on to the
    // newest request's design.
    _widgetTaps = listenWidgetTaps((action) async {
      await _refresh();
      final list = await _requests.catchError((_) => <Map<String, dynamic>>[]);
      if (action == 'last' && list.isNotEmpty && mounted) {
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => EditorScreen(request: list.first)));
      }
    });
  }

  void _checkUpdates() {
    AppUpdater.instance?.checkIfDue();
    WebUpdate.instance.check();
  }

  Future<void> _afterFirstFrame() async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setUpNotifications(messenger).ignore();
    // The whole tour on a new device; after an update, what it brought.
    final steps = await tourForThisLaunch(AppInfo.version);
    if (steps != null && steps.isNotEmpty) {
      runningTour.value = steps;
    } else if (steps != null && AppConfig.releaseNotes.isNotEmpty) {
      messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text('מה חדש בגרסה ${AppInfo.version}: ${AppConfig.releaseNotes}'),
      ));
    }
    if (steps == null && await shouldOfferFingerprint() && mounted) {
      _offerFingerprint(messenger);
    }
  }

  Future<void> _offerFingerprint(ScaffoldMessengerState messenger) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.fingerprint),
        title: const Text('להיכנס בטביעת אצבע?'),
        content: const Text('בפעם הבאה שתפתחו את האפליקציה, טביעת אצבע במקום '
            'Google. אפשר לשנות בהגדרות.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('לא עכשיו')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('כן')),
        ],
      ),
    );
    if (yes != true) return;
    final r = await enableFingerprint();
    messenger.showSnackBar(SnackBar(
      content: Text(switch (r) {
        FingerprintResult.enabled => 'טביעת האצבע פעילה',
        FingerprintResult.cancelled => 'לא הופעל. אפשר להפעיל בהגדרות',
        FingerprintResult.unsupported => errorText(Errors.noBiometrics),
      }),
    ));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _widgetTaps?.cancel();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _fetch() async {
    final list = await FlagApi.requests();
    updateHomeWidgets(open: list.length, titles: [for (final r in list.take(3)) '${r['title']}']);
    return list;
  }

  Future<void> _refresh() async {
    _checkUpdates();
    final f = _fetch();
    setState(() => _requests = f);
    await f.catchError((_) => <Map<String, dynamic>>[]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppConfig.name),
        actions: [
          TourTarget(
            'settings',
            child: IconButton(
              tooltip: 'הגדרות',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute<void>(builder: (_) => const SettingsPage())),
            ),
          ),
        ],
      ),
      body: Column(children: [
        const UpdateBanner(),
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _requests,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const SkeletonList();
              // Every state can be pulled to refresh, the error and the empty list too.
              final Widget body;
              if (snap.hasError) {
                body = _message(errorText(snap.error!, 'טעינת הבקשות מה-CRM נכשלה'),
                    action: FilledButton(onPressed: _refresh, child: const Text('לנסות שוב')));
              } else if (snap.data!.isEmpty) {
                body = _message('אין בקשות דגל פתוחות ב-CRM.');
              } else {
                final list = snap.data!;
                body = ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 24),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final tile = _RequestTile(list[i], onTap: () => Navigator.push(context,
                        MaterialPageRoute<void>(builder: (_) => EditorScreen(request: list[i]))));
                    return i == 0 ? TourTarget('home.first', child: tile) : tile;
                  },
                );
              }
              return RefreshIndicator(onRefresh: _refresh, child: body);
            },
          ),
        ),
      ]),
    );
  }

  Widget _message(String text, {Widget? action}) => ListView(children: [
        const SizedBox(height: 120),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(text, textAlign: TextAlign.center),
        ),
        if (action != null) Center(child: Padding(padding: const EdgeInsets.all(12), child: action)),
      ]);
}

class _RequestTile extends StatelessWidget {
  const _RequestTile(this.r, {required this.onTap});
  final Map<String, dynamic> r;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final v = r['latestVersion'];
    final details = [
      if ('${r['customer'] ?? ''}'.isNotEmpty) '${r['customer']}',
      if (r['qty'] != null) '${r['qty']} יח׳',
      v == null || v == 0 ? 'עוד אין גרסה' : 'גרסה $v',
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: const Icon(Icons.flag_outlined),
        title: Text('${r['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(details),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
