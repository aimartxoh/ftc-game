// Juego en línea: sirve la versión web del juego (archivos estáticos en ./public) y el servidor
// de salas (/signal). El servidor de salas solo presenta a los jugadores: crea una sala con un
// código de 4 letras, deja entrar al invitado y pasa los mensajes de WebRTC (oferta, respuesta y
// candidatos ICE) entre ellos. El partido en sí va directo entre los navegadores (WebRTC), así
// que casi no se gasta del plan gratis de Durable Objects.
//
// Protocolo (texto JSON por WebSocket en /signal):
//   anfitrión:  /signal?role=host            → {"type":"room","code":"ABCD","id":1}
//   invitado:   /signal?role=guest&room=ABCD → {"type":"joined","id":2,"host":1}
//                                              (y al anfitrión: {"type":"peer","id":2})
//   cualquiera: {"type":"signal","to":2,"data":{...}} → al otro como {"type":"signal","from":1,"data":{...}}
//   errores:    {"type":"error","reason":"no_room"|"full"|"bad_request"}
//   si alguien se va: {"type":"left","id":N}

import { DurableObject } from "cloudflare:workers";

// Sin letras que se confunden (I, O) para dictar el código en voz alta.
const LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ";
const MAX_PEERS = 2;
const MAX_MESSAGE = 16 * 1024;

function newCode() {
	const bytes = new Uint8Array(4);
	crypto.getRandomValues(bytes);
	return Array.from(bytes, (b) => LETTERS[b % LETTERS.length]).join("");
}

export class Room extends DurableObject {
	async fetch(request) {
		const url = new URL(request.url);
		const sockets = this.ctx.getWebSockets();
		const host = sockets.find((ws) => ws.deserializeAttachment()?.id === 1);
		if (url.pathname === "/busy") {
			return Response.json({ busy: Boolean(host) });
		}
		const role = url.searchParams.get("role");
		const code = url.searchParams.get("room");
		const pair = new WebSocketPair();
		const [client, server] = Object.values(pair);
		this.ctx.acceptWebSocket(server);
		if (role === "host") {
			if (host) {
				server.send(JSON.stringify({ type: "error", reason: "busy" }));
				server.close(1008, "busy");
			} else {
				server.serializeAttachment({ id: 1, code });
				server.send(JSON.stringify({ type: "room", code, id: 1 }));
			}
		} else if (!host) {
			server.send(JSON.stringify({ type: "error", reason: "no_room" }));
			server.close(1008, "no_room");
		} else if (sockets.length >= MAX_PEERS) {
			server.send(JSON.stringify({ type: "error", reason: "full" }));
			server.close(1008, "full");
		} else {
			const used = new Set(sockets.map((ws) => ws.deserializeAttachment()?.id));
			let id = 2;
			while (used.has(id)) id += 1;
			server.serializeAttachment({ id, code });
			server.send(JSON.stringify({ type: "joined", id, host: 1 }));
			host.send(JSON.stringify({ type: "peer", id }));
		}
		return new Response(null, { status: 101, webSocket: client });
	}

	async webSocketMessage(ws, message) {
		const me = ws.deserializeAttachment();
		if (!me || typeof message !== "string" || message.length > MAX_MESSAGE) return;
		let msg;
		try {
			msg = JSON.parse(message);
		} catch {
			ws.send(JSON.stringify({ type: "error", reason: "bad_request" }));
			return;
		}
		if (msg.type !== "signal" || typeof msg.to !== "number") return;
		const target = this.ctx.getWebSockets().find((other) => other.deserializeAttachment()?.id === msg.to);
		target?.send(JSON.stringify({ type: "signal", from: me.id, data: msg.data }));
	}

	async webSocketClose(ws) {
		const me = ws.deserializeAttachment();
		if (!me) return;
		for (const other of this.ctx.getWebSockets()) {
			if (other !== ws) other.send(JSON.stringify({ type: "left", id: me.id }));
		}
	}
}

export default {
	async fetch(request, env) {
		const url = new URL(request.url);
		if (url.pathname !== "/signal") {
			return env.ASSETS.fetch(request);
		}
		if (request.headers.get("Upgrade") !== "websocket") {
			return new Response("WebSocket expected", { status: 426 });
		}
		const role = url.searchParams.get("role");
		if (role === "host") {
			// Busca un código libre (con 24^4 = 331,776 códigos casi siempre sale al primer intento).
			for (let attempt = 0; attempt < 6; attempt++) {
				const code = newCode();
				const stub = env.ROOMS.get(env.ROOMS.idFromName(code));
				const { busy } = await (await stub.fetch("https://room/busy")).json();
				if (!busy) {
					const forward = new URL(request.url);
					forward.searchParams.set("room", code);
					return stub.fetch(new Request(forward, request));
				}
			}
			return new Response("No free room", { status: 503 });
		}
		const code = (url.searchParams.get("room") || "").toUpperCase();
		if (!/^[A-Z]{4}$/.test(code)) {
			return new Response("Bad room code", { status: 400 });
		}
		const stub = env.ROOMS.get(env.ROOMS.idFromName(code));
		const forward = new URL(request.url);
		forward.searchParams.set("room", code);
		return stub.fetch(new Request(forward, request));
	},
};
