import type { ComponentType } from 'react';

/**
 * Tipo da mudança, do ponto de vista de quem usa o sistema — não do commit.
 *
 * `correcao` entra só quando o usuário tinha percebido o defeito: conserto que
 * ninguém notou não é novidade, é manutenção, e anunciá-lo só ensina o leitor a
 * ignorar a aba.
 */
export const NEWS_KINDS = ['novidade', 'melhoria', 'correcao'] as const;

export type NewsKind = (typeof NEWS_KINDS)[number];

/**
 * Uma mudança dentro de uma versão.
 *
 * `demo` é um mock fiel da tela, montado com os mesmos componentes do sistema
 * (`components/demos/`), não uma captura: imagem envelhece em silêncio quando a
 * tela muda, e o print teria de ser refeito à mão a cada ajuste visual — o que
 * a escrita automática não consegue fazer. Opcional: mudança que não tem o que
 * mostrar fica só com o texto.
 */
export type NewsItem = {
	kind: NewsKind;
	title: string;
	description: string;
	demo?: ComponentType;
};

/**
 * Uma versão publicada, com tudo que ela trouxe.
 *
 * `version` é o mesmo número de `client/package.json` — o que o rodapé da
 * sidebar mostra. `date` é `YYYY-MM-DD` e é o que define se a entrada é nova
 * para o leitor: compara-se com o cursor que o servidor guarda.
 */
export type NewsEntry = {
	version: string;
	date: string;
	/** Uma linha sobre o conjunto, para quem bate o olho e não lê tudo. */
	summary: string;
	items: NewsItem[];
};

/**
 * Até quando o usuário já leu. `null` é quem nunca abriu a aba — conta-se tudo
 * como novo, que é o estado de um administrador recém-criado.
 */
export type NewsSeen = {
	seenAt: string | null;
};
