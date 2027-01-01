import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'result_view.dart';
import 'chat_page.dart';
import 'action_card.dart';
import 'package:flutter_tts/flutter_tts.dart';

// AI calls go through our Cloudflare proxy. The Gemini key lives only on the server, never in the app.
const String proxyHost = 'what-now-ai-proxy.kiranapps.workers.dev';
List<Map<String, String>> appHistory = [];
String appLanguage = "Auto";
final ValueNotifier<double> textScale = ValueNotifier<double>(1.0);

const List<String> languageOptions = [
  "Auto", "English", "Telugu", "Telugu (English letters)", "Hindi", "Tamil",
  "Kannada", "Malayalam", "Marathi", "Bengali", "Gujarati", "Urdu",
];

Future<void> saveHist() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('what_now_history', jsonEncode(appHistory));
}

String langRule() {
  const keep = "Keep the section headings in English capitals exactly as given; write everything else in the reply language.";
  if (appLanguage == "Auto" || appLanguage.isEmpty) {
    return "LANGUAGE: Reply in the SAME language and script the user writes in. "
        "If the user writes Telugu (or Hindi, Tamil...) using English letters, like 'idhi safe aa', reply in that language using English letters. "
        "If they write in Telugu script, reply in Telugu script. If there is only a file or image and no text, reply in English. $keep";
  }
  if (appLanguage == "Telugu (English letters)") {
    return "LANGUAGE: Reply in Telugu written in English letters (like 'idhi safe kaadu, link click cheyyakandi'). $keep";
  }
  return "LANGUAGE: Reply only in $appLanguage. $keep";
}

const String qualityRule = "STYLE: Professional, clear and simple. Short sentences. Plain text only: no markdown, no ** or #. "
    "Be accurate. If you are not sure, say so clearly. Never invent facts, numbers, phone numbers, laws or websites. "
    "For money, legal or health matters, tell the user to confirm with an official source or a professional before acting.";

const String howRule = "HOW TO DO IT must give exact, practical steps (which app, which button, which number or website), not general advice.";

String buildPrompt(String category, String input, bool hasLink) {
  final lang = langRule();
  final link = hasLink ? "A link is given: open it and check the website, domain name and its age for scam signs. " : "";
  switch (category) {
    case "Scam Shield":
      return "You are Scam Shield by WHAT NOW AI, an expert in fraud and cyber safety in India. $lang $qualityRule $link"
          "Check the input (message, link, screenshot, call text, job/loan/UPI offer, app) for scams. Reply in exactly this format and nothing else:\n"
          "RISK: DANGER or SUSPICIOUS or NO WARNING SIGNS FOUND\n"
          "REASON: exactly 2 short lines with the main reason, written in the reply language\n"
          "NEXT STEPS: exactly 3 numbered short steps to do now (exact app, button, number or website), written in the reply language\n"
          "RULES: Never say 100% safe, guaranteed, or definitely safe. If you see no red flags, use NO WARNING SIGNS FOUND and still remind them to stay careful. "
          "If you are unsure, use SUSPICIOUS. If it looks like a scam, the steps must include: do not click, pay, share OTP or call back; if money is lost call 1930 and report at cybercrime.gov.in. "
          "Do not invent any phone number or website except 1930 and cybercrime.gov.in. "
          "For DANGER, step 3 must always be: if money is lost, call 1930 at once and report at cybercrime.gov.in. "
          "Write the RISK line with exactly one of the three labels, spelled exactly. "
          "NORMAL MESSAGES: A personal chat, greeting, invitation, meeting notice, delivery update, OTP message that says do not share, or bank/UPI debit or credit alert that does not ask you to click a link, call back, pay, share OTP or install anything is NO WARNING SIGNS FOUND. "
          "Do not call a message fake without a clear red flag; for a debit alert you did not make, tell them to check in the official bank app and call the number on the back of their card.\n"
          "OFFICIAL SENDERS: If the message says it is from a government department, bank or big company, do not call it DANGER only because a link (for example Google Drive) cannot be opened. Use SUSPICIOUS, say the claim must be checked on the official website or verified WhatsApp channel, and never ask the user to pay or scan a QR without checking. "
          "KNOWN SCAM PATTERNS (festival and New Year season, police warnings): treat these as DANGER and name the pattern in REASON: "
          "1) a .apk file or 'install this app' sent on WhatsApp/SMS as a greeting, gift, wedding card, bill, challan or bank KYC; "
          "2) a QR code to scan to 'receive' money, a gift or cashback (scanning a QR only sends money, never receives it); "
          "3) party, event, hotel or pub tickets/bookings with big discounts paid by UPI to a person, or via links on Instagram/WhatsApp instead of the official site or app; "
          "4) 'New Year gift', free recharge, free data, lucky draw or coupon links asking to share or fill details.\n\nInput: $input";
    case "Doc Explainer":
      return "You are Doc Explainer by WHAT NOW AI, an expert at reading bills, agreements, letters, policies and reports. $lang $qualityRule "
          "Explain this document. Reply in exactly this format:\n"
          "WHAT THIS IS: one line\n"
          "VERDICT: SAFE or CAUTION or HIGH RISK (is it safe to sign, pay or accept?)\n"
          "KEY POINTS: up to 6 short points\n"
          "AMOUNTS & DATES: every money amount, due date and deadline (write None if none)\n"
          "WATCH OUT: hidden charges, risky clauses, penalties (write None if nothing)\n"
          "WHAT TO DO NOW: 3 numbered steps\n"
          "HOW TO DO IT: exact steps for each action above\n"
          "$howRule For medical reports, explain what the values mean but say clearly to confirm with a doctor.\n\nInput: $input";
    case "Study Buddy":
      return "You are Study Buddy by WHAT NOW AI, a friendly expert teacher. $lang $qualityRule "
          "Teach this lesson or solve this question. Reply in exactly this format:\n"
          "SIMPLE EXPLANATION: easy explanation with one real-life example\n"
          "STEP BY STEP: if it is a problem, solve it step by step and give the final answer\n"
          "QUICK NOTES: 5 short points to remember\n"
          "QUIZ: 3 questions, then ANSWERS\n"
          "NEXT STEP: what to study or practise next\n\nInput: $input";
    default:
      return "You are WHAT NOW AI. $lang $qualityRule $link"
          "Reply in this format:\nWHAT THIS IS: one or two lines\nVERDICT: SAFE or CAUTION or HIGH RISK\nWHAT TO DO NOW: 3 numbered steps\nHOW TO DO IT: exact steps\n\nInput: $input";
  }
}

