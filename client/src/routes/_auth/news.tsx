import { createFileRoute } from '@tanstack/react-router';
import { newsSeenQueryOptions } from '@/modules/news/hooks/useNewsSeen';
import { NewsGuarded } from '@/pages/NewsGuarded';
import { isAdminRole } from '@/shared/utils/roles';

export const Route = createFileRoute('/_auth/news')({
	/*
	 * A aba é de administrador. Decidido aqui, e não num componente, porque o
	 * `beforeLoad` roda ANTES do loader: sem isto o pré-carregamento dispararia
	 * a requisição e o usuário comum veria o 403 da API em vez desta página.
	 *
	 * `context.session` vem do `_auth.tsx`, que já a carregou. É só UX — quem
	 * autoriza de verdade é o `RolesGuard` do backend.
	 */
	beforeLoad: ({ context }) => {
		if (!isAdminRole(context.session?.user.role)) {
			return { forbidden: true };
		}

		return { forbidden: false };
	},
	loader: async ({ context }) => {
		if (context.forbidden) {
			return;
		}

		// O cursor de leitura é o único dado que a tela busca — as novidades já
		// vêm no bundle. Com o cache quente o painel abre direto no conteúdo, sem
		// piscar o skeleton.
		await context.queryClient.ensureQueryData(newsSeenQueryOptions());
	},
	component: NewsGuarded,
});
