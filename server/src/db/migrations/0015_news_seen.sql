-- Cursor de leitura das Novidades, uma linha por usuário.
--
-- Escrita à mão, e não gerada: o snapshot em `meta/` para na 0010, porque a
-- 0011 foi escrita à mão e não gera snapshot (as 0012 a 0014 seguiram o mesmo
-- caminho). O `drizzle-kit generate` diffa o schema contra esse snapshot
-- antigo, então ele enxerga `user_permission_override` como tabela nova e
-- `user_screen_override` como removida, e abre prompt perguntando se é rename.
-- Aceitar emitiria de novo tudo que as 0011 a 0014 já aplicaram. É a condição
-- descrita em `.claude/rules/server/db.md`, seção Migrations.
--
-- Guarda só até quando a pessoa leu, não as novidades: o conteúdo é estático e
-- mora no client. Ver o cabeçalho de `db/schema/news.ts`.
--
-- `IF NOT EXISTS` porque quem rodou `db:push` em dev pode já ter a tabela fora
-- do versionamento.

CREATE TABLE IF NOT EXISTS "news_seen" (
	"user_id" text PRIMARY KEY NOT NULL,
	"seen_at" timestamp with time zone NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
DO $$ BEGIN
	ALTER TABLE "news_seen" ADD CONSTRAINT "news_seen_user_id_user_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;
EXCEPTION
	WHEN duplicate_object THEN NULL;
END $$;
