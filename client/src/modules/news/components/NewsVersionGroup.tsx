import { NewsItemCard } from '@/modules/news/components/NewsItemCard';
import type { NewsEntry } from '@/modules/news/types/news';
import { Badge } from '@/shared/components/ui/badge';
import { Card, CardContent } from '@/shared/components/ui/card';
import { Separator } from '@/shared/components/ui/separator';

const dateFormatter = new Intl.DateTimeFormat('pt-BR', { dateStyle: 'long' });

type NewsVersionGroupProps = {
	entry: NewsEntry;
	/** Destaca a versão que o usuário ainda não tinha lido. */
	isUnseen: boolean;
};

/** Uma versão publicada, com tudo que ela trouxe. */
export function NewsVersionGroup({ entry, isUnseen }: NewsVersionGroupProps) {
	return (
		<Card>
			<CardContent className="flex flex-col gap-6">
				<div className="flex flex-col gap-2">
					<div className="flex flex-wrap items-center gap-2">
						<span className="text-primary text-lg font-black tracking-tight tabular-nums">
							Versão {entry.version}
						</span>

						{isUnseen ? <Badge>Novo</Badge> : null}

						{/* `dateTime` dá a data legível por máquina; o texto é o que a
						    pessoa lê. O valor é `YYYY-MM-DD`, que é o formato do atributo. */}
						<time
							dateTime={entry.date}
							className="text-muted-foreground ml-auto text-xs font-medium"
						>
							{/* `T00:00` força a leitura no fuso local: `new Date('2026-12-15')`
							    sozinho é meia-noite em UTC e volta um dia atrás a oeste de
							    Greenwich — a data exibida ficaria errada no Brasil. */}
							{dateFormatter.format(new Date(`${entry.date}T00:00`))}
						</time>
					</div>

					<p className="text-muted-foreground text-sm">{entry.summary}</p>
				</div>

				<Separator />

				<div className="flex flex-col gap-8">
					{entry.items.map((item) => (
						<NewsItemCard key={item.title} item={item} />
					))}
				</div>
			</CardContent>
		</Card>
	);
}
