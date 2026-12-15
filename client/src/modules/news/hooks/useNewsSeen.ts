import { queryOptions, useQuery } from '@tanstack/react-query';
import { getNewsSeenService } from '@/modules/news/service/newsService';

export const NEWS_QUERY_KEY = ['news'] as const;

export function newsSeenQueryOptions() {
	return queryOptions({
		queryKey: [...NEWS_QUERY_KEY, 'seen'],
		queryFn: getNewsSeenService,
	});
}

/**
 * Cursor de leitura do usuário.
 *
 * `useQuery` e não a variante suspense: quem consome é a sidebar, que vive na
 * casca — suspender ali congelaria a aplicação inteira enquanto um contador
 * carrega (`.claude/rules/client/carregamento.md` §5).
 *
 * Sem `refetchInterval`, ao contrário do sino e do aviso de Suporte: aqueles
 * contam linhas que outra pessoa cria a qualquer momento. Aqui as novidades
 * são estáticas e só mudam em deploy novo — que recarrega a página de qualquer
 * forma —, e o cursor só muda por ação do próprio usuário. Pesquisar a cada 30
 * segundos seria requisição para confirmar o que já se sabe.
 *
 * `enabled` porque a rota exige admin: sem ele, todo usuário comum levaria um
 * 403 ao abrir a aplicação.
 */
export function useNewsSeen(enabled = true) {
	return useQuery({ ...newsSeenQueryOptions(), enabled });
}
