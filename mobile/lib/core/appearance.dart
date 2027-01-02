import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Appearance extends ChangeNotifier {
  ThemeMode mode = ThemeMode.light;
  Future<void> load() async {
    final name = (await SharedPreferences.getInstance()).getString(
      'nearby.appearance',
    );
    mode = ThemeMode.values.firstWhere(
      (v) => v.name == name,
      orElse: () => ThemeMode.light,
    );
    notifyListeners();
  }

  Future<void> set(ThemeMode value) async {
    mode = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(
      'nearby.appearance',
      value.name,
    );
  }
}
