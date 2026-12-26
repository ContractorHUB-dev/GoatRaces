// Runs the relay's real source (src/index.js) under Node, with no dependencies, by standing in
// for the few pieces of the Workers runtime it uses: Durable Objects, their storage, and
// hibernating WebSockets. Good for developing against the Apple TV simulator and for
// test/check.mjs. It is not the Workers runtime: `wrangler dev` is the closer rehearsal.

import { createHash } from "node:crypto";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import http from "node:http";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));

// The runtime's globals the source expects

class DurableObject {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env;
  }
}
globalThis.__relayDurableObject = DurableObject;

globalThis.WebSocketRequestResponsePair = class {
  constructor(request, response) {
    this.request = request;
    this.response = response;
  }
};

/** One end of a pair: index 0 goes back in the Response, index 1 is the one the object keeps. */
class Socket {
  readyState = 1;
  peer = null;
  /** Set once the HTTP upgrade is done: writes a frame to the real connection. */
  wire = null;
  send(text) {
    if (this.readyState !== 1) throw new Error("socket is not open");
    this.wire?.text(String(text));
  }
  close(code = 1000, reason = "") {
    if (this.readyState >= 2) return;
    this.readyState = 2;
    this.wire?.close(code, reason);
  }
}
globalThis.WebSocketPair = class {
  constructor() {
    this[0] = new Socket();
    this[1] = new Socket();
    this[0].peer = this[1];
    this[1].peer = this[0];
  }
};

// A Response may not have status 101 outside a Worker, so the upgrade is carried on the side.
const PlainResponse = globalThis.Response;
globalThis.Response = class extends PlainResponse {
  constructor(body, init = {}) {
    if (init.status === 101) {
      super(null, { status: 200 });
      this.upgrade = init.webSocket;
    } else {
      super(body, init);
    }
  }
};

// The source, with its one runtime import pointed at the stand-in above

async function load() {
  const source = readFileSync(join(here, "..", "src", "index.js"), "utf8").replace(
    'import { DurableObject } from "cloudflare:workers";',
    "const DurableObject = globalThis.__relayDurableObject;",
  );
  if (source.includes("cloudflare:workers")) throw new Error("the runtime import was not replaced");
  const built = join(mkdtempSync(join(tmpdir(), "goat-relay-")), "index.mjs");
  writeFileSync(built, source);
  return import(pathToFileURL(built).href);
}

