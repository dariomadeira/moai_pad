import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moai_pad/screens/pad_home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const MoaiPadApp());
}

class MoaiPadApp extends StatelessWidget {
  const MoaiPadApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Moai Pad',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF4F7CFF),
        useMaterial3: true,
      ),
      home: const PadHomeScreen(),
    );
  }
}
