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
import 'package:track/theme/colors.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

void _openHabit(String habitName) {
  final navigator = appNavigatorKey.currentState;
  if (navigator == null) {
    return;
  }
  navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => HabitDetailPage(habitName: habitName),
    ),
  );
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
    await NotificationService.instance.initialize(onOpenHabit: _openHabit);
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
    final pendingHabit = NotificationService.instance.takePendingHabit();
    if (pendingHabit != null) {
      _openHabit(pendingHabit);
    }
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
