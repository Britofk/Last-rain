import { listen } from "@colyseus/tools";
import { PORTA_PADRAO } from "@uc/shared";
import { app } from "./app.ts";

// Em desenvolvimento, PORT pode ser a da página, que o Vite usa.
const porta = Number((process.env.npm_lifecycle_event !== "dev" && process.env.PORT) || PORTA_PADRAO);
await listen(app, porta);
console.log(`Última Chuva: servidor pronto em http://localhost:${porta}`);
