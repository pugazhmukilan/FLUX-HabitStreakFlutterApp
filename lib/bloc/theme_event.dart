part of 'theme_bloc.dart';

@immutable
sealed class ThemeEvent {}

class ToggleTheme extends ThemeEvent {}

class SetTheme extends ThemeEvent {
  SetTheme(this.isLight);

  final bool isLight;
}
