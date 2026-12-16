import type { NewsEntry } from '@/modules/news/types/news';

/**
 * Quantas versões o usuário ainda não leu.
 *
 * Conta **versões**, não mudanças: o aviso responde "quantas vezes o sistema
 * melhorou desde que você olhou", e uma versão com sete itens continua sendo
 * uma visita à aba.
 *
 * Sem cursor (`null`) é quem nunca abriu: tudo conta como novo. Administrador
 * recém-criado abre a aba com o histórico inteiro por ler, que é o que de fato
 * acontece com ele.
 */
export function countUnseenNews(entries: NewsEntry[], seenAt: string | null): number {
	if (!seenAt) {
		return entries.length;
	}

	const cursor = new Date(seenAt).getTime();

	return entries.filter((entry) => new Date(entry.date).getTime() > cursor).length;
}
