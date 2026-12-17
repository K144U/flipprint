import 'package:material_ui/material_ui.dart';

import 'state/app_controller.dart';
import 'ui/screens/home_screen.dart';
import 'ui/theme/flipprint_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FlipPrintApp());
}

class FlipPrintApp extends StatefulWidget {
  const FlipPrintApp({super.key, this.controller});

  final FlipPrintController? controller;

  @override
  State<FlipPrintApp> createState() => _FlipPrintAppState();
}

class _FlipPrintAppState extends State<FlipPrintApp> {
  late final FlipPrintController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? FlipPrintController();
    _controller.initialize();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FlipPrint',
      debugShowCheckedModeBanner: false,
      theme: FlipPrintTheme.light(),
      darkTheme: FlipPrintTheme.dark(),
      themeMode: ThemeMode.system,
      home: HomeScreen(controller: _controller),
    );
  }
}
