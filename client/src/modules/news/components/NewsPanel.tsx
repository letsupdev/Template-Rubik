import { useEffect, useState } from 'react';
import { NewsVersionGroup } from '@/modules/news/components/NewsVersionGroup';
import { useMarkNewsSeen } from '@/modules/news/hooks/useMarkNewsSeen';
import { useNewsSeen } from '@/modules/news/hooks/useNewsSeen';
import { NEWS_ENTRIES } from '@/modules/news/types/newsContent';
import { NewsListSkeleton } from '@/modules/news/skeletons/NewsListSkeleton';

/**
 * A lista de versões, e o registro de que o usuário leu.
 *
 * O cursor é **congelado** na primeira leitura (`cursor`), antes de marcar como
 * visto: a marcação invalida a query, e sem o congelamento o selo "Novo"
 * sumiria no mesmo instante em que a tela aparecesse — o usuário veria o aviso
 * na barra lateral zerar sem nunca descobrir qual versão o havia disparado.
 */
export function NewsPanel() {
	const { data, isPending } = useNewsSeen();
	const { mutate: markSeen } = useMarkNewsSeen();
	const [cursor, setCursor] = useState<string | null | undefined>(undefined);

	/*
	 * Efeito colateral de verdade — gravar no servidor que a aba foi aberta —,
	 * não derivação de estado. `markSeen` vem do `useMutation`, cuja identidade
	 * é estável, então o efeito não re-dispara por causa dele.
	 */
	useEffect(() => {
		if (!data || cursor !== undefined) {
			return;
		}

		setCursor(data.seenAt);
		markSeen();
	}, [data, cursor, markSeen]);

	if (isPending) {
		return <NewsListSkeleton />;
	}

	if (NEWS_ENTRIES.length === 0) {
		return (
			<p className="text-muted-foreground text-sm">
				Nenhuma novidade publicada ainda. Quando o sistema ganhar algo novo, ele aparece aqui.
			</p>
		);
	}

	return (
		<div className="flex flex-col gap-6">
			{NEWS_ENTRIES.map((entry) => (
				<NewsVersionGroup
					key={entry.version}
					entry={entry}
					// Sem cursor nenhum: primeira visita, tudo é novo.
					isUnseen={!cursor || new Date(entry.date).getTime() > new Date(cursor).getTime()}
				/>
			))}
		</div>
	);
}
