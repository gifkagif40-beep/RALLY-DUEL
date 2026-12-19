import { DurableObject } from "cloudflare:workers";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET,POST,OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
};

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json", ...cors },
  });
}

function makeCode() {
  const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  const bytes = crypto.getRandomValues(new Uint8Array(6));
  return Array.from(bytes, (b) => alphabet[b % alphabet.length]).join("");
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === "OPTIONS") return new Response(null, { headers: cors });

    if (url.pathname === "/health") {
      return json({ ok: true, service: "RALLY DUEL multiplayer", protocol: "websocket", maxPlayers: 2 });
    }

    if (url.pathname === "/api/rooms/create" && request.method === "POST") {
      for (let i = 0; i < 8; i++) {
        const code = makeCode();
        const room = env.ROOMS.getByName(code);
        const result = await room.reserve();
        if (result.created) return json({ ok: true, code, players: 0, websocket: `wss://${url.host}/ws?room=${code}` });
      }
      return json({ ok: false, error: "Could not allocate room. Try again." }, 503);
    }

    if (url.pathname === "/api/rooms/join" && request.method === "POST") {
      let body;
      try { body = await request.json(); } catch { return json({ ok: false, error: "Invalid JSON" }, 400); }
      const code = String(body.code || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
      if (!/^[A-HJ-NP-Z2-9]{6}$/.test(code)) return json({ ok: false, error: "Room code must contain 6 characters." }, 400);
      const room = env.ROOMS.getByName(code);
      const state = await room.info();
      if (!state.exists) return json({ ok: false, error: "Room not found. Ask your friend to create one." }, 404);
      if (state.players >= 2) return json({ ok: false, error: "Room is full." }, 409);
      return json({ ok: true, code, players: state.players, websocket: `wss://${url.host}/ws?room=${code}` });
    }

    if (url.pathname === "/ws") {
      const code = (url.searchParams.get("room") || "").toUpperCase();
      if (!/^[A-HJ-NP-Z2-9]{6}$/.test(code)) return new Response("Invalid room code", { status: 400 });
      const room = env.ROOMS.getByName(code);
      return room.fetch(request);
    }

    return json({ ok: false, error: "Not found" }, 404);
  },
};

export class RaceRoom extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.ctx = ctx;
    this.env = env;
  }

  async reserve() {
    const existing = await this.ctx.storage.get("room");
    if (existing?.active) return { created: false };
    await this.ctx.storage.put("room", { active: true, createdAt: Date.now() });
    return { created: true };
  }

  async info() {
    const room = await this.ctx.storage.get("room");
    return { exists: !!room?.active, players: this.ctx.getWebSockets().length };
  }

  async fetch(request) {
    if (request.headers.get("Upgrade") !== "websocket") return new Response("WebSocket upgrade required", { status: 426 });
    const room = await this.ctx.storage.get("room");
    if (!room?.active) return new Response("Room not found", { status: 404 });
    const sockets = this.ctx.getWebSockets();
    if (sockets.length >= 2) return new Response("Room full", { status: 409 });

    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    const player = sockets.length + 1;
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ player });
    server.send(JSON.stringify({ type: "welcome", player, maxPlayers: 2 }));
    for (const ws of sockets) {
      try { ws.send(JSON.stringify({ type: "player_joined", player })); } catch {}
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws, message) {
    if (typeof message !== "string" || message.length > 4096) return;
    let packet;
    try { packet = JSON.parse(message); } catch { return; }
    if (!packet || typeof packet.type !== "string") return;
    const allowed = new Set(["state", "ready", "ping"]);
    if (!allowed.has(packet.type)) return;
    const payload = JSON.stringify(packet);
    for (const peer of this.ctx.getWebSockets()) {
      if (peer !== ws) {
        try { peer.send(payload); } catch {}
      }
    }
  }

  async webSocketClose(ws, code, reason, wasClean) {
    try {
      if (code >= 1000 && code < 5000 && ![1004, 1005, 1006, 1015].includes(code)) ws.close(code, reason);
      else ws.close();
    } catch {}
    for (const peer of this.ctx.getWebSockets()) {
      try { peer.send(JSON.stringify({ type: "player_left" })); } catch {}
    }
  }
}
