import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const String geminiApiKey = String.fromEnvironment('GEMINI_API_KEY');
List<Map<String, String>> appHistory = [];
String appLanguage = "English";

Future<void> saveHist() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('what_now_history', jsonEncode(appHistory));
}

class ResultPage extends StatefulWidget {
  final String input, category;
  final File? file;
  final String? mimeType;
  const ResultPage({required this.input, required this.category, this.file, this.mimeType, super.key});
  @override
  State<ResultPage> createState() => _ResState();
}

class _ResState extends State<ResultPage> {
  bool load = true;
  String resText = "";

  @override
  void initState() {
    super.initState();
    runAI();
  }

  Future<void> runAI() async {
    if (geminiApiKey.isEmpty) {
      setState(() { load = false; resText = "API Key Missing!"; });
      return;
    }
    try {
      final prompt = "You are WHAT NOW AI (with Scam Shield). Reply in $appLanguage language. Category: ${widget.category}. Analyze this and give:\n1. WHAT THIS IS\n2. RISK & SAFETY CHECK (Safe / Caution / Scam)\n3. WHAT TO DO NOW (1, 2, 3 steps)\n\nInput: ${widget.input}";
      List<Map<String, dynamic>> parts = [{"text": prompt}];
      if (widget.file != null && widget.mimeType != null) {
        parts.add({"inline_data": {"mime_type": widget.mimeType, "data": base64Encode(await widget.file!.readAsBytes())}});
      }
      final host = "generativelanguage" ".googleapis.com";
      final path = "/v1beta/models/" "gemini-2.5-flash:generateContent";
      final uri = Uri.https(host, path);
      final r = await http.post(
        uri,
        headers: {"Content-Type": "application/json", "x-goog-api-key": geminiApiKey},
        body: jsonEncode({"contents": [{"parts": parts}]}),
      );
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body);
        final txt = d['candidates']['content']['parts']['text'];
        setState(() { resText = txt; load = false; });
        appHistory.insert(0, {
          "title": widget.input.length > 40 ? "${widget.input.substring(0, 40)}..." : widget.input,
          "type": widget.category,
          "time": DateTime.now().toString().substring(0, 16),
          "content": txt,
        });
        await saveHist();
      } else {
        setState(() { load = false; resText = "AI Error (${r.statusCode}): ${r.body}"; });
      }
    } catch (e) {
      setState(() { load = false; resText = "Error: $e"; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: const Color(0xFF0A102E), title: Text(widget.category, style: const TextStyle(fontSize: 16))),
      backgroundColor: const Color(0xFF0A102E),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: load
            ? const Center(child: CircularProgressIndicator(color: Color(0xFF00D4FF)))
            : SingleChildScrollView(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: const Color(0xFF1C2340), borderRadius: BorderRadius.circular(16)),
                  child: SelectableText(resText, style: const TextStyle(fontSize: 15, height: 1.5)),
                ),
              ),
      ),
    );
  }
}

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});
  @override
  State<HistoryPage> createState() => _HistState();
}

class _HistState extends State<HistoryPage> {
  String s = "";
  @override
  Widget build(BuildContext context) {
    final list = appHistory.where((e) => s.isEmpty || e["title"]!.toLowerCase().contains(s.toLowerCase())).toList();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("History", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            TextField(
              onChanged: (v) => setState(() => s = v),
              decoration: InputDecoration(hintText: "Search history...", filled: true, fillColor: const Color(0xFF1C2340), border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: list.isEmpty
                  ? const Center(child: Text("No history yet", style: TextStyle(color: Colors.white54)))
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (c, i) => Card(
                        color: const Color(0xFF1C2340),
                        child: ListTile(
                          title: Text(list[i]["title"]!, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text("${list[i]["type"]} • ${list[i]["time"]}", style: const TextStyle(color: Colors.white54, fontSize: 12)),
                          onTap: () => showDialog(
                            context: context,
                            builder: (_) => AlertDialog(
                              backgroundColor: const Color(0xFF1C2340),
                              title: Text(list[i]["type"]!),
                              content: SingleChildScrollView(child: Text(list[i]["content"]!)),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
