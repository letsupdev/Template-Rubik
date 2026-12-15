import { pgTable, text, timestamp } from 'drizzle-orm/pg-core';
import { user } from 'src/db/schema/auth';

/**
 * Até quando o usuário já leu as Novidades. Uma linha por pessoa.
 *
 * Guarda **só o cursor**, não as novidades: o conteúdo é estático e mora no
 * client (`modules/news/types/newsContent.ts`), versionado junto com o código.
 * Repetir as entradas aqui seria duplicata de conhecimento — e a cada release
 * alguém teria de lembrar de inserir a linha no banco, que é exatamente o
 * esquecimento que a escrita automática existe para evitar.
 *
 * Quem compara `seenAt` com a data das entradas é o client, que é quem as
 * conhece. O servidor responde "até quando esta pessoa leu" e nada mais.
 *
 * `userId` é a própria PK: é no máximo uma linha por usuário, e a FK com
 * `cascade` leva o cursor junto quando a conta some.
 */
export const newsSeen = pgTable('news_seen', {
	userId: text('user_id')
		.primaryKey()
		.references(() => user.id, { onDelete: 'cascade' }),
	/** Data da novidade mais recente que o usuário já viu. */
	seenAt: timestamp('seen_at', { withTimezone: true }).notNull(),
	createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
	updatedAt: timestamp('updated_at', { withTimezone: true })
		.defaultNow()
		.$onUpdate(() => new Date())
		.notNull(),
});
