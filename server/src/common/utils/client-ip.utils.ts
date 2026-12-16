import type { IncomingHttpHeaders } from 'node:http';

/**
 * Cabeçalho com o IP de quem fez a requisição.
 *
 * Em produção o caminho é Cloudflare → Traefik → api: a conexão chega sempre
 * do Traefik, e o `req.ip` é o dele para todo mundo. O Cloudflare grava o IP do
 * cliente neste cabeçalho, sobrescrevendo o que o cliente mandar, e o servidor
 * só aceita conexão vinda do Cloudflare (`.claude/rules/licoes.md`, L9).
 */
export const CLIENT_IP_HEADER = 'cf-connecting-ip';

type RequestWithIp = { headers: IncomingHttpHeaders; ip?: string };

/** IP do cliente: o do Cloudflare quando há; sem ele (`pnpm dev`), o da conexão. */
export function clientIp(request: RequestWithIp): string | undefined {
	const header = request.headers[CLIENT_IP_HEADER];
	if (typeof header === 'string' && header !== '') {
		return header;
	}
	return request.ip;
}
