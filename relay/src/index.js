// Chalk & Felt — masa kodu aracı sunucusu.
// Her masa kodu ayrı bir Durable Object (Room). Ev sahibi /r/KOD?role=host, misafir /r/KOD?role=guest ile WebSocket açar.
// İkili (binary) mesajlar olduğu gibi karşı tarafa aktarılır (Godot çok oyunculu paketleri). Metin mesajları denetim içindir:
//   sunucu → istemci: {"t":"hosted"} {"t":"ready"} {"t":"joined"} {"t":"left"} {"t":"err","why":"taken|nohost|full|bad"}
//   istemci → sunucu: "ping" (sunucu uyanmadan "pong" döner)
import { DurableObject } from "cloudflare:workers";

const CODE_RE = /^[A-Z0-9]{4,6}$/;
const MAX_MSG = 64 * 1024;

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    const m = url.pathname.match(/^\/r\/([A-Za-z0-9]{4,6})$/);
    if (!m) return new Response("chalk-felt-relay ok\n", { headers: { "content-type": "text/plain" } });
    if (req.headers.get("Upgrade") !== "websocket") return new Response("websocket gerekli", { status: 426 });
    const code = m[1].toUpperCase();
    if (!CODE_RE.test(code)) return new Response("kod hatalı", { status: 400 });
    return env.ROOM.get(env.ROOM.idFromName(code)).fetch(req);
  },
};

export class Room extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  live(tag, except = null) {
    return this.ctx.getWebSockets(tag).filter((w) => w !== except && w.readyState === WebSocket.OPEN);
  }

  async fetch(req) {
    const role = new URL(req.url).searchParams.get("role");
    const [client, server] = Object.values(new WebSocketPair());
    const hosts = this.live("host");
    let err = null;
    if (role !== "host" && role !== "guest") err = "bad";
    else if (role === "host" && hosts.length) err = "taken";
    else if (role === "guest" && !hosts.length) err = "nohost";
    else if (role === "guest" && this.live("guest").length) err = "full";
    if (err) {
      this.ctx.acceptWebSocket(server, ["err"]);
      server.send(JSON.stringify({ t: "err", why: err }));
      server.close(4000, err);
      return new Response(null, { status: 101, webSocket: client });
    }
    this.ctx.acceptWebSocket(server, [role]);
    if (role === "host") {
      server.send(JSON.stringify({ t: "hosted" }));
    } else {
      server.send(JSON.stringify({ t: "ready" }));
      for (const h of hosts) h.send(JSON.stringify({ t: "joined" }));
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws, msg) {
    if (typeof msg === "string") return;            // denetim: şimdilik yalnız ping (otomatik cevaplanıyor)
    if (this.ctx.getTags(ws).includes("err")) return;
    if (msg.byteLength > MAX_MSG) return;
    const other = this.ctx.getTags(ws).includes("host") ? "guest" : "host";
    for (const o of this.live(other)) o.send(msg);
  }

  async webSocketClose(ws) {
    this.gone(ws);
  }

  async webSocketError(ws) {
    this.gone(ws);
  }

  gone(ws) {
    const tags = this.ctx.getTags(ws);
    try { ws.close(1000, "bye"); } catch (_) {}
    if (tags.includes("err")) return;              // reddedilen bağlantı: odadakileri etkilemez
    const wasHost = tags.includes("host");
    for (const o of this.live(wasHost ? "guest" : "host", ws)) {
      o.send(JSON.stringify({ t: "left" }));
      if (wasHost) { try { o.close(1000, "host left"); } catch (_) {} }
    }
  }
}
