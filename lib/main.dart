import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/bloc/theme_bloc.dart';
import 'package:track/local_storage_repository.dart';
import 'package:track/screens/habit_detail.dart';
import 'package:track/screens/home.dart';
import 'package:track/screens/welcome.dart';
import 'package:track/services/notification_service.dart';
import 'package:track/services/pending_reminder_action_store.dart';
import 'package:track/services/home_widget_interactions.dart';
import 'package:track/services/home_widget_snapshot.dart';
import 'package:track/theme/colors.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

final PendingReminderActionStore _pendingReminderActionStore =
    PendingReminderActionStore();
Future<void> _reminderActionDrain = Future<void>.value();
Future<void> _widgetActionDrain = Future<void>.value();
final List<String> _pendingWidgetInteractions = [];

Future<void> _openHabit(String payload) async {
  final context = appNavigatorKey.currentContext;
  final navigator = appNavigatorKey.currentState;
  if (context == null || navigator == null) {
    return;
  }
  final bloc = context.read<HabitBloc>();
  var identifier = payload;
  try {
    final decoded = jsonDecode(payload);
    if (decoded is Map && decoded['habitId'] is String) {
      identifier = decoded['habitId'] as String;
    }
  } on FormatException {
    // Older scheduled notifications used the habit name as their payload.
  }
  final habitName = await bloc.resolveNotificationHabit(identifier);
  if (habitName == null || appNavigatorKey.currentState == null) {
    return;
  }
  appNavigatorKey.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) => HabitDetailPage(habitName: habitName),
    ),
  );
}

Future<void> _processPendingReminderActions() {
  _reminderActionDrain = _reminderActionDrain
      .then((_) => _drainPendingReminderActions())
      .catchError((Object error, StackTrace stackTrace) {
        debugPrint('Could not apply a reminder action: $error');
        debugPrintStack(stackTrace: stackTrace);
      });
  return _reminderActionDrain;
}

Future<void> _drainPendingReminderActions() async {
  final context = appNavigatorKey.currentContext;
  if (context == null) {
    return;
  }
  final bloc = context.read<HabitBloc>();
  final actions = await _pendingReminderActionStore.readPending();
  for (final action in actions) {
    await bloc.applyReminderAction(action);
    await _pendingReminderActionStore.remove(action);
  }
}

Future<void> _handleWidgetInteraction(String uriText) {
  _widgetActionDrain = _widgetActionDrain
      .then((_) => _applyWidgetInteraction(uriText))
      .catchError((Object error, StackTrace stackTrace) {
        debugPrint('Could not apply a home widget action: $error');
        debugPrintStack(stackTrace: stackTrace);
      });
  return _widgetActionDrain;
}

Future<void> _applyWidgetInteraction(String uriText) async {
  final uri = Uri.parse(uriText);
  final context = appNavigatorKey.currentContext;
  if (context == null) {
    _pendingWidgetInteractions.add(uriText);
    return;
  }
  final bloc = context.read<HabitBloc>();
  switch (uri.host) {
    case 'complete':
      final habitId = uri.queryParameters['habitId'];
      final actionId = uri.queryParameters['actionId'];
      if (habitId == null || actionId == null) {
        throw const FormatException('FLUX widget completion data is missing.');
      }
      await bloc.applyWidgetCompletion(habitId, actionId);
      break;
    case 'refresh':
      bloc.add(GetHabit());
      break;
    default:
      throw FormatException('Unknown FLUX widget action: ${uri.host}');
  }
}

Future<void> _drainPendingWidgetInteractions() async {
  for (final uri in _pendingWidgetInteractions.toList()) {
    await _handleWidgetInteraction(uri);
  }
  _pendingWidgetInteractions.clear();
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await registerHomeWidgetInteractions();
  await LocalStorageRepository().init();
  await Hive.initFlutter();
  Hive.registerAdapter(HabitReminderAdapter());
  Hive.registerAdapter(HabitAdapter());

  await Hive.openBox<Habit>('habits');
  await Hive.openBox<int>("heatmap");
  await Hive.openBox('settings');
  await Hive.openBox('habitLogs');

  try {
    await NotificationService.instance.initialize(
      onOpenHabit: (payload) => unawaited(_openHabit(payload)),
      onPendingActionsAvailable: _processPendingReminderActions,
    );
  } catch (error, stackTrace) {
    debugPrint('Notification initialization failed: $error');
    debugPrintStack(stackTrace: stackTrace);
  }
  runApp(
    MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => ThemeBloc()),
        BlocProvider(create: (_) => HabitBloc()..add(GetHabit())),
      ],
      child: MyApp(),
    ),
  );
  setHomeWidgetMainActionHandler(_handleWidgetInteraction);

  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_drainPendingWidgetInteractions());
    final pendingPayload = NotificationService.instance.takePendingTapPayload();
    if (pendingPayload != null) {
      unawaited(_openHabit(pendingPayload));
    }
    unawaited(_processPendingReminderActions());
  });
}

class MyApp extends StatelessWidget {
  MyApp({super.key});
  final bool? newuser = LocalStorageRepository.getBool("newuser") ?? true;

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ThemeBloc, ThemeState>(
      builder: (context, state) {
        return MultiBlocListener(
          listeners: [
            BlocListener<HabitBloc, HabitState>(
              listenWhen: (_, current) => current is HabitLoaded,
              listener: (context, state) {
                if (state is HabitLoaded) {
                  unawaited(
                    _syncHomeWidgets(
                      state,
                      isDark: context.read<ThemeBloc>().state is ThemeDark,
                    ),
                  );
                }
              },
            ),
            BlocListener<ThemeBloc, ThemeState>(
              listener: (context, _) {
                context.read<HabitBloc>().add(GetHabit());
              },
            ),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'FLUX',
            navigatorKey: appNavigatorKey,
            theme: state is ThemeDark
                ? AppTheme.darkTheme
                : AppTheme.lightTheme,
            home: newuser! ? WelcomePage() : Home(),
          ),
        );
      },
    );
  }

  Future<void> _syncHomeWidgets(
    HabitLoaded state, {
    required bool isDark,
  }) async {
    try {
      await syncHomeWidgets(state, isDark: isDark);
    } catch (error, stackTrace) {
      debugPrint('Could not refresh FLUX home widgets: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }
}
