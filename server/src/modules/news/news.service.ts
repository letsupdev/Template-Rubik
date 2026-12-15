import { Inject, Injectable } from '@nestjs/common';
import { eq } from 'drizzle-orm';
import { DB } from 'src/db/db.provider';
import { newsSeen } from 'src/db/schema';
import type { Database } from 'src/db/types/db.types';

/**
 * Cursor de leitura das Novidades, uma linha por usuário.
 *
 * O serviço não conhece as novidades: elas são conteúdo estático do client
 * (`modules/news/types/newsContent.ts`). Aqui só se grava e se lê "até quando
 * esta pessoa leu" — quem compara isso com a data das entradas é quem as
 * conhece. Ver o cabeçalho de `db/schema/news.ts`.
 */
@Injectable()
export class NewsService {
	constructor(@Inject(DB) private readonly db: Database) {}

	/** Até quando o usuário leu. `null` enquanto nunca abriu a aba. */
	async findSeenAt(userId: string): Promise<Date | null> {
		const [row] = await this.db
			.select({ seenAt: newsSeen.seenAt })
			.from(newsSeen)
			.where(eq(newsSeen.userId, userId))
			.limit(1);

		return row?.seenAt ?? null;
	}

	/**
	 * Marca tudo como lido até agora. Chamado quando o usuário abre a aba — é o
	 * que zera o aviso da barra lateral.
	 *
	 * `onConflictDoUpdate` porque a segunda leitura é um avanço do cursor, não
	 * uma linha nova: a PK é o próprio `userId`.
	 */
	async markSeen(userId: string): Promise<Date> {
		const seenAt = new Date();

		await this.db
			.insert(newsSeen)
			.values({ userId, seenAt })
			.onConflictDoUpdate({ target: newsSeen.userId, set: { seenAt } });

		return seenAt;
	}
}
