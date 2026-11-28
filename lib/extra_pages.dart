import 'dart:async';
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

  Future<http.Response> _callModel(String modelName, List<Map<String, dynamic>> parts) async {
    final host = "generativelanguage" ".googleapis.com";
    final path = "/v1beta/models/$modelName:generateContent";
    return await http
        .post(
          Uri.https(host, path),
          headers: {"Content-Type": "application/json", "x-goog-api-key": geminiApiKey},
          body: jsonEncode({"contents": [{"parts": parts}]}),
        )
        .timeout(const Duration(seconds: 25));
  }

  Future<void> runAI() async {
    if (geminiApiKey.isEmpty) {
      setState(() { load = false; resText = "API Key Missing!"; });
      return;
    }
    try {
      final prompt = "You are WHAT NOW AI (with Scam Shield). Reply in $appLanguage language. Category: ${widget.category}. Be concise, clear, and give:\n1. WHAT THIS IS\n2. RISK & SAFETY CHECK (Safe / Caution / High Risk Scam)\n3. WHAT TO DO NOW (1, 2, 3 Action Steps)\n\nInput: ${widget.input}";
      List<Map<String, dynamic>> parts = [{"text": prompt}];
      if (widget.file != null && widget.mimeType != null) {
        final bytes = await widget.file!.readAsBytes();
        if (bytes.lengthInBytes > 4 * 1024 * 1024) {
          setState(() { load = false; resText = "File too large (>4MB). Please upload a smaller photo or PDF."; });
          return;
        }
        parts.add({"inline_data": {"mime_type": widget.mimeType, "data": base64Encode(bytes)}});
      }

      http.Response? r;
      final models = ["gemini-2.5-flash", "gemini-3.8-flash"];
      for (final m in models) {
        try {
          r = await _callModel(m, parts);
          if (r.statusCode == 200) break;
        } catch (_) {}
      }

      if (r != null && r.statusCode == 200) {
        final d = jsonDecode(r.body);
        final rawText = d['candidates']['content']['parts']['text'] as String;
        final cleanText = rawText.replaceAll('### ', '').replaceAll('**', '');
        setState(() { resText = cleanText; load = false; });
        appHistory.insert(0, {
          "title": widget.input.length > 40 ? "${widget.input.substring(0, 40)}..." : widget.input,
          "type": widget.category,
          "time": DateTime.now().toString().substring(0, 16),
          "content": cleanText,
        });
        await saveHist();
      } else {
        setState(() { load = false; resText = "Server busy (${r?.statusCode ?? 'Timeout'}). Please tap Back and try again."; });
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
            ? const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [CircularProgressIndicator(color: Color(0xFF00D4FF)), SizedBox(height: 14), Text("Analyzing fast (3-5 sec)...", style: TextStyle(color: Colors.white70))]))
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
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text("History", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              if (appHistory.isNotEmpty)
                IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent), onPressed: () async {
                  appHistory.clear();
                  await saveHist();
                  setState(() {});
                })
            ]),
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
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(
                            backgroundColor: const Color(0xFF0A102E),
                            appBar: AppBar(backgroundColor: const Color(0xFF0A102E), title: Text(list[i]["type"]!)),
                            body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: SelectableText(list[i]["content"]!, style: const TextStyle(fontSize: 15, height: 1.5))),
                          ))),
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
