// Goat Races relay.
//
// An Apple TV running Goat Races sits on a network guests' phones can't reach. It opens one
// WebSocket out to this Worker and keeps it open. A phone then asks this Worker for a page or an
// API call, the Worker hands the request down that socket, and the TV's answer comes back up it.
// Every decision (who may pick, which code is right) is still made on the TV. Nothing is stored
// here except a fingerprint of the key of the TV that owns each address.
//
// One address (hostname) is one venue: each gets its own Durable Object, named after the
// hostname, holding that venue's socket.
//
//   GET  /_tv      the Apple TV connects here (WebSocket, `Authorization: Bearer <its key>`)
//   *    anything else is passed to the TV as it came
//
// Down the socket:  { id, method, path, headers: { host, x-player?, x-access-code?, content-type? }, client, body }
// Back up it:       { id, status, contentType, headers: [[name, value]], body }
// Bodies are base64. "ping" is answered "pong" without waking the object.

import { DurableObject } from "cloudflare:workers";

/** The most a request may carry: what the Apple TV itself accepts. */
const MAX_BODY = 512 * 1024;
/** How long a phone waits for the TV before it is told to try again. */
const PATIENCE_MS = 8000;
/** Requests one venue may have in the air at once. */
const MAX_WAITING = 96;

/** Why the relay hangs up on a TV. Codes from the range kept for applications, which every runtime accepts. */
const CLOSE_REPLACED = 4000;
const CLOSE_NO_ANSWER = 4001;

/** Where a certificate authority looks, to see that a venue's own domain really leads here. */
const CERTIFICATE_PATHS = ["/.well-known/acme-challenge/", "/.well-known/pki-validation/"];

const METHODS = new Set(["GET", "POST", "PUT", "PATCH"]);
/** What a phone sent that the TV gets to see. */
const HEADERS_DOWN = ["x-player", "x-access-code", "content-type"];
/** What the TV sent that a phone gets to see. */
const HEADERS_UP = new Set([
  "content-security-policy",
  "x-frame-options",
  "content-disposition",
  "cache-control",
  "retry-after",
  "x-staff-pass",
]);

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    // On a venue's own domain (goats.example.com), Cloudflare gets that name's certificate by
    // answering a question asked under these paths. The answer is Cloudflare's to give, so the
    // request goes on past this Worker; it is never the TV's business.
    if (CERTIFICATE_PATHS.some((path) => url.pathname.startsWith(path))) {
      return borrowed(url.hostname) ? sorry(url.pathname, 404, "Nothing here.") : fetch(request);
    }

    const venue = env.VENUE.getByName(url.hostname.toLowerCase());

    if (url.pathname === "/_tv") {
      if (request.method !== "GET" || (request.headers.get("Upgrade") || "").toLowerCase() !== "websocket") {
        return sorry(url.pathname, 426, "This is where the Apple TV connects.");
      }
      return venue.fetch(request);
    }
    if (url.pathname.startsWith("/_")) return sorry(url.pathname, 404, "Nothing here.");
    if (!METHODS.has(request.method)) return sorry(url.pathname, 405, "Not that way.");

    const body = await read(request);
    if (body === null) return sorry(url.pathname, 413, "That's too much.");

    const headers = { host: url.host };
    for (const name of HEADERS_DOWN) {
      const value = request.headers.get(name);
      if (value !== null && value.length <= 256) headers[name] = value;
    }
    const reply = await venue.forward({
      method: request.method,
      path: url.pathname.slice(0, 2048),
      headers,
      client: request.headers.get("CF-Connecting-IP") || "unknown",
      body: toBase64(body),
    });

    if (reply.problem === "offline") {
      return sorry(url.pathname, 503, "The race screen isn't connected right now. Try again in a moment.", true);
    }
    if (reply.problem === "busy") return sorry(url.pathname, 503, "Busy. Try again in a moment.", true);
    if (reply.problem === "slow") return sorry(url.pathname, 504, "The race screen didn't answer. Try again.", true);
    return answer(reply);
  },
};

