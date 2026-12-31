// WHAT NOW AI - Gemini proxy on Cloudflare Workers (free plan).
// The Gemini key lives only here, as a Worker secret. The app never sees it.
// Limits: per-IP rate limit + a daily total cap so nobody can burn the free quota.

const ALLOWED_MODEL = /^gemini-[a-z0-9.\-]+$/;
const MAX_BODY = 20 * 1024 * 1024; // 20 MB (photos / PDFs)

function json(obj, status = 200) {
  return new Response(JSON.stringify(obj), { status, headers: { "content-type": "application/json" } });
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (req.method === "GET" && url.pathname === "/") return json({ ok: true, app: "WHAT NOW AI proxy" });
    if (req.method !== "POST") return json({ error: { message: "POST only" } }, 405);
    // One-time setup: store the Gemini key in KV (only if empty, only with the setup token).
    if (url.pathname === "/__setup") {
      if (!env.SETUP_TOKEN || req.headers.get("x-setup") !== env.SETUP_TOKEN) return json({ error: { message: "Forbidden" } }, 403);
      if (await env.USAGE.get("cfg:gemini")) return json({ error: { message: "Already set" } }, 409);
      const k = (await req.text()).trim();
      if (!k.startsWith("AIza") || k.length < 30) return json({ error: { message: "Bad key" } }, 400);
      await env.USAGE.put("cfg:gemini", k);
      return json({ ok: true });
    }
    if (req.headers.get("x-app") !== "what-now-ai") return json({ error: { message: "Forbidden" } }, 403);

    const m = url.pathname.match(/^\/v1beta\/models\/([^/:]+):generateContent$/);
    if (!m || !ALLOWED_MODEL.test(m[1])) return json({ error: { message: "Bad path" } }, 404);

    const len = Number(req.headers.get("content-length") || "0");
    if (len > MAX_BODY) return json({ error: { message: "File too large" } }, 413);

    // 1) Per-IP limit (Cloudflare rate limiting binding, if configured)
    const ip = req.headers.get("cf-connecting-ip") || "unknown";
    if (env.PER_IP) {
      const { success } = await env.PER_IP.limit({ key: ip });
      if (!success) return json({ error: { message: "Too many requests. Wait a minute and try again." } }, 429);
    }

    // 2) Daily total cap (KV counter, resets every UTC day)
    const limit = Number(env.DAILY_LIMIT || "800");
    if (env.USAGE) {
      const day = "count:" + new Date().toISOString().slice(0, 10);
      const used = Number((await env.USAGE.get(day)) || "0");
      if (used >= limit) return json({ error: { message: "Daily free limit reached. Please try again tomorrow." } }, 429);
      await env.USAGE.put(day, String(used + 1), { expirationTtl: 60 * 60 * 48 });
    }

    const key = env.GEMINI_API_KEY || (env.USAGE ? await env.USAGE.get("cfg:gemini") : null);
    if (!key) return json({ error: { message: "Server key missing" } }, 500);
    const upstream = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${m[1]}:generateContent`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-goog-api-key": key },
      body: req.body,
    });
    return new Response(upstream.body, { status: upstream.status, headers: { "content-type": "application/json" } });
  },
};
