import 'package:material_ui/material_ui.dart';

import 'bootstrap/app.dart';
import 'bootstrap/dependencies.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(CompositePomodoroApp(dependencies: AppDependencies.defaults()));
}
