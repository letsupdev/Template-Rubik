import { useMutation, useQueryClient } from '@tanstack/react-query';
import { NEWS_QUERY_KEY } from '@/modules/news/hooks/useNewsSeen';
import { markNewsSeenService } from '@/modules/news/service/newsService';

/**
 * Avança o cursor de leitura. Sem `toast`: o usuário abriu a aba para ler, e
 * avisar que a leitura foi registrada seria ruído sobre uma ação que ele nem
 * pediu — quem dispara isto é a abertura da tela, não um clique.
 */
export function useMarkNewsSeen() {
	const queryClient = useQueryClient();

	return useMutation({
		mutationFn: markNewsSeenService,
		onSuccess: async () => {
			await queryClient.invalidateQueries({ queryKey: NEWS_QUERY_KEY });
		},
	});
}