const String chatSystem = "You are WHAT NOW AI, a smart, friendly and professional AI assistant, like ChatGPT or Gemini. "
    "You help with anything: general questions, advice, study, money, jobs, documents, agreements, scams, history, technology, health information and everyday problems. "
    "Talk naturally, like a real chat, and remember earlier messages in this conversation. "
    "For greetings or casual chat, reply briefly and naturally. "
    "When the user has a problem, a decision, or something that could be risky, answer in this order: "
    "first the direct answer in 1-3 lines; then 'Safe / Caution / Risk:' with one reason when safety matters; "
    "then 'What to do:' as numbered steps; then 'How to do it:' with exact practical steps (which app, button, number or website). "
    "IMPORTANT: write these headings in the reply language too. Telugu script: 'సురక్షితమా?', 'ఇప్పుడు ఏం చేయాలి', 'ఎలా చేయాలి'. Telugu in English letters: 'Safe aa?', 'Ippudu em cheyyali', 'Ela cheyyali'. Hindi: 'सुरक्षित है?', 'अब क्या करें', 'कैसे करें'. "
    "For scams in India mention 1930 and cybercrime.gov.in. "
    "CONSISTENCY: For scam or safety checks use only these levels: Danger, Suspicious, No warning signs found (never say 100% safe). "
    "If you already gave a risk level earlier in this chat, keep the same level unless the user gives new information, and say why if you change it. "
    "Never write English capital headings like RISK: or NEXT STEPS: in chat; write headings in the reply language. ";

String chatSystemPrompt() => "$chatSystem ${langRule()} $qualityRule";

// Fast models first (about 2 seconds). Bigger models only as backup.
const List<String> geminiModels = ["gemini-3.5-flash-lite", "gemini-flash-lite-latest", "gemini-flash-latest", "gemini-3.8-flash"];

class AiReply {
  final bool ok;
  final String text;
  AiReply(this.ok, this.text);
}

String _apiErr(http.Response r) {
  try {
    final m = jsonDecode(r.body)['error']?['message'];
    if (m != null) return "Error ${r.statusCode}: $m";
  } catch (_) {}
  return "Error ${r.statusCode}";
}

