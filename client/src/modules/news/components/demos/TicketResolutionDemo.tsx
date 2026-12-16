import { MessageSquareIcon } from 'lucide-react';
import { Badge } from '@/shared/components/ui/badge';
import { Button } from '@/shared/components/ui/button';

/**
 * Mock de um chamado resolvido com o botão que abre a resposta.
 *
 * `Button` e `Badge` são os componentes reais — é o que faz o exemplo
 * envelhecer junto com a tela em vez de virar uma captura desatualizada. Quem
 * os torna inertes é o `NewsDemoFrame`.
 */
export function TicketResolutionDemo() {
	return (
		<div className="bg-card flex flex-col gap-2 rounded-lg border p-3">
			<div className="flex items-center justify-between gap-3">
				<span className="text-sm font-semibold">Não consigo anexar foto</span>
				<Badge variant="secondary">Resolvido</Badge>
			</div>

			<p className="text-muted-foreground text-xs">Aberto em 02/12/2026</p>

			<Button size="sm" variant="outline" className="mt-2 self-start">
				<MessageSquareIcon />
				Ver resposta
			</Button>
		</div>
	);
}
