import { existsSync } from "node:fs";
import { fileURLToPath } from "node:url";
import express from "express";
import { defineRoom, defineServer, matchMaker } from "colyseus";
import { MAX_JOGADORES, NOME_DA_SALA, type InfoSala } from "@uc/shared";
import { MundoRoom } from "./MundoRoom.ts";
import { MAPA } from "./mapas.ts";

/** Pasta do jogo já montado (npm run build). Configurável para a versão de baixar. */
const PASTA_CLIENTE = process.env.PASTA_CLIENTE ?? fileURLToPath(new URL("../../client/dist", import.meta.url));

export const app = defineServer({
  rooms: { [NOME_DA_SALA]: defineRoom(MundoRoom) },
  express: (web) => {
    web.use("/api", (_req, res, next) => { res.header("Access-Control-Allow-Origin", "*"); next(); });
    web.get("/api/mapa", (_req, res) => { res.json(MAPA); });
    web.get("/api/sala/:codigo", async (req, res) => {
      const [sala] = await matchMaker.query({ roomId: String(req.params.codigo).toUpperCase() });
      const info: InfoSala = { existe: !!sala, cheia: !!sala && sala.clients >= MAX_JOGADORES, ocupados: sala?.metadata?.ocupados ?? [] };
      res.json(info);
    });
    if (existsSync(PASTA_CLIENTE)) web.use(express.static(PASTA_CLIENTE));
  },
});
