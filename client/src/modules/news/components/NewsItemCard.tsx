import { SparklesIcon, TrendingUpIcon, WrenchIcon, type LucideIcon } from 'lucide-react';
import { NewsDemoFrame } from '@/modules/news/components/NewsDemoFrame';
import type { NewsItem, NewsKind } from '@/modules/news/types/news';
import { cn } from '@/shared/lib/utils';

/**
 * Rótulo, ícone e cor de cada tipo de mudança.
 *
 * Paleta crua é o caso previsto em `.claude/rules/client/styling.md`: a cor diz
 * de que tipo é o item, não que papel ele tem no tema. Por isso o par
 * claro/escuro é explícito — fora do token, nada ajusta a cor por tema.
 *
 * `novidade` é a exceção e usa token: "o que há de novo" é a cor da marca, e
 * `primary` já existe nos dois temas.
 */
const KIND: Record<NewsKind, { label: string; icon: LucideIcon; className: string }> = {
	novidade: {
		label: 'Novidade',
		icon: SparklesIcon,
		className: 'bg-primary/10 text-primary',
	},
	melhoria: {
		label: 'Melhoria',
		icon: TrendingUpIcon,
		className: 'bg-emerald-500/10 text-emerald-700 dark:bg-emerald-500/20 dark:text-emerald-300',
	},
	correcao: {
		label: 'Correção',
		icon: WrenchIcon,
		className: 'bg-amber-500/10 text-amber-700 dark:bg-amber-500/20 dark:text-amber-300',
	},
};

type NewsItemCardProps = {
	item: NewsItem;
};

/** Uma mudança: o tipo, o que é, e como fica na tela. */
export function NewsItemCard({ item }: NewsItemCardProps) {
	const kind = KIND[item.kind];
	const Demo = item.demo;

	return (
		<article className="flex flex-col gap-3">
			<span
				className={cn(
					'flex w-fit items-center gap-1.5 rounded-full px-2.5 py-1 text-xs font-bold',
					kind.className,
				)}
			>
				<kind.icon className="size-3.5" />
				{kind.label}
			</span>

			<div className="flex flex-col gap-1.5">
				<h3 className="text-base leading-snug font-bold">{item.title}</h3>
				<p className="text-muted-foreground text-sm leading-relaxed">{item.description}</p>
			</div>

			{Demo ? (
				<NewsDemoFrame>
					<Demo />
				</NewsDemoFrame>
			) : null}
		</article>
	);
}
