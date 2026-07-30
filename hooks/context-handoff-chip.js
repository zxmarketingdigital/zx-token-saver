#!/usr/bin/env node
// ZX LAB — Context Handoff Chip (PostToolUse hook)
// Quando o contexto da sessão fica grande, injeta um lembrete para o Claude
// CRIAR UM CHIP DE HANDOFF (via mcp__ccd_session__spawn_task) com o contexto
// autocontido, pra continuar em outra sessão limpa — mais rápido que /compact.
//
// Decisões do Rafael (08/Jul/26):
//   • Ação: criar o chip AUTOMATICAMENTE (avisar em 1 linha, sem esperar OK).
//   • Fluxo: chip é o default; /compact segue disponível como alternativa.
//
// Recalibração 27/Jul/26 (análise /token-optimizer, dados reais de 7 dias):
//   45,3% dos turnos rodavam com contexto >200k tokens e consumiam 72% de todo
//   o gasto; 3.147 turnos passaram de 500k. O gatilho antigo disparava tarde.
//
//   MATEMÁTICA DO GATILHO PERCENTUAL (o comentário antigo dizia "≈65% de uso"
//   e estava ERRADO — ignorava a normalização do autocompact buffer):
//     O bridge traz `remaining_percentage` CRU. O gsd-statusline.js normaliza
//     para exibição descontando os 16,5% que o Claude Code reserva:
//       usableRemaining = ((remaining - 16.5) / 83.5) * 100
//       used            = 100 - usableRemaining
//     Logo remaining=35 (cru) => used ≈ 77,8% da janela usável.
//     Numa janela de 1M (usável ≈835k) isso é ≈650k de contexto — tarde demais.
//
//   Alvo novo: disparar a ≈300k numa janela de 1M.
//     300k/835k = 35,9% usado => usableRemaining = 64,1%
//     => remaining_cru = (64,1/100)*83,5 + 16,5 = 70
//   Por isso TRIGGER_THRESHOLD = 70 (≈300k) e REINFORCE_THRESHOLD = 45 (≈500k).
//
//   O gatilho percentual é RELATIVO à janela: numa janela de 200k, remaining<=70
//   dispararia a ≈60k (cedo demais). Por isso existe o segundo gatilho, ABSOLUTO,
//   por número de mensagens do assistente (TURN_MILESTONE) — ver abaixo.
//
// Fontes:
//   • Percentual: os.tmpdir()/claude-ctx-{session_id}.json (escrito pela statusline)
//   • Turnos:     transcript .jsonl da sessão, contado de forma INCREMENTAL
//                 (byte offset no state) — sessões pesadas chegam a 44MB e este
//                 hook roda em TODO PostToolUse; reler o arquivo inteiro a cada
//                 tool call degradaria a sessão.

const fs = require('fs');
const os = require('os');
const path = require('path');

const TRIGGER_THRESHOLD = 70;   // remaining cru <= 70% (≈300k numa janela de 1M)
const REINFORCE_THRESHOLD = 45; // reforço único (≈500k numa janela de 1M)
const STALE_SECONDS = 60;       // ignora métricas antigas
const TURN_MILESTONE = 250;     // gatilho absoluto: a cada N msgs do assistente
const MAX_DELTA_BYTES = 8 * 1024 * 1024; // teto de leitura por invocação
// Tolerante a espaço após os dois-pontos: o transcript hoje é serializado sem
// espaço ("type":"assistant"), mas um match literal viraria contagem 0 EM
// SILÊNCIO se o serializador mudasse — e o gatilho de turnos morreria sem aviso.
const MARKER_RE = /"type":\s*"assistant"/g;

