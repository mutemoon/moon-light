import fs from "node:fs";
import path from "node:path";
import Database from "better-sqlite3";
import { drizzle, type BetterSQLite3Database } from "drizzle-orm/better-sqlite3";
import * as schema from "./schema.ts";

export type DbClient = BetterSQLite3Database<typeof schema>;

const CREATE_MIGRATIONS_TABLE_SQL = `
CREATE TABLE IF NOT EXISTS d1_migrations (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT UNIQUE,
  applied_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);
`;

export function openSqliteDatabase(dbPath: string): { sqlite: Database.Database; db: DbClient } {
  if (dbPath !== ":memory:") {
    fs.mkdirSync(path.dirname(path.resolve(dbPath)), { recursive: true });
  }
  const sqlite = new Database(dbPath);
  sqlite.pragma("journal_mode = WAL");
  sqlite.pragma("synchronous = NORMAL");
  sqlite.pragma("foreign_keys = ON");
  sqlite.pragma("busy_timeout = 5000");
  return { sqlite, db: drizzle(sqlite, { schema }) };
}

function readAppliedNames(sqlite: Database.Database): Set<string> {
  const rows = sqlite.prepare("SELECT name FROM d1_migrations").all();
  const names = new Set<string>();
  for (const row of rows) {
    if (typeof row === "object" && row !== null && "name" in row && typeof row.name === "string") {
      names.add(row.name);
    }
  }
  return names;
}

export function runSqlMigrations(sqlite: Database.Database, migrationsDir: string): { applied: string[]; skipped: number } {
  sqlite.exec(CREATE_MIGRATIONS_TABLE_SQL);
  const appliedSet = readAppliedNames(sqlite);
  const files = fs
    .readdirSync(migrationsDir)
    .filter((file) => file.endsWith(".sql"))
    .sort();

  const insertStmt = sqlite.prepare("INSERT INTO d1_migrations (name) VALUES (?)");
  const applied: string[] = [];
  let skipped = 0;

  for (const file of files) {
    if (appliedSet.has(file)) {
      skipped += 1;
      continue;
    }
    const rawSql = fs.readFileSync(path.join(migrationsDir, file), "utf8");
    const statements = rawSql
      .split("--> statement-breakpoint")
      .map((statement) => statement.trim())
      .filter((statement) => statement.length > 0);

    const applyFile = sqlite.transaction(() => {
      for (const statement of statements) sqlite.exec(statement);
      insertStmt.run(file);
    });
    applyFile();
    applied.push(file);
  }

  return { applied, skipped };
}
