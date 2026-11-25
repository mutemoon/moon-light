import { bindings, defineConfig, exports, triggers } from "cf/config";

const NAME = "moon-server";
const object = (exportName: string) => bindings.durableObject({ worker: NAME, exportName });

export default defineConfig({
  worker: {
    name: NAME,
    compatibilityDate: "2026-09-08",
    compatibilityFlags: ["nodejs_compat"],
    entrypoint: "src/index.ts",
    workersDev: false,
    triggers: [triggers.scheduled({ schedule: "17 19 * * *" })],
    exports: {
      Hub: exports.durableObject({ storage: "sqlite" }),
      RoomObject: exports.durableObject({ storage: "sqlite" }),
      RoomDirectory: exports.durableObject({ storage: "sqlite" }),
      QueueObject: exports.durableObject({ storage: "sqlite" }),
      Fleet: exports.durableObject({ storage: "sqlite" }),
      Limiter: exports.durableObject({ storage: "sqlite" }),
    },
    env: {
      DB: bindings.d1({ name: "moon_production", id: "9b938612267681d2ee6873dd543ce701" }),
      CACHE: bindings.kv({ id: "55785a59f9a70c496d917494710840fc" }),
      HUB: object("Hub"),
      ROOM: object("RoomObject"),
      ROOMS: object("RoomDirectory"),
      QUEUE: object("QueueObject"),
      FLEET: object("Fleet"),
      LIMITER: object("Limiter"),
      SITE_ORIGINS: bindings.text("https://117.72.214.5"),
      SITE_URL: bindings.text("https://117.72.214.5/moon"),
      MAIL_MODE: bindings.text("smtp"),
      MAIL_HOST: bindings.text("smtpdm.aliyun.com"),
      MAIL_FROM: bindings.text("noreply@notice.mutemoon.cn"),
      RANKED_SIZE: bindings.text("10"),
      FLEET_KEY: bindings.secret(),
      MAIL_PASSWORD: bindings.secret(),
    },
  },
});