// Conta quantas mensagens do assistente existem no transcript, lendo APENAS o
// trecho novo desde a última invocação. Devolve {turns, offset} ou null.
// Só processa até o último \n completo — evita contar uma linha partida ao meio.
function countTurnsIncremental(file, prevOffset, prevTurns) {
  let fd;
  try {
    const st = fs.statSync(file);
    // Arquivo encolheu (rotacionado/truncado) => recomeça do zero.
    const reset = st.size < prevOffset;
    let offset = reset ? 0 : prevOffset;
    let turns = reset ? 0 : prevTurns;
    if (st.size <= offset) return { turns, offset, atEnd: true };

    // Teto de segurança: nunca ler um bloco gigante de uma vez.
    const end = Math.min(st.size, offset + MAX_DELTA_BYTES);
    const len = end - offset;
    if (len <= 0) return { turns, offset, atEnd: true };

    fd = fs.openSync(file, 'r');
    const buf = Buffer.allocUnsafe(len);
    const read = fs.readSync(fd, buf, 0, len, offset);
    if (read <= 0) return { turns, offset, atEnd: offset >= st.size };

    // Corta no último \n para não processar linha incompleta.
    // Trabalha em Buffer para que o offset seja sempre em BYTES (não chars).
    const lastNl = buf.lastIndexOf(0x0a, read - 1);

    let sliceEnd;   // até onde processar neste bloco
    let newOffset;  // onde retomar na próxima invocação
    if (lastNl !== -1) {
      sliceEnd = lastNl + 1;
      newOffset = offset + lastNl + 1;
    } else if (read >= MAX_DELTA_BYTES && end < st.size) {
      // Bloco inteiro SEM nenhum \n e ainda há arquivo depois: é uma única linha
      // maior que MAX_DELTA_BYTES. Se não avançássemos, o offset ficaria travado
      // e reler íamos os mesmos 8MB em TODO PostToolUse, para sempre.
      // Avança o bloco inteiro. Um marcador pode ser cortado na fronteira e
      // perder 1 contagem — irrelevante para um gatilho de marcos de 250.
      sliceEnd = read;
      newOffset = offset + read;
    } else {
      // Linha ainda sendo escrita (final do arquivo): espera fechar o \n.
      return { turns, offset, atEnd: end >= st.size };
    }
    const complete = buf.toString('utf8', 0, sliceEnd);

    // Contagem por regex — muito mais barato que JSON.parse por linha.
    let count = 0;
    MARKER_RE.lastIndex = 0; // regex é /g e global: zerar entre invocações
    while (MARKER_RE.exec(complete) !== null) count++;
    return { turns: turns + count, offset: newOffset, atEnd: newOffset >= st.size };
  } catch (e) {
    return null; // qualquer problema => gatilho de turnos simplesmente não opina
  } finally {
    if (fd !== undefined) { try { fs.closeSync(fd); } catch (e) {} }
  }
}

// Resolve o caminho do transcript. Ordem: payload > derivado do cwd + session_id.
function resolveTranscript(data, sessionId) {
  const tp = data.transcript_path;
  if (typeof tp === 'string' && tp.endsWith('.jsonl') && !/\.\./.test(tp)) {
    try { if (fs.existsSync(tp)) return tp; } catch (e) {}
  }
  // Claude Code guarda em ~/.claude/projects/<cwd com / e . virando ->/<session>.jsonl
  try {
    const cwd = data.cwd || (data.workspace && data.workspace.current_dir);
    if (!cwd) return null;
    const claudeDir = process.env.CLAUDE_CONFIG_DIR || path.join(os.homedir(), '.claude');
    const slug = cwd.replace(/[/.]/g, '-');
    const p = path.join(claudeDir, 'projects', slug, `${sessionId}.jsonl`);
    return fs.existsSync(p) ? p : null;
  } catch (e) {
    return null;
  }
}

