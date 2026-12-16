import { NewsPanel } from '@/modules/news/components/NewsPanel';
import { PageHeader } from '@/shared/components/PageHeader';
import { PageWidth } from '@/shared/components/PageWidth';

export function News() {
	return (
		<PageWidth>
			<div className="flex flex-col gap-8">
				<PageHeader
					title="Novidades"
					description="O que mudou no sistema, da versão mais recente para a mais antiga."
				/>

				<NewsPanel />
			</div>
		</PageWidth>
	);
}
