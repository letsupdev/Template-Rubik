import { NewsBadgeDemo } from '@/modules/news/components/demos/NewsBadgeDemo';
import { TicketResolutionDemo } from '@/modules/news/components/demos/TicketResolutionDemo';
import type { NewsEntry } from '@/modules/news/types/news';

/**
 * Conteúdo da aba Novidades, uma entrada por versão publicada.
 *
 * Estático e versionado junto com o código, como o guia — não existe CRUD nem
 * endpoint para isto. Quem escreve é a IA, ao entregar a melhoria: as regras de
 * quando e como estão em `.claude/rules/client/novidades.md`.
 *
 * **Da mais recente para a mais antiga**: é a ordem em que a tela lê o array, e
 * quem abre a aba quer ver primeiro o que acabou de mudar.
 *
 * Nem toda versão aparece aqui, e isso é a regra, não esquecimento: só entra a
 * que mudou algo que o usuário percebe. A `1.0.1` não tem entrada porque trouxe
 * só o bump automático de versão — melhoria de quem desenvolve, invisível para
 * quem usa.
 */
export const NEWS_ENTRIES: NewsEntry[] = [
	{
		version: '1.0.2',
		date: '2026-12-15',
		summary: 'Uma aba para acompanhar o que muda no sistema.',
		items: [
			{
				kind: 'novidade',
				title: 'Novidades: o que mudou, em um lugar só',
				description:
					'Esta aba. Sempre que o sistema ganhar algo novo, você encontra aqui o que foi, com um exemplo de como fica na tela. Um aviso vermelho aparece ao lado de "Novidades" no menu quando houver algo que você ainda não leu, e some assim que você abrir a aba.',
				demo: NewsBadgeDemo,
			},
		],
	},
	{
		version: '1.0.0',
		date: '2026-10-08',
		summary: 'Resposta do atendimento no chamado e tela de entrada refeita no celular.',
		items: [
			{
				kind: 'melhoria',
				title: 'Veja a resposta do atendimento',
				description:
					'Quando um chamado seu for resolvido, o botão "Ver resposta" aparece na linha dele, em Suporte. Clique para ler o que o atendimento escreveu. Chamado resolvido sem resposta escrita continua sem o botão.',
				demo: TicketResolutionDemo,
			},
			{
				kind: 'melhoria',
				title: 'Entrar pelo celular ficou mais fácil',
				description:
					'A tela de entrada foi refeita para telas pequenas: os campos ocupam a largura toda, o botão fica ao alcance do polegar e o teclado não cobre mais o que você está preenchendo.',
			},
		],
	},
];
