import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'extra_pages.dart';
import 'settings_page.dart';

bool firebaseReady = false;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp();
    firebaseReady = true;
  } catch (_) {
    firebaseReady = false;
  }
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('what_now_history');
  if (raw != null) appHistory = (jsonDecode(raw) as List).map((e) => Map<String, String>.from(e)).toList();
  appLanguage = prefs.getString('app_lang') ?? "English";
  runApp(const WhatNowAI());
}

class WhatNowAI extends StatelessWidget {
  const WhatNowAI({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'WHAT NOW AI',
    theme: ThemeData.dark(useMaterial3: true).copyWith(scaffoldBackgroundColor: const Color(0xFF0A102E)),
    home: const SplashScreen(),
  );
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashState();
}
class _SplashState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      User? user;
      if (firebaseReady) {
        try { user = FirebaseAuth.instance.currentUser; } catch (_) {}
      }
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => user != null ? MainScaffold(userName: user.displayName ?? user.email ?? "User") : const LoginScreen()));
    });
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF0A102E),
    body: Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      ClipRRect(borderRadius: BorderRadius.circular(28), child: Image.asset('assets/icon.png', width: 120, height: 120, fit: BoxFit.cover)),
      const SizedBox(height: 20),
      const Text("WHAT NOW AI", style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
      const SizedBox(height: 6),
      const Text("Send anything. Get clear actions.", style: TextStyle(color: Colors.white54)),
      const SizedBox(height: 30),
      const CircularProgressIndicator(color: Color(0xFF00D4FF), strokeWidth: 3),
    ])),
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginState();
}
class _LoginState extends State<LoginScreen> {
  bool loading = false;

  Future<void> googleSignIn() async {
    setState(() => loading = true);
    try {
      final gUser = await GoogleSignIn().signIn();
      if (gUser == null) { setState(() => loading = false); return; }
      if (firebaseReady) {
        final gAuth = await gUser.authentication;
        final cred = GoogleAuthProvider.credential(accessToken: gAuth.accessToken, idToken: gAuth.idToken);
        await FirebaseAuth.instance.signInWithCredential(cred);
      }
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => MainScaffold(userName: gUser.displayName ?? "Google User")));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Google Sign-In: $e")));
    }
    if (mounted) setState(() => loading = false);
  }

  void showEmailDialog() {
    final emailC = TextEditingController();
    final passC = TextEditingController();
    showDialog(context: context, builder: (_) => AlertDialog(
      backgroundColor: const Color(0xFF1C2340),
      title: const Text("Email Sign In"),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: emailC, decoration: const InputDecoration(hintText: "Email")),
        TextField(controller: passC, obscureText: true, decoration: const InputDecoration(hintText: "Password")),
      ]),
      actions: [
        ElevatedButton(onPressed: () async {
          if (emailC.text.trim().isEmpty) return;
          Navigator.pop(context);
          setState(() => loading = true);
          if (firebaseReady) {
            try {
              await FirebaseAuth.instance.signInWithEmailAndPassword(email: emailC.text.trim(), password: passC.text.trim());
            } catch (_) {
              try {
                await FirebaseAuth.instance.createUserWithEmailAndPassword(email: emailC.text.trim(), password: passC.text.trim());
              } catch (_) {}
            }
          }
          if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => MainScaffold(userName: emailC.text.trim().split('@')[0])));
          if (mounted) setState(() => loading = false);
        }, child: const Text("Continue")),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF0A102E),
    body: SafeArea(child: Padding(padding: const EdgeInsets.all(24), child: Column(children: [
      const SizedBox(height: 10),
      ClipRRect(borderRadius: BorderRadius.circular(22), child: Image.asset('assets/icon.png', width: 80, height: 80, fit: BoxFit.cover)),
      const SizedBox(height: 12),
      const Text("WHAT NOW AI", style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
      const Text("Send anything.\nGet clear actions.", textAlign: TextAlign.center, style: TextStyle(color: Colors.white54, fontSize: 13)),
      const Spacer(),
      const Align(alignment: Alignment.centerLeft, child: Text("Welcome Back!", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold))),
      const Align(alignment: Alignment.centerLeft, child: Text("Sign in to continue", style: TextStyle(color: Colors.white54))),
      const SizedBox(height: 18),
      if (loading) const CircularProgressIndicator(color: Color(0xFF00D4FF)) else ...[
        _btn(true, "Continue with Google", googleSignIn),
        const SizedBox(height: 10),
        _btn(false, "Continue with Email", showEmailDialog),
        const SizedBox(height: 10),
        _btn(false, "Continue as Guest", () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const MainScaffold(userName: "Guest")))),
      ],
    ]))),
  );
  Widget _btn(bool w, String t, VoidCallback tap) => SizedBox(width: double.infinity, height: 50, child: ElevatedButton(onPressed: tap, style: ElevatedButton.styleFrom(backgroundColor: w ? Colors.white : const Color(0xFF1C2340), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))), child: Text(t, style: TextStyle(color: w ? Colors.black : Colors.white, fontWeight: FontWeight.w600))));
}

class MainScaffold extends StatefulWidget {
  final String userName;
  const MainScaffold({required this.userName, super.key});
  @override
  State<MainScaffold> createState() => _MainState();
}
class _MainState extends State<MainScaffold> {
  int idx = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF0A102E),
    body: [HomePage(userName: widget.userName), const HistoryPage(), SettingsPage(userName: widget.userName)][idx],
    bottomNavigationBar: BottomNavigationBar(currentIndex: idx, onTap: (i) => setState(() => idx = i), backgroundColor: const Color(0xFF111940), selectedItemColor: const Color(0xFF00D4FF), unselectedItemColor: Colors.white38, items: const [
      BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: "Home"),
      BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: "History"),
      BottomNavigationBarItem(icon: Icon(Icons.settings_rounded), label: "Settings")
    ]),
  );
}

class HomePage extends StatefulWidget {
  final String userName;
  const HomePage({required this.userName, super.key});
  @override
  State<HomePage> createState() => _HomeState();
}
class _HomeState extends State<HomePage> {
  final ctrl = TextEditingController();
  File? file;
  String? fileName, mime, cat = "General";
  bool listening = false;
  final stt.SpeechToText speech = stt.SpeechToText();

  Future<void> doPaste() async {
    final d = await Clipboard.getData('text/plain');
    if (d?.text != null && d!.text!.isNotEmpty) setState(() => ctrl.text = d.text!);
  }

  Future<void> pickPhoto() async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (img != null) setState(() { file = File(img.path); fileName = img.name; mime = "image/jpeg"; });
  }

  Future<void> pickDoc() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'txt', 'jpg', 'png']);
    if (res != null && res.files.single.path != null) {
      final ext = res.files.single.extension?.toLowerCase() ?? 'pdf';
      setState(() { file = File(res.files.single.path!); fileName = res.files.single.name; mime = ext == 'pdf' ? 'application/pdf' : 'image/jpeg'; });
    }
  }

  Future<void> toggleVoice() async {
    if (!listening) {
      if (!(await Permission.microphone.request()).isGranted) return;
      if (await speech.initialize()) {
        setState(() => listening = true);
        speech.listen(onResult: (v) => setState(() => ctrl.text = v.recognizedWords));
      }
    } else {
      setState(() => listening = false);
      speech.stop();
    }
  }

  void whatNow() {
    if (ctrl.text.trim().isEmpty && file == null) return;

