import { Card, CardContent } from '@/shared/components/ui/card';
import { Separator } from '@/shared/components/ui/separator';
import { Skeleton } from '@/shared/components/ui/skeleton';

type NewsListSkeletonProps = {
	versions?: number;
	itemsPerVersion?: number;
};

/**
 * Montado com o mesmo `Card` e o mesmo `Separator` do `NewsVersionGroup`, e com
 * os mesmos `gap`: a altura do card vem do conteúdo, e um `h-*` chutado erraria
 * para mais ou para menos e faria a página saltar ao resolver
 * (`.claude/rules/client/carregamento.md`).
 */
export function NewsListSkeleton({ versions = 2, itemsPerVersion = 2 }: NewsListSkeletonProps) {
	return (
		<div className="flex flex-col gap-6">
			{Array.from({ length: versions }, (_, versionIndex) => (
				<Card key={versionIndex}>
					<CardContent className="flex flex-col gap-6">
						<div className="flex flex-col gap-2">
							<div className="flex flex-wrap items-center gap-2">
								<Skeleton className="h-6 w-36" />
								<Skeleton className="ml-auto h-4 w-28" />
							</div>
							<Skeleton className="h-4 w-3/4" />
						</div>

						<Separator />

						<div className="flex flex-col gap-8">
							{Array.from({ length: itemsPerVersion }, (_, itemIndex) => (
								<div key={itemIndex} className="flex flex-col gap-3">
									<Skeleton className="h-6 w-24 rounded-full" />

									<div className="flex flex-col gap-1.5">
										<Skeleton className="h-5 w-2/3" />
										<Skeleton className="h-4 w-full" />
										<Skeleton className="h-4 w-4/5" />
									</div>

									{/* A legenda do exemplo e a moldura do mock. */}
									<Skeleton className="h-3 w-40" />
									<Skeleton className="h-28 w-full rounded-lg" />
								</div>
							))}
						</div>
					</CardContent>
				</Card>
			))}
		</div>
	);
}