/** One venue: the socket to its Apple TV, and the requests waiting on that TV. */
export class Venue extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    /** id → { tv, settle }. In memory only: a request in the air keeps this object awake. */
    this.waiting = new Map();
    // The TV's keep-alive is answered without waking this object.
    this.ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  /** The Apple TV connecting. The first TV to reach an address owns it from then on. */
  async fetch(request) {
    const key = bearer(request);
    if (!key) return new Response("Send this Apple TV's key.", { status: 401 });
    const hash = await fingerprint(key);
    const generation = String(this.env.CLAIM_GENERATION || "1");
    const claim = await this.ctx.storage.get("claim");
    if (!claim || claim.generation !== generation) {
      await this.ctx.storage.put("claim", { hash, generation });
    } else if (claim.hash !== hash) {
      return new Response("This address is paired with another Apple TV.", { status: 403 });
    }

    // One TV, one socket: a reconnect replaces whatever was there.
    for (const old of this.ctx.getWebSockets()) {
      try {
        old.close(CLOSE_REPLACED, "Replaced by a newer connection.");
      } catch {
        // already gone
      }
    }
    const pair = new WebSocketPair();
    this.ctx.acceptWebSocket(pair[1]);
    return new Response(null, { status: 101, webSocket: pair[0] });
  }

  /** Hands one request to the TV and waits for its answer. */
  async forward(request) {
    const tv = this.ctx.getWebSockets().filter((socket) => socket.readyState === 1).pop();
    if (!tv) return { problem: "offline" };
    if (this.waiting.size >= MAX_WAITING) return { problem: "busy" };

    const id = crypto.randomUUID();
    const reply = new Promise((resolve) => {
      const timer = setTimeout(() => {
        this.waiting.delete(id);
        resolve({ problem: "slow" });
        // A TV that doesn't answer has most likely gone without saying so. Hang up, so the
        // next phones are told at once and don't each wait this long; a TV that is still
        // there notices and reconnects within seconds.
        try {
          tv.close(CLOSE_NO_ANSWER, "No answer.");
        } catch {
          // already gone
        }
        this.dropped(tv);
      }, PATIENCE_MS);
      this.waiting.set(id, {
        tv,
        settle: (result) => {
          clearTimeout(timer);
          this.waiting.delete(id);
          resolve(result);
        },
      });
    });
    try {
      tv.send(JSON.stringify({ id, ...request }));
    } catch {
      this.waiting.get(id)?.settle({ problem: "offline" });
    }
    return reply;
  }

  webSocketMessage(tv, message) {
    if (typeof message !== "string") return;
    let reply;
    try {
      reply = JSON.parse(message);
    } catch {
      return;
    }
    if (!reply || typeof reply.id !== "string") return;
    const entry = this.waiting.get(reply.id);
    if (!entry || entry.tv !== tv) return;
    entry.settle({
      status: reply.status,
      contentType: reply.contentType,
      headers: reply.headers,
      body: reply.body,
    });
  }

  webSocketClose(tv) {
    this.dropped(tv);
  }

  webSocketError(tv) {
    this.dropped(tv);
  }

  /** Whoever was waiting on a socket that has gone is told now, not after the timeout. */
  dropped(tv) {
    for (const entry of [...this.waiting.values()]) {
      if (entry.tv === tv) entry.settle({ problem: "offline" });
    }
  }
}

// What goes back to the phone

function answer(reply) {
  const status = Number.isInteger(reply.status) && reply.status >= 200 && reply.status <= 599 ? reply.status : 502;
  const headers = new Headers({
    "Content-Type": typeof reply.contentType === "string" ? reply.contentType : "application/octet-stream",
    "Cache-Control": "no-store",
  });
  if (Array.isArray(reply.headers)) {
    for (const pair of reply.headers) {
      if (!Array.isArray(pair) || typeof pair[0] !== "string" || typeof pair[1] !== "string") continue;
      if (HEADERS_UP.has(pair[0].toLowerCase())) headers.set(pair[0], pair[1]);
    }
  }
  secure(headers);
  let body;
  try {
    body = fromBase64(typeof reply.body === "string" ? reply.body : "");
  } catch {
    return new Response("The race screen sent something unreadable.", { status: 502 });
  }
  return new Response(body.length ? body : null, { status, headers });
}

/** A refusal from the relay itself, shaped like the TV's own: JSON for the API, a page otherwise. */
function sorry(path, status, message, retry = false) {
  const headers = new Headers({ "Cache-Control": "no-store" });
  if (retry) headers.set("Retry-After", "5");
  secure(headers);
  if (path.startsWith("/api/")) {
    headers.set("Content-Type", "application/json; charset=utf-8");
    return new Response(JSON.stringify({ error: message }), { status, headers });
  }
  headers.set("Content-Type", "text/html; charset=utf-8");
  headers.set("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'");
  const page = `<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">${retry ? '<meta http-equiv="refresh" content="5">' : ""}
<title>Goat Races</title>
<style>body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#10231b;color:#f4efe2;font:600 20px/1.4 system-ui,sans-serif;text-align:center}p{max-width:22em;padding:24px}</style>
</head><body><p>${escape(message)}</p></body></html>`;
  return new Response(page, { status, headers });
}

function secure(headers) {
  headers.set("Strict-Transport-Security", "max-age=31536000");
  headers.set("X-Content-Type-Options", "nosniff");
  headers.set("Referrer-Policy", "no-referrer");
}

function escape(text) {
  return text.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
}

// Small tools

/** The request's body, or null if it is more than the TV would take. */
async function read(request) {
  if (!request.body) return new Uint8Array(0);
  if (Number(request.headers.get("Content-Length") || 0) > MAX_BODY) return null;
  const reader = request.body.getReader();
  const parts = [];
  let size = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    size += value.length;
    if (size > MAX_BODY) {
      await reader.cancel();
      return null;
    }
    parts.push(value);
  }
  const whole = new Uint8Array(size);
  let at = 0;
  for (const part of parts) {
    whole.set(part, at);
    at += part.length;
  }
  return whole;
}

/** An address whose certificate isn't this Worker's concern: workers.dev, or a local rehearsal. */
function borrowed(hostname) {
  const name = hostname.toLowerCase();
  return name.endsWith(".workers.dev") || name === "localhost" || /^[0-9.]+$/.test(name) || name.includes(":");
}

function bearer(request) {
  const match = /^Bearer ([A-Za-z0-9_-]{32,128})$/.exec(request.headers.get("Authorization") || "");
  return match ? match[1] : null;
}

/** Only this is kept of a TV's key, so the stored value is no use to anyone who reads it. */
async function fingerprint(key) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(key));
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

function toBase64(bytes) {
  let text = "";
  for (let at = 0; at < bytes.length; at += 0x8000) {
    text += String.fromCharCode(...bytes.subarray(at, at + 0x8000));
  }
  return btoa(text);
}

function fromBase64(text) {
  const raw = atob(text);
  const bytes = new Uint8Array(raw.length);
  for (let at = 0; at < raw.length; at += 1) bytes[at] = raw.charCodeAt(at);
  return bytes;
}