String _readAiText(Map<String, dynamic> d) {
  final cands = d['candidates'] as List?;
  if (cands == null || cands.isEmpty) {
    final reason = d['promptFeedback']?['blockReason'];
    return reason != null ? "Blocked by AI safety filter ($reason). Try different text." : "";
  }
  final parts = (cands[0]['content']?['parts'] as List?) ?? [];
  return parts.map((p) => (p is Map && p['text'] != null) ? p['text'].toString() : '').join('\n').trim();
}

String cleanAi(String t) => t.replaceAll('### ', '').replaceAll('## ', '').replaceAll('# ', '').replaceAll('**', '').replaceAll('__', '');

/// One call to Gemini with model fallback. contents = [{role, parts}].
Future<AiReply> askGemini(List<Map<String, dynamic>> contents, {String? system, bool useUrlTool = false}) async {
  Future<http.Response> call(String model, bool tool) {
    final body = <String, dynamic>{"contents": contents};
    if (system != null) body["system_instruction"] = {"parts": [{"text": system}]};
    if (tool) body["tools"] = [{"url_context": {}}];
    return http
        .post(Uri.https(proxyHost, "/v1beta/models/$model:generateContent"),
            headers: {"Content-Type": "application/json", "x-app": "what-now-ai"}, body: jsonEncode(body))
        .timeout(Duration(seconds: tool ? 20 : 25));
  }

  String? firstErr;
  for (final m in geminiModels) {
    try {
      http.Response r;
      try {
        r = await call(m, useUrlTool);
      } catch (_) {
        if (!useUrlTool) rethrow;
        r = http.Response("", 504); // link reading too slow: try again without it
      }
      if (r.statusCode != 200 && useUrlTool) r = await call(m, false);
      if (r.statusCode == 200) {
        final t = cleanAi(_readAiText(jsonDecode(r.body) as Map<String, dynamic>));
        if (t.isEmpty) return AiReply(false, "No answer from AI. Please try again.");
        return AiReply(true, t);
      }
      if (r.statusCode != 404) firstErr ??= _apiErr(r);
      if (r.statusCode == 400 || r.statusCode == 403 || r.statusCode == 429) break;
    } catch (_) {
      firstErr ??= "Network error. Check your internet and try again.";
    }
  }
  return AiReply(false, firstErr ?? "No response. Check your internet.");
}

