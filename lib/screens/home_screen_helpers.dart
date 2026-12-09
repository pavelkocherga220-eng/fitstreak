part of 'home_screen.dart';

extension _HomeHelpers on _StreakHomeScreenState {
  String _formatTime(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}