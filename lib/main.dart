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
import 'package:track/theme/colors.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

final PendingReminderActionStore _pendingReminderActionStore =
    PendingReminderActionStore();
Future<void> _reminderActionDrain = Future<void>.value();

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

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
        BlocProvider(create: (_) => HabitBloc()),
      ],
      child: MyApp(),
    ),
  );

  WidgetsBinding.instance.addPostFrameCallback((_) {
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
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Flutter Demo',
          navigatorKey: appNavigatorKey,
          theme: state is ThemeDark ? AppTheme.darkTheme : AppTheme.lightTheme,

          home: newuser! ? WelcomePage() : Home(),
        );
      },
    );
  }
}
