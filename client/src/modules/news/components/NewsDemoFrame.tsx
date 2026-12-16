import type { ReactNode } from 'react';

type NewsDemoFrameProps = {
	children: ReactNode;
};

/**
 * Moldura do exemplo visual de uma novidade.
 *
 * `inert` é obrigatório, não enfeite: o mock é montado com os componentes reais
 * — botão, campo, aba —, e sem ele o leitor de tela anunciaria controles que
 * não fazem nada e o Tab pararia em cada um antes de chegar ao conteúdo
 * seguinte. Prometer interação que não existe é pior que não ter exemplo.
 * `inert` resolve os dois de uma vez: tira a subárvore do foco e da árvore de
 * acessibilidade.
 *
 * A legenda fica **fora** do `inert`, senão ela some junto — e é justamente ela
 * que avisa ao leitor de tela que o que vem abaixo é ilustração.
 *
 * `overflow-x-auto` porque o mock copia uma tela larga: no celular ele rola
 * dentro da própria moldura, em vez de empurrar a página
 * (`.claude/rules/client/styling.md`).
 */
export function NewsDemoFrame({ children }: NewsDemoFrameProps) {
	return (
		<figure className="flex flex-col gap-2">
			<figcaption className="text-muted-foreground text-xs font-medium">
				Exemplo de como fica na tela
			</figcaption>

			<div inert className="bg-muted/40 overflow-x-auto rounded-lg border p-3 sm:p-4">
				{children}
			</div>
		</figure>
	);
}
