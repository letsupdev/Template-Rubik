import { CircleQuestionMarkIcon, SparklesIcon } from 'lucide-react';

/**
 * Mock do rodapé da barra lateral com o aviso de novidade.
 *
 * Copia a estrutura do `NavLinkItem` — ícone, rótulo e o badge `destructive` à
 * direita — em vez de importá-lo: o `NavLinkItem` monta um `Link` do router e
 * um `SidebarMenuButton`, que exigem o contexto da sidebar e uma rota de
 * verdade. Dentro de um card de novidade não há nenhum dos dois.
 */
export function NewsBadgeDemo() {
	return (
		<div className="bg-sidebar flex w-full max-w-64 flex-col gap-1 rounded-lg border p-2">
			<div className="text-foreground/70 flex h-9 items-center gap-2 rounded-md px-2 text-sm">
				<CircleQuestionMarkIcon className="size-4 shrink-0" />
				<span>Suporte</span>
			</div>

			<div className="bg-sidebar-item-active text-sidebar-item-active-foreground flex h-9 items-center gap-2 rounded-md px-2 text-sm font-bold">
				<SparklesIcon className="size-4 shrink-0" strokeWidth={2.5} />
				<span>Novidades</span>

				<span className="bg-destructive text-destructive-foreground ml-auto flex h-5 min-w-5 items-center justify-center rounded-full px-1.5 text-[11px] leading-none font-bold tabular-nums">
					2
				</span>
			</div>
		</div>
	);
}
