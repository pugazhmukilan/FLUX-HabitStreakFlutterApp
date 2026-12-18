import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/services/home_widget_snapshot.dart';

const String _mainPortName = 'flux.home_widget.actions';

ReceivePort? _mainActionPort;
Future<void> Function(String uri)? _mainActionHandler;
final List<String> _queuedMainActions = [];
Future<void> _backgroundActionDrain = Future<void>.value();

Future<void> registerHomeWidgetInteractions() async {
  if (!Platform.isAndroid) {
    return;
  }
  await HomeWidget.registerInteractivityCallback(fluxWidgetBackgroundCallback);
  IsolateNameServer.removePortNameMapping(_mainPortName);
  final port = ReceivePort();
  _mainActionPort = port;
  if (!IsolateNameServer.registerPortWithName(port.sendPort, _mainPortName)) {
    throw StateError('Could not register the FLUX widget action port.');
  }
  port.listen((message) {
    if (message is String) {
      final handler = _mainActionHandler;
      if (handler == null) {
        _queuedMainActions.add(message);
      } else {
        unawaited(handler(message));
      }
    }
  });
}

void setHomeWidgetMainActionHandler(Future<void> Function(String uri) handler) {
  _mainActionHandler = handler;
  for (final uri in _queuedMainActions.toList()) {
    unawaited(handler(uri));
  }
  _queuedMainActions.clear();
}

@pragma('vm:entry-point')
Future<void> fluxWidgetBackgroundCallback(Uri? uri) async {
  if (uri == null) {
    return;
  }
  final mainIsolate = IsolateNameServer.lookupPortByName(_mainPortName);
  if (mainIsolate != null) {
    mainIsolate.send(uri.toString());
    return;
  }
  final result = _backgroundActionDrain.then(
    (_) => _runWidgetActionWithoutMainIsolate(uri),
  );
  _backgroundActionDrain = result.then<void>(
    (_) {},
    onError: (Object error, StackTrace stackTrace) {
      debugPrint('Could not apply a background widget action: $error');
      debugPrintStack(stackTrace: stackTrace);
    },
  );
  await result;
}

Future<void> _runWidgetActionWithoutMainIsolate(Uri uri) async {
  final action = uri.host;
  if (action != 'complete' && action != 'refresh') {
    throw FormatException('Unknown FLUX widget action: $action');
  }
  final habitId = uri.queryParameters['habitId'];
  final actionId = uri.queryParameters['actionId'];
  if (action == 'complete' &&
      (habitId == null ||
          !RegExp(r'^[a-f0-9]{32}$').hasMatch(habitId) ||
          actionId == null ||
          !RegExp(r'^[a-f0-9]{32}$').hasMatch(actionId))) {
    throw const FormatException('FLUX widget completion data is invalid.');
  }

  await Hive.initFlutter();
  Hive.registerAdapter(HabitReminderAdapter());
  Hive.registerAdapter(HabitAdapter());
  await Hive.openBox<Habit>('habits');
  await Hive.openBox<int>('heatmap');
  await Hive.openBox('settings');
  await Hive.openBox('habitLogs');

  final bloc = HabitBloc(resyncRemindersOnStart: false);
  try {
    if (action == 'complete') {
      await bloc.applyWidgetCompletion(habitId!, actionId!);
    } else {
      bloc.add(GetHabit());
      await bloc.stream.firstWhere((state) => state is HabitLoaded);
    }
    final state = bloc.state;
    if (state is HabitLoaded) {
      await syncHomeWidgets(state, renderHeatmap: false);
    } else {
      throw StateError('FLUX did not produce refreshed widget data.');
    }
  } finally {
    await bloc.close();
    await Hive.close();
  }
}

void disposeHomeWidgetInteractions() {
  _mainActionPort?.close();
  _mainActionPort = null;
  IsolateNameServer.removePortNameMapping(_mainPortName);
}