let input = '';
const stdinTimeout = setTimeout(() => process.exit(0), 10000);
process.stdin.setEncoding('utf8');
process.stdin.on('data', chunk => (input += chunk));
process.stdin.on('end', () => {
  clearTimeout(stdinTimeout);
  try {
    const data = JSON.parse(input);
    const sessionId = data.session_id;
    if (!sessionId) process.exit(0);

    // Rejeita session_id com traversal / separadores (usado para montar path em /tmp).
    if (/[/\\]|\.\./.test(sessionId)) process.exit(0);

    const tmpDir = os.tmpdir();
    const metricsPath = path.join(tmpDir, `claude-ctx-${sessionId}.json`);
    // Sem métricas => subagente ou sessão nova => sai em silêncio.
    // (Subagente NUNCA recebe chip: não tem bridge escrito pela statusline.)
    if (!fs.existsSync(metricsPath)) process.exit(0);

    const metrics = JSON.parse(fs.readFileSync(metricsPath, 'utf8'));
    const now = Math.floor(Date.now() / 1000);
    if (metrics.timestamp && now - metrics.timestamp > STALE_SECONDS) process.exit(0);

    const remaining = metrics.remaining_percentage;
    const usedPct = metrics.used_pct;
    if (typeof remaining !== 'number') process.exit(0);

    // Estado: sugestões já feitas + posição da contagem incremental de turnos.
    const statePath = path.join(tmpDir, `claude-ctx-${sessionId}-chip.json`);
    let state = { suggested: 0, offset: 0, turns: 0, lastMilestone: 0, seeded: false };
    if (fs.existsSync(statePath)) {
      try {
        const loaded = JSON.parse(fs.readFileSync(statePath, 'utf8'));
        if (loaded && typeof loaded === 'object') state = Object.assign(state, loaded);
      } catch (e) {}
    }

    // --- Gatilho 2 (absoluto): marcos de turnos, independente do tamanho da janela.
    // O contador começa do zero e faz "catch-up" do transcript em blocos de
    // MAX_DELTA_BYTES. Durante esse catch-up NÃO se dispara nada: senão uma
    // sessão que já está grande (ou a primeira execução após atualizar o hook)
    // cruzaria vários marcos de uma vez e cuspiria vários chips seguidos.
    // Só depois de alcançar o fim do arquivo (seeded) os marcos passam a valer,
    // e a partir daí cada marco é cruzado AO VIVO, um de cada vez.
    let turnTrigger = false;
    const transcript = resolveTranscript(data, sessionId);
    if (transcript) {
      const counted = countTurnsIncremental(transcript, state.offset || 0, state.turns || 0);
      if (counted) {
        // Transcript encolheu (truncado/rotacionado) => a contagem recomeçou.
        // O marco antigo tem que cair junto, senão ele bloquearia o disparo
        // quando a sessão reconquistasse o mesmo marco.
        if (counted.turns < (state.turns || 0)) state.lastMilestone = 0;
        state.offset = counted.offset;
        state.turns = counted.turns;
        const milestone = Math.floor(counted.turns / TURN_MILESTONE) * TURN_MILESTONE;
        if (!state.seeded) {
          // Ainda alcançando o arquivo: só registra onde estamos, sem avisar.
          state.lastMilestone = milestone;
          if (counted.atEnd) state.seeded = true;
        } else if (milestone > 0 && milestone > (state.lastMilestone || 0)) {
          state.lastMilestone = milestone;
          turnTrigger = true;
        }
      }
    }

    // --- Gatilho 1 (percentual): contexto grande em relação à janela.
    const pctBelowTrigger = remaining <= TRIGGER_THRESHOLD;
    const crossedTrigger = pctBelowTrigger && state.suggested === 0;
    const crossedReinforce =
      pctBelowTrigger && remaining <= REINFORCE_THRESHOLD && state.suggested < 2;

    // Nada a dizer => persiste só o avanço da contagem e sai em silêncio.
    if (!crossedTrigger && !crossedReinforce && !turnTrigger) {
      try { fs.writeFileSync(statePath, JSON.stringify(state)); } catch (e) {}
      process.exit(0);
    }

    if (crossedTrigger || crossedReinforce) {
      state.suggested = crossedReinforce && !crossedTrigger ? 2 : state.suggested + 1;
    }
    try { fs.writeFileSync(statePath, JSON.stringify(state)); } catch (e) {}

    const reforço = state.suggested >= 2;
    // Motivo do disparo — ajuda o Claude a explicar ao Rafael em 1 linha.
    const motivo = (turnTrigger && !crossedTrigger && !crossedReinforce)
      ? `SESSÃO LONGA: ${state.turns} mensagens do assistente (marco de ${TURN_MILESTONE})`
      : `CONTEXTO EM ~${usedPct}% DE USO (${remaining}% restante)`;

    const message =
      `📎 ${motivo}. ${reforço ? '[REFORÇO — contexto quase no limite] ' : ''}` +
      'Regra do Rafael (sobrepõe o aviso conservador do gsd-context-monitor): NÃO recomende só /compact. ' +
      'Assim que terminar o passo atual, CRIE AUTOMATICAMENTE um chip de handoff via mcp__ccd_session__spawn_task ' +
      '(sem esperar OK) para continuar numa sessão limpa — é mais rápido que compactar. ' +
      'O prompt do chip deve ser AUTOCONTIDO (a nova sessão não vê esta conversa): PROJETO/pasta, ' +
      'O QUE JÁ FOI FEITO nesta sessão, ESTADO ATUAL, PRÓXIMO PASSO executável (não "continuar", mas a ação concreta), ' +
      'ARQUIVOS-CHAVE (caminhos), DECISÕES desta conversa que não estão no código e CONSTRAINTS (o que não pode quebrar). ' +
      'Siga a estrutura da skill codex-handoff. Título imperativo curto (ex: "Continuar <tarefa> em <projeto>"). ' +
      'Depois avise o Rafael em 1 linha (ex: "Chip de handoff criado — clique pra continuar em nova sessão; ou rode /compact se preferir seguir aqui") e continue o trabalho normalmente. ' +
      'NÃO crie alertas por email/WhatsApp — chip é UI in-session.';

    const output = {
      hookSpecificOutput: {
        hookEventName: 'PostToolUse',
        additionalContext: message,
      },
    };
    process.stdout.write(JSON.stringify(output));
  } catch (e) {
    process.exit(0); // silent fail — nunca bloqueia tool
  }
});
