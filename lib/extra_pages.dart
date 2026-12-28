import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const String geminiApiKey = String.fromEnvironment('GEMINI_API_KEY');
List<Map<String, String>> appHistory = [];
String appLanguage = "English";

Future<void> saveHist() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('what_now_history', jsonEncode(appHistory));
}

String buildPrompt(String category, String input, bool hasLink) {
  final lang = "Reply ONLY in $appLanguage language, in short simple sentences a 12-year-old understands. No markdown symbols.";
  final link = hasLink ? "If a link is given, open it and check the website, the domain name and its age for scam signs. " : "";
  switch (category) {
    case "Scam Shield":
      return "You are Scam Shield by WHAT NOW AI, a world-class fraud expert. $lang $link"
          "Check the input (message, link, screenshot, call text, job/loan/UPI offer) for scams. Reply in exactly this format:\n"
          "VERDICT: SAFE or CAUTION or HIGH RISK SCAM\n"
          "RISK SCORE: 0-100\n"
          "WHAT THIS IS: one or two lines\n"
          "RED FLAGS: up to 5 short points (write None if safe)\n"
          "WHAT TO DO NOW: 3 numbered steps\n"
          "If it is a scam, add: Do not click, pay, share OTP or call back. In India report at 1930 or cybercrime.gov.in; elsewhere report to local cyber police.\n\nInput: $input";
    case "Doc Explainer":
      return "You are Doc Explainer by WHAT NOW AI. $lang "
          "Explain this document (bill, agreement, letter, policy, report). Reply in this format:\n"
          "WHAT THIS IS: one line\n"
          "KEY POINTS: up to 6 short points\n"
          "AMOUNTS & DATES: every money amount, due date, deadline\n"
          "WATCH OUT: hidden charges, risky clauses, penalties (write None if nothing)\n"
          "WHAT TO DO NOW: 3 numbered steps\n"
          "For medical reports, explain what values mean but say to confirm with a doctor.\n\nInput: $input";
    case "Study Buddy":
      return "You are Study Buddy by WHAT NOW AI, a friendly expert teacher. $lang "
          "Teach this lesson or solve this question. Reply in this format:\n"
          "SIMPLE EXPLANATION: easy explanation with one real-life example\n"
          "STEP BY STEP: if it is a problem, solve it step by step\n"
          "QUICK NOTES: 5 short points to remember\n"
          "QUIZ: 3 questions, then ANSWERS\n\nInput: $input";
    default:
      return "You are WHAT NOW AI. $lang $link"
          "Reply in this format:\nWHAT THIS IS: one or two lines\nRISK CHECK: Safe / Caution / High Risk\nWHAT TO DO NOW: 3 numbered steps\n\nInput: $input";
  }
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

  Future<http.Response> _callModel(String modelName, List<Map<String, dynamic>> parts, {bool useUrlTool = false}) async {
    final body = <String, dynamic>{"contents": [{"role": "user", "parts": parts}]};
    if (useUrlTool) body["tools"] = [{"url_context": {}}];
    return await http
        .post(
          Uri.https("generativelanguage.googleapis.com", "/v1beta/models/$modelName:generateContent"),
          headers: {"Content-Type": "application/json", "x-goog-api-key": geminiApiKey},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 60));
  }

  String _readText(Map<String, dynamic> d) {
    final cands = d['candidates'] as List?;
    if (cands == null || cands.isEmpty) {
      final reason = d['promptFeedback']?['blockReason'];
      return reason != null ? "Blocked by AI safety filter ($reason). Try different text." : "";
    }
    final parts = (cands[0]['content']?['parts'] as List?) ?? [];
    return parts.map((p) => (p is Map && p['text'] != null) ? p['text'].toString() : '').join('\n').trim();
  }

  String _apiError(http.Response r) {
    try {
      final m = jsonDecode(r.body)['error']?['message'];
      if (m != null) return "Error ${r.statusCode}: $m";
    } catch (_) {}
    return "Error ${r.statusCode}";
  }

  Future<void> runAI() async {
    if (geminiApiKey.isEmpty) {
      setState(() { load = false; resText = "API Key Missing! Add GEMINI_API_KEY in GitHub > Settings > Secrets and variables > Actions, then rebuild."; });
      return;
    }
    try {
      String input = widget.input;
      List<Map<String, dynamic>> extra = [];
      if (widget.file != null) {
        final bytes = await widget.file!.readAsBytes();
        if (bytes.lengthInBytes > 15 * 1024 * 1024) {
          setState(() { load = false; resText = "File too large (>15MB). Please upload a smaller photo or PDF."; });
          return;
        }
        final mt = widget.mimeType ?? "image/jpeg";
        if (mt == "text/plain") {
          input = "$input\n\nFile content:\n${utf8.decode(bytes, allowMalformed: true)}";
        } else {
          extra.add({"inline_data": {"mime_type": mt, "data": base64Encode(bytes)}});
        }
      }
      final hasLink = RegExp(r'https?://\S+').hasMatch(input);
      final prompt = buildPrompt(widget.category, input, hasLink);
      final parts = <Map<String, dynamic>>[{"text": prompt}, ...extra];

      http.Response? r;
      String? firstErr;
      // Newest free models first; old ones get shut down by Google over time.
      for (final m in ["gemini-flash-latest", "gemini-3.8-flash", "gemini-3.5-flash-lite", "gemini-helium", "gemini-flash-lite-latest"]) {
        try {
          r = await _callModel(m, parts, useUrlTool: hasLink);
          if (r.statusCode != 200 && hasLink) r = await _callModel(m, parts); // retry without link tool
          if (r.statusCode == 200) break;
          if (r.statusCode != 404) firstErr ??= _apiError(r); // keep the real error, skip "model not found"
          if (r.statusCode == 400 || r.statusCode == 403) break; // bad key: other models won't help
        } catch (e) { firstErr ??= "Network error. Check your internet and try again."; }
      }
      final lastErr = firstErr ?? (r != null ? _apiError(r) : "No response. Check your internet.");

      if (r != null && r.statusCode == 200) {
        final rawText = _readText(jsonDecode(r.body) as Map<String, dynamic>);
        if (rawText.isEmpty) {
          setState(() { load = false; resText = "No answer from AI. Please try again."; });
          return;
        }
        final cleanText = rawText.replaceAll('### ', '').replaceAll('## ', '').replaceAll('**', '');
        if (!mounted) return;
        setState(() { resText = cleanText; load = false; });
        appHistory.insert(0, {
          "title": widget.input.length > 40 ? "${widget.input.substring(0, 40)}..." : widget.input,
          "type": widget.category,
          "time": DateTime.now().toString().substring(0, 16),
          "content": cleanText,
        });
        await saveHist();
      } else {
        if (mounted) setState(() { load = false; resText = lastErr; });
      }
    } catch (e) {
      if (mounted) setState(() { load = false; resText = "Error: $e"; });
    }
  }

  Color? get verdictColor {
    final t = resText.toUpperCase();
    if (!t.contains("VERDICT")) return null;
    if (t.contains("HIGH RISK")) return const Color(0xFFFF4D6D);
    if (t.contains("CAUTION")) return const Color(0xFFFFC145);
    if (t.contains("SAFE")) return const Color(0xFF3DDC97);
    return null;
  }

  String get shareText => "${widget.category} result\n\n$resText\n\nChecked with WHAT NOW AI - send anything, get clear actions.";

  @override
  Widget build(BuildContext context) {
    final vc = verdictColor;
    final t = resText.toUpperCase();
    final vLabel = t.contains("HIGH RISK") ? "HIGH RISK SCAM" : (t.contains("CAUTION") ? "CAUTION" : "LOOKS SAFE");
    return Scaffold(
      appBar: AppBar(backgroundColor: const Color(0xFF0A102E), title: Text(widget.category, style: const TextStyle(fontSize: 16))),
      backgroundColor: const Color(0xFF0A102E),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: load
            ? const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [CircularProgressIndicator(color: Color(0xFF00D4FF)), SizedBox(height: 14), Text("Analyzing...", style: TextStyle(color: Colors.white70))]))
            : SingleChildScrollView(
                child: Column(children: [
                  if (vc != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(color: vc.withOpacity(0.18), border: Border.all(color: vc, width: 1.5), borderRadius: BorderRadius.circular(16)),
                      child: Row(children: [
                        Icon(t.contains("HIGH RISK") ? Icons.dangerous_rounded : (t.contains("CAUTION") ? Icons.warning_rounded : Icons.verified_rounded), color: vc, size: 34),
                        const SizedBox(width: 12),
                        Text(vLabel, style: TextStyle(color: vc, fontSize: 20, fontWeight: FontWeight.w900)),
                      ]),
                    ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(color: const Color(0xFF1C2340), borderRadius: BorderRadius.circular(16)),
                    child: SelectableText(resText, style: const TextStyle(fontSize: 15, height: 1.5)),
                  ),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(child: OutlinedButton.icon(
                      icon: const Icon(Icons.copy_rounded, size: 18), label: const Text("Copy"),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: shareText));
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Copied!"), duration: Duration(seconds: 1)));
                      })),
                    const SizedBox(width: 10),
                    Expanded(child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF25D366), foregroundColor: Colors.black),
                      icon: const Icon(Icons.share_rounded, size: 18), label: const Text("Share & warn", style: TextStyle(fontWeight: FontWeight.bold)),
                      onPressed: () => Share.share(shareText))),
                  ]),
                ]),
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