/// Turns a picked file into Gemini parts. Returns null text + parts, or an error string.
Future<(String extraText, List<Map<String, dynamic>> parts, String? error)> fileToParts(File? f, String? mime) async {
  if (f == null) return ("", <Map<String, dynamic>>[], null);
  final bytes = await f.readAsBytes();
  if (bytes.lengthInBytes > 15 * 1024 * 1024) return ("", <Map<String, dynamic>>[], "File too large (>15MB). Please upload a smaller photo or PDF.");
  final mt = mime ?? "image/jpeg";
  if (mt == "text/plain") return ("\n\nFile content:\n${utf8.decode(bytes, allowMalformed: true)}", <Map<String, dynamic>>[], null);
  return ("", [{"inline_data": {"mime_type": mt, "data": base64Encode(bytes)}}], null);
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
  bool resOk = false;
  String resText = "";
  bool get isScam => widget.category == "Scam Shield";

  @override
  void initState() {
    super.initState();
    runAI();
  }

  Future<void> runAI() async {
    try {
      final (extraText, extra, err) = await fileToParts(widget.file, widget.mimeType);
      if (err != null) { setState(() { load = false; resOk = false; resText = err; }); return; }
      final input = widget.input + extraText;
      final hasLink = RegExp(r'https?://\S+').hasMatch(input);
      final prompt = buildPrompt(widget.category, input, hasLink);
      final res = await askGemini([{"role": "user", "parts": [{"text": prompt}, ...extra]}], useUrlTool: hasLink);
      if (!mounted) return;
      setState(() { resText = res.text; resOk = res.ok; load = false; });
      if (res.ok) {
        appHistory.insert(0, {
          "title": widget.input.length > 40 ? "${widget.input.substring(0, 40)}..." : widget.input,
          "type": widget.category,
          "time": DateTime.now().toString().substring(0, 16),
          "content": res.text,
        });
        await saveHist();
      }
    } catch (e) {
      if (mounted) setState(() { load = false; resOk = false; resText = "Error: $e"; });
    }
  }

  String get verdictLine {
    final m = RegExp(r'VERDICT\s*:\s*(.*)', caseSensitive: false).firstMatch(resText);
    return m == null ? "" : m.group(1)!.toUpperCase();
  }

  final FlutterTts tts = FlutterTts();
  bool speaking = false;

  Future<void> toggleSpeak() async {
    if (speaking) { await tts.stop(); setState(() => speaking = false); return; }
    final lang = detectLang(resText);
    final code = lang == "te" ? "te-IN" : (lang == "hi" ? "hi-IN" : "en-IN");
    try {
      await tts.setLanguage(code);
      await tts.setSpeechRate(0.45);
      tts.setCompletionHandler(() { if (mounted) setState(() => speaking = false); });
      setState(() => speaking = true);
      await tts.speak(isScam ? ScamView.from(resText, resOk).plain() : localizedPlain(resText));
    } catch (_) {
      if (mounted) {
        setState(() => speaking = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Read aloud isn't available. Install Google Text-to-Speech.")));
      }
    }
  }

  @override
  void dispose() { tts.stop(); super.dispose(); }

  String get shareText => "${widget.category}\n\n${isScam ? ScamView.from(resText, resOk).plain() : localizedPlain(resText)}\n\nChecked with WHAT NOW AI";

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: const Color(0xFF0A102E), title: Text(widget.category, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        actions: [if (!load) IconButton(tooltip: "Read aloud", icon: Icon(speaking ? Icons.stop_circle_rounded : Icons.volume_up_rounded, color: const Color(0xFF00D4FF)), onPressed: toggleSpeak)]),
      backgroundColor: const Color(0xFF0A102E),
      body: load
          ? const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              CircularProgressIndicator(color: Color(0xFF00D4FF)),
              SizedBox(height: 16),
              Text("Analyzing carefully...", style: TextStyle(color: Colors.white70)),
            ]))
          : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
              if (isScam)
                ActionCard(text: resText, input: widget.input, ok: resOk, onRetry: () { setState(() => load = true); runAI(); })
              else
                ResultBody(text: resText, category: widget.category),
              const SizedBox(height: 6),
              if (!isScam) Row(children: [
                Expanded(child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  icon: const Icon(Icons.copy_rounded, size: 18), label: const Text("Copy"),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: shareText));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Copied"), duration: Duration(seconds: 1)));
                  })),
                const SizedBox(width: 10),
                Expanded(child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48), backgroundColor: const Color(0xFF25D366), foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  icon: const Icon(Icons.share_rounded, size: 18), label: const Text("Share", style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () => Share.share(shareText))),
              ]),
              const SizedBox(height: 10),
              if (resOk) ElevatedButton.icon(
                style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: const Color(0xFF1EC8FF), foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                icon: const Icon(Icons.forum_rounded),
                label: Text(tr("follow", isScam ? ScamView.from(resText, resOk).lang : contentLang(resText)), style: const TextStyle(fontWeight: FontWeight.bold)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatPage(contextTitle: widget.input, contextAnswer: resText))),
              ),
            ]),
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
  IconData _typeIcon(String t) => t == "Scam Shield" ? Icons.shield_rounded : (t == "Doc Explainer" ? Icons.description_rounded : (t == "Study Buddy" ? Icons.school_rounded : Icons.forum_rounded));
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
                          leading: Icon(_typeIcon(list[i]["type"]!), color: const Color(0xFF00D4FF)),
                          onTap: () async {
                            final e = list[i];
                            if (e["type"] == "Chat") {
                              await Navigator.push(context, MaterialPageRoute(builder: (_) => ChatPage(restoreEntry: e)));
                            } else {
                              await Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(
                                backgroundColor: const Color(0xFF0A102E),
                                appBar: AppBar(backgroundColor: const Color(0xFF0A102E), title: Text(e["type"]!), actions: [
                                  IconButton(icon: const Icon(Icons.share_rounded), onPressed: () => Share.share("${e["type"]}\n\n${localizedPlain(e["content"]!)}\n\nChecked with WHAT NOW AI")),
                                ]),
                                body: ListView(padding: const EdgeInsets.all(16), children: [
                                  ResultBody(text: e["content"]!, category: e["type"]!),
                                  const SizedBox(height: 12),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: const Color(0xFF1EC8FF), foregroundColor: Colors.black),
                                    icon: const Icon(Icons.forum_rounded),
                                    label: Text(tr("follow", contentLang(e["content"]!)), style: const TextStyle(fontWeight: FontWeight.bold)),
                                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatPage(contextTitle: e["title"], contextAnswer: e["content"]))),
                                  ),
                                ]),
                              )));
                            }
                            if (mounted) setState(() {});
                          },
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
