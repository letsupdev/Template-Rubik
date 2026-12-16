#!/usr/bin/env node
/**
 * Bump automático de patch em `client/package.json` — a fonte única de versão
 * que o Vite congela em `__APP_VERSION__` e o rodapé da sidebar exibe.
 *
 * Roda no hook `Stop` do Claude Code (`.claude/settings.json`): uma vez por
 * turno, não por edit. `PostToolUse` em `Edit|Write` dispararia a cada arquivo
 * tocado e bumparia vinte vezes numa sessão.
 *
 * Três portões, nesta ordem — o script sai silencioso (código 0) em qualquer um
 * deles, porque hook que falha no meio de um turno é pior que hook que não roda:
 *
 *   1. Sem mudança em `client/` ou `server/` → nada a versionar.
 *   2. Versão da árvore de trabalho já diferente do `HEAD` → já foi bumpada
 *      neste ciclo de commit. É o que torna o hook idempotente: dez turnos
 *      antes de commitar rendem um bump, não dez.
 *   3. Repositório sem commit ainda → não há `HEAD` com que comparar.
 *
 * A substituição é por regex na linha da versão, não `JSON.parse` +
 * `JSON.stringify`: o arquivo é indentado com tab, e reserializar devolveria
 * espaços — o `prettier --check` do CI reprovaria o próprio bump.
 *
 * Depois de bumpar, avisa se a aba Novidades não tem entrada para a versão
 * nova (`.claude/rules/client/novidades.md`). Aviso, nunca bloqueio.
 *
 * yagni: só patch. Minor e major continuam na mão, porque a intenção
 * (`feat` vs `fix`) não está no diff — está na cabeça de quem escreveu. Se um
 * projeto derivado quiser inferir, o lugar é aqui, lendo a mensagem de commit.
 */
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const raiz = join(dirname(fileURLToPath(import.meta.url)), '..');
const pkgPath = join(raiz, 'client', 'package.json');
const newsPath = join(raiz, 'client', 'src', 'modules', 'news', 'types', 'newsContent.ts');
const VERSAO_RE = /("version":\s*")(\d+)\.(\d+)\.(\d+)(")/;

function git(...args) {
	return execFileSync('git', args, {
		cwd: raiz,
		encoding: 'utf8',
		stdio: ['ignore', 'pipe', 'ignore'],
	});
}

function lerVersao(conteudo) {
	const achado = conteudo.match(VERSAO_RE);
	if (!achado) {
		return null;
	}
	return `${achado[2]}.${achado[3]}.${achado[4]}`;
}

/**
 * Se a aba Novidades já tem entrada para a versão nova.
 *
 * Grep, e não import: o arquivo é TypeScript com JSX importado dentro, e este
 * script roda em Node puro, sem transpilador.
 *
 * Devolve `true` quando o arquivo não existe — projeto derivado pode ter
 * removido a aba, e cobrar entrada numa tela que não existe é ruído.
 */
function temEntradaDeNovidade(versao) {
	try {
		const conteudo = readFileSync(newsPath, 'utf8');
		return new RegExp(`version:\\s*'${versao.replace(/\./g, '\\.')}'`).test(conteudo);
	} catch {
		return true;
	}
}

try {
	if (!git('status', '--porcelain', '--', 'client', 'server').trim()) {
		process.exit(0);
	}

	const atual = readFileSync(pkgPath, 'utf8');
	const versaoAtual = lerVersao(atual);
	const versaoHead = lerVersao(git('show', 'HEAD:client/package.json'));

	if (!versaoAtual || !versaoHead || versaoAtual !== versaoHead) {
		process.exit(0);
	}

	const [maior, menor, patch] = versaoAtual.split('.').map(Number);
	const nova = `${maior}.${menor}.${patch + 1}`;

	writeFileSync(pkgPath, atual.replace(VERSAO_RE, `$1${nova}$5`));

	const linhas = [`versão ${versaoAtual} → ${nova}`];

	/*
	 * Avisa, não bloqueia: nem todo bump gera valor para quem usa o sistema, e
	 * julgar isso é a única parte do processo que um script não sabe fazer. O
	 * aviso existe para que não documentar seja uma decisão, não um
	 * esquecimento (`.claude/rules/client/novidades.md`).
	 */
	if (!temEntradaDeNovidade(nova)) {
		linhas.push(
			`⚠ sem entrada em Novidades para ${nova} — se a mudança é visível ao usuário, acrescente em client/src/modules/news/types/newsContent.ts`,
		);
	}

	process.stdout.write(JSON.stringify({ systemMessage: linhas.join('\n') }));
} catch {
	// Sem git, sem HEAD, sem o arquivo: não há o que versionar, e um turno do
	// Claude Code não é lugar de descobrir isso com stack trace.
	process.exit(0);
}
