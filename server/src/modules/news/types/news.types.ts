/**
 * Até quando o usuário já leu as Novidades.
 *
 * `null` é quem nunca abriu a aba: o client trata como "não leu nada" e conta
 * todas as entradas. É o estado de um administrador recém-criado.
 */
export type NewsSeen = {
	seenAt: Date | null;
};
