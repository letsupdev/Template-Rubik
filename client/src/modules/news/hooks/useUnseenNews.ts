import { useNewsSeen } from '@/modules/news/hooks/useNewsSeen';
import { NEWS_ENTRIES } from '@/modules/news/types/newsContent';
import { countUnseenNews } from '@/modules/news/utils';

/**
 * Quantas versões o usuário ainda não leu — o número da bolinha na sidebar.
 *
 * A conta é feita aqui, no client, e não no servidor: as novidades são
 * conteúdo estático do bundle, e o servidor guarda só o cursor. Pedir a
 * contagem a ele exigiria repetir as entradas no banco, e a cada release
 * alguém teria de lembrar de inseri-las — o esquecimento que a aba existe para
 * evitar. Ver `server/src/db/schema/news.ts`.
 */
export function useUnseenNews(enabled = true) {
	const { data, isPending } = useNewsSeen(enabled);

	return {
		count: data ? countUnseenNews(NEWS_ENTRIES, data.seenAt) : 0,
		isPending,
	};
}