/** Starts the relay on a local port. `env.CLAIM_GENERATION` may be changed while it runs. */
export async function start({ port = 8787, host = "127.0.0.1", env = {} } = {}) {
  const worker = await load();
  const objects = new Map();

  function object(name) {
    let entry = objects.get(name);
    if (entry) return entry;
    const stored = new Map();
    const sockets = new Set();
    const ctx = {
      autoResponse: null,
      storage: {
        get: async (key) => structuredClone(stored.get(key)),
        put: async (key, value) => void stored.set(key, structuredClone(value)),
      },
      acceptWebSocket: (socket) => sockets.add(socket),
      getWebSockets: () => [...sockets].filter((socket) => socket.readyState < 3),
      setWebSocketAutoResponse: (pair) => (ctx.autoResponse = pair),
    };
    entry = { ctx, sockets, instance: new worker.Venue(ctx, env) };
    objects.set(name, entry);
    return entry;
  }

  env.VENUE = {
    getByName(name) {
      const { instance } = object(name);
      return {
        fetch: (request) => instance.fetch(request),
        // An RPC call copies what crosses it, as the real one does.
        forward: async (request) => structuredClone(await instance.forward(structuredClone(request))),
      };
    },
  };

  function toRequest(incoming, body) {
    const headers = new Headers();
    for (const [name, value] of Object.entries(incoming.headers)) {
      if (typeof value === "string" && name !== "cf-connecting-ip") headers.set(name, value);
    }
    headers.set("CF-Connecting-IP", incoming.headers["x-test-client"] || incoming.socket.remoteAddress || "unknown");
    const init = { method: incoming.method, headers };
    if (body && body.length) init.body = body;
    return new Request(`http://${incoming.headers.host || "localhost"}${incoming.url}`, init);
  }

  const server = http.createServer(async (incoming, outgoing) => {
    const parts = [];
    for await (const part of incoming) parts.push(part);
    try {
      const response = await worker.default.fetch(toRequest(incoming, Buffer.concat(parts)), env);
      const headers = {};
      response.headers.forEach((value, name) => (headers[name] = value));
      outgoing.writeHead(response.status, headers);
      outgoing.end(Buffer.from(await response.arrayBuffer()));
    } catch (error) {
      outgoing.writeHead(500, { "Content-Type": "text/plain" });
      outgoing.end(`stand-in error: ${error.stack || error}`);
    }
  });

  server.on("upgrade", async (incoming, connection) => {
    let response;
    try {
      response = await worker.default.fetch(toRequest(incoming), env);
    } catch (error) {
      connection.end(`HTTP/1.1 500 Internal Server Error\r\nConnection: close\r\n\r\n${error}`);
      return;
    }
    const kept = response.upgrade?.peer;
    if (!kept) {
      const text = await response.text();
      connection.end(
        `HTTP/1.1 ${response.status} Refused\r\nContent-Type: text/plain\r\nContent-Length: ${Buffer.byteLength(text)}\r\nConnection: close\r\n\r\n${text}`,
      );
      return;
    }
    const accept = createHash("sha1")
      .update(incoming.headers["sec-websocket-key"] + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")
      .digest("base64");
    connection.write(
      `HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${accept}\r\n\r\n`,
    );
    const name = new URL(`http://${incoming.headers.host}`).hostname.toLowerCase();
    attach(connection, kept, object(name));
  });

  await new Promise((resolve) => server.listen(port, host, resolve));
  return {
    port: server.address().port,
    env,
    close: () =>
      new Promise((resolve) => {
        server.closeAllConnections?.();
        server.close(resolve);
      }),
  };
}

// WebSocket framing (RFC 6455), server side: just enough for text messages, pings and closes

function frame(opcode, payload) {
  const length = payload.length;
  const head =
    length < 126
      ? Buffer.from([0x80 | opcode, length])
      : length < 65536
        ? Buffer.from([0x80 | opcode, 126, length >> 8, length & 255])
        : Buffer.concat([Buffer.from([0x80 | opcode, 127]), bigLength(length)]);
  return Buffer.concat([head, payload]);
}

function bigLength(length) {
  const bytes = Buffer.alloc(8);
  bytes.writeBigUInt64BE(BigInt(length));
  return bytes;
}

function attach(connection, socket, { ctx, sockets, instance }) {
  let pending = Buffer.alloc(0);
  let message = [];
  let finished = false;

  const finish = (code, reason, clean) => {
    if (finished) return;
    finished = true;
    socket.readyState = 3;
    sockets.delete(socket);
    connection.destroy();
    Promise.resolve(instance.webSocketClose?.(socket, code, reason, clean)).catch(() => {});
  };

  socket.wire = {
    text: (text) => connection.write(frame(1, Buffer.from(text, "utf8"))),
    close: (code, reason) => {
      const payload = Buffer.concat([Buffer.from([code >> 8, code & 255]), Buffer.from(reason, "utf8")]);
      connection.write(frame(8, payload), () => finish(code, reason, true));
    },
  };

  connection.on("data", (chunk) => {
    pending = Buffer.concat([pending, chunk]);
    for (;;) {
      if (pending.length < 2) return;
      const final = (pending[0] & 0x80) !== 0;
      const opcode = pending[0] & 0x0f;
      const masked = (pending[1] & 0x80) !== 0;
      let length = pending[1] & 0x7f;
      let at = 2;
      if (length === 126) {
        if (pending.length < 4) return;
        length = pending.readUInt16BE(2);
        at = 4;
      } else if (length === 127) {
        if (pending.length < 10) return;
        length = Number(pending.readBigUInt64BE(2));
        at = 10;
      }
      const maskAt = at;
      if (masked) at += 4;
      if (pending.length < at + length) return;
      const payload = Buffer.from(pending.subarray(at, at + length));
      if (masked) for (let i = 0; i < payload.length; i += 1) payload[i] ^= pending[maskAt + (i % 4)];
      pending = pending.subarray(at + length);

      if (opcode === 8) {
        const code = payload.length >= 2 ? payload.readUInt16BE(0) : 1005;
        connection.write(frame(8, payload.subarray(0, 2)));
        finish(code, payload.subarray(2).toString("utf8"), true);
        return;
      }
      if (opcode === 9) {
        connection.write(frame(10, payload));
        continue;
      }
      if (opcode === 10) continue;
      message.push(payload);
      if (!final) continue;
      const text = Buffer.concat(message).toString("utf8");
      message = [];
      if (ctx.autoResponse && text === ctx.autoResponse.request) {
        socket.wire.text(ctx.autoResponse.response);
      } else {
        Promise.resolve(instance.webSocketMessage?.(socket, text)).catch(() => {});
      }
    }
  });
  connection.on("close", () => finish(1006, "", false));
  connection.on("error", () => finish(1006, "", false));
}
