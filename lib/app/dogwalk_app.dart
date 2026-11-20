import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/dogwalk_theme.dart';
import '../features/home/home_page.dart';
import '../features/history/history_page.dart';
import '../features/statistics/statistics_page.dart';
import '../features/calendar/calendar_page.dart';
import '../features/achievements/achievements_page.dart';
import '../features/settings/settings_page.dart';
import '../features/walking/walk_editor_page.dart';
import '../features/walking/walk_details_page.dart';
import '../features/walking/walk_flows.dart';
import '../features/walking/route_card.dart';
import 'providers.dart';
import '../features/places/places_page.dart';
import '../shared/widgets/motion.dart';

class DogWalkApp extends ConsumerStatefulWidget {
  const DogWalkApp({super.key});
  @override
  ConsumerState<DogWalkApp> createState() => _AppState();
}

class _AppState extends ConsumerState<DogWalkApp> with WidgetsBindingObserver {
  final navigator = GlobalKey<NavigatorState>();
  late final GoRouter router;
  bool handling = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    router = GoRouter(
      navigatorKey: navigator,
      routes: [
        ShellRoute(
          builder: (context, state, child) =>
              _Shell(path: state.uri.path, child: child),
          routes: [
            GoRoute(path: '/', builder: (_, _) => const HomePage()),
            GoRoute(path: '/history', builder: (_, _) => const HistoryPage()),
            GoRoute(
              path: '/statistics',
              builder: (_, _) => const StatisticsPage(),
            ),
            GoRoute(
              path: '/achievements',
              builder: (_, _) => const AchievementsPage(),
            ),
            GoRoute(path: '/settings', builder: (_, _) => const SettingsPage()),
          ],
        ),
        GoRoute(path: '/calendar', builder: (_, _) => const CalendarPage()),
        GoRoute(path: '/places', builder: (_, _) => const PlacesPage()),
        GoRoute(path: '/manual', builder: (_, _) => const WalkEditorPage()),
        GoRoute(
          path: '/walk/:id/route',
          builder: (_, state) => WalkRoutePage(id: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/walk/:id/edit',
          builder: (_, s) => WalkEditorPage(walkId: s.pathParameters['id']!),
        ),
        GoRoute(
          path: '/walk/:id',
          builder: (_, s) => WalkDetailsPage(id: s.pathParameters['id']!),
        ),
      ],
    );
    ref.read(bridgeProvider).listenActions(handle);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await ref.read(bridgeProvider).refreshWidget();
      } catch (e) {
        debugPrint('DogWalk widget refresh failed: $e');
      }
      final action = await ref.read(bridgeProvider).pendingAction();
      if (!mounted) return;
      if (action != null) handle(action);
      ref.read(repositoryProvider).deliverAchievements();
    });
  }

  Future<void> handle(String action) async {
    if (handling || !mounted) return;
    final context = navigator.currentContext;
    if (context == null) return;
    handling = true;
    try {
      if (action == 'widget_menu') {
        action =
            await showModalBottomSheet<String>(
              context: context,
              useSafeArea: true,
              builder: (sheet) => Padding(
                padding: EdgeInsets.only(
                  top: 16,
                  bottom: 16 + MediaQuery.viewPaddingOf(sheet).bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final item in [
                      (
                        'start',
                        Icons.play_arrow_rounded,
                        'Начать или продолжить',
                      ),
                      ('finish', Icons.stop_rounded, 'Завершить и сохранить'),
                      ('statistics', Icons.bar_chart_outlined, 'Итоги'),
                      ('route', Icons.route_outlined, 'Маршрут'),
                      ('achievements', Icons.verified_outlined, 'Достижения'),
                      ('places', Icons.place_outlined, 'Мои места'),
                      ('history', Icons.history_outlined, 'История'),
                    ])
                      ListTile(
                        leading: Icon(item.$2),
                        title: Text(item.$3),
                        onTap: () => Navigator.pop(sheet, item.$1),
                      ),
                  ],
                ),
              ),
            ) ??
            'home';
        if (!mounted || !context.mounted) return;
      }
      if (action == 'start') {
        await beginWalk(context, ref);
      } else if (action == 'resume') {
        await resumeWalk(context, ref);
      } else if (action == 'finish') {
        await finishWalk(context, ref);
      } else if (action == 'achievements') {
        router.go('/achievements');
      } else if (action == 'statistics') {
        router.go('/statistics');
      } else if (action == 'places') {
        router.push('/places');
      } else if (action == 'history') {
        router.go('/history');
      } else if (action == 'route') {
        final walks = await ref.read(repositoryProvider).allWalks();
        if (!mounted) return;
        final candidates = walks.where((walk) => walk.recordRoute);
        final walk =
            candidates.where((walk) => walk.isActive).firstOrNull ??
            candidates.firstOrNull;
        if (walk == null) {
          router.go('/');
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Включи «Записать маршрут» перед прогулкой'),
              ),
            );
          }
        } else {
          router.push('/walk/${walk.id}/route');
        }
      } else {
        router.go('/');
      }
    } finally {
      handling = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    ref.read(foregroundProvider.notifier).set(foreground);
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.paused) {
      checkpoint();
    }
    if (foreground) ref.read(repositoryProvider).deliverAchievements();
  }

  Future<void> checkpoint() async {
    try {
      await ref.read(repositoryProvider).checkpoint();
    } catch (e) {
      debugPrint('DogWalk checkpoint failed: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme =
        ref.watch(settingsProvider).asData?.value['theme'] ?? 'system';
    return MaterialApp.router(
      title: 'DogWalk',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: dogTheme(Brightness.light),
      darkTheme: dogTheme(Brightness.dark),
      themeMode: theme == 'dark'
          ? ThemeMode.dark
          : theme == 'light'
          ? ThemeMode.light
          : ThemeMode.system,
    );
  }
}

class _Shell extends StatelessWidget {
  const _Shell({required this.path, required this.child});
  final String path;
  final Widget child;
  static const paths = [
    '/',
    '/history',
    '/statistics',
    '/achievements',
    '/settings',
  ];
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: child,
      ),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: paths.indexOf(path).clamp(0, 4),
      onDestinationSelected: (i) => context.go(paths[i]),
      animationDuration: const Duration(milliseconds: 350),
      destinations: [
        NavigationDestination(
          icon: MotionIcon(icon: Icons.home_outlined, identity: path == '/'),
          selectedIcon: MotionIcon(
            icon: Icons.home_rounded,
            identity: path == '/',
          ),
          label: 'Главная',
        ),
        NavigationDestination(
          icon: MotionIcon(
            icon: Icons.history_outlined,
            identity: path == '/history',
          ),
          label: 'История',
        ),
        NavigationDestination(
          icon: MotionIcon(
            icon: Icons.bar_chart_outlined,
            identity: path == '/statistics',
          ),
          label: 'Итоги',
        ),
        NavigationDestination(
          icon: MotionIcon(
            icon: Icons.verified_outlined,
            identity: path == '/achievements',
          ),
          label: 'Достижения',
        ),
        NavigationDestination(
          icon: MotionIcon(
            icon: Icons.settings_outlined,
            identity: path == '/settings',
          ),
          label: 'Настройки',
        ),
      ],
    ),
  );
}
