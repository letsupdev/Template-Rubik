/**
 * Versão do sistema, exibida no rodapé da sidebar.
 *
 * Fonte única: `client/package.json`. O Vite congela o valor no build via
 * `define` (`__APP_VERSION__`), então a tela mostra exatamente o que foi
 * compilado — não existe segundo lugar para manter em sincronia.
 *
 * O patch sobe sozinho: o hook `Stop` em `.claude/settings.json` roda
 * `scripts/bump.mjs` ao fim de todo turno que tocou `client/` ou `server/`.
 * Minor e major são manuais (ver `AGENTS.md` §2). Não edite `version` à mão
 * para registrar trabalho — o hook já fez.
 */
export const APP_VERSION: string = __APP_VERSION__;
