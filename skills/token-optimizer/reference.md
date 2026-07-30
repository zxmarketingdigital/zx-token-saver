---
name: token-optimizer
description: "Analise e otimizacao de tokens Claude Code. Coleta metricas reais dos ultimos N dias, identifica maiores desperdicadores (boot tax, cache replay, subagents, skills bloat), e gera plano de acao priorizado por ROI. Use SEMPRE que o usuario disser: analisar tokens, otimizar tokens, estou estourando o uso, economia de tokens, reduzir custo claude, token usage, diagnostico de tokens, quantos tokens estou usando, plano de economia."
model: sonnet
effort: high
---

# /token-optimizer — Análise e Otimização de Tokens Claude Code

Analisa os últimos N dias de uso real do `~/.claude/projects/` e gera um plano de ação priorizado para reduzir consumo **sem trocar de modelo**.

## O que faz

1. Coleta métricas reais por modelo (input/output/cache_read/cache_write)
2. Identifica os maiores vetores de custo
3. Analisa overhead fixo (MEMORY.md, CLAUDE.md, skills instaladas)
4. Audita padrão de sessões (frequência, tamanho, subagents)
5. Gera plano de ação com ROI estimado por item

## Parâmetros

- `days`: janela de análise (padrão: 15)
- `fix`: se presente, executa correções automáticas (compactar MEMORY.md, listar skills a desativar)

## Processo

### Fase 1 — Coleta de métricas

```python
import json, os, glob, collections
from datetime import datetime, timedelta

days = 15  # ajusta conforme parâmetro
cutoff = datetime.now() - timedelta(days=days)
models = collections.Counter()
tools = collections.Counter()
tokens_in = collections.Counter()
tokens_out = collections.Counter()
sessions = 0
total_in=total_out=total_cache_r=total_cache_w=0

for f in glob.glob(os.path.expanduser('~/.claude/projects/**/*.jsonl'), recursive=True):
    try:
        mt = datetime.fromtimestamp(os.path.getmtime(f))
        if mt < cutoff: continue
    except: continue
    sessions += 1
    try:
        with open(f) as fh:
            for line in fh:
                try: r = json.loads(line)
                except: continue
                msg = r.get('message',{}) if isinstance(r.get('message'),dict) else {}
                m = msg.get('model')
                u = msg.get('usage',{})
                if m and u:
                    models[m]+=1
                    i=u.get('input_tokens',0); o=u.get('output_tokens',0)
                    cr=u.get('cache_read_input_tokens',0); cw=u.get('cache_creation_input_tokens',0)
                    tokens_in[m]+=i; tokens_out[m]+=o
                    total_in+=i; total_out+=o; total_cache_r+=cr; total_cache_w+=cw
                content = msg.get('content',[]) if isinstance(msg.get('content'),list) else []
                for c in content:
                    if isinstance(c,dict) and c.get('type')=='tool_use':
                        tools[c.get('name','?')]+=1
    except: pass

print(f'Sessões ({days}d): {sessions} (~{sessions//days}/dia)')
print(f'Input: {total_in:,}  Output: {total_out:,}')
print(f'Cache read: {total_cache_r:,}  Cache write: {total_cache_w:,}')
print('Por modelo:')
for m,c in models.most_common():
    print(f'  {m}: {c:,} msgs  in={tokens_in[m]:,}  out={tokens_out[m]:,}')
print('Top 15 ferramentas:')
for t,c in tools.most_common(15):
    print(f'  {t}: {c:,}')
```

Rodar via Bash:
```bash
python3 -c "<script acima>" 2>/dev/null
```

### Fase 2 — Análise de overhead fixo

Executar em paralelo:

```bash
# Tamanho das fontes de boot tax
wc -l ~/CLAUDE.md ~/.claude/CLAUDE.md $MEM_DIR/MEMORY.md 2>/dev/null
echo "Skills instaladas:"; ls ~/.claude/skills/ | wc -l
echo "Sessões pesadas (>2MB, 15d):"; find ~/.claude/projects -name "*.jsonl" -size +2M -mtime -15 2>/dev/null | wc -l
du -sh $MEM_DIR/ 2>/dev/null
```

```bash
# RTK está funcionando?
rtk gain 2>/dev/null || echo "RTK não ativo ou sem histórico"
```

### Fase 3 — Diagnóstico e plano

Com base nas métricas, classificar vetores de custo:

#### Vetor A: Boot Tax (MEMORY.md + CLAUDE.md + skills)
- **Threshold crítico**: MEMORY.md > 100 linhas OU skills > 100 → recomendar `/memory-dreaming`
- **Ação**: listar 20 entradas mais antigas do MEMORY.md como candidatas a arquivo
- **Estimativa**: (linhas_memory + linhas_claude) × tokens_por_linha × sessoes_dia × 30d

#### Vetor B: Cache Replay (cache_read_tokens)
- **Threshold crítico**: cache_read > 10× total_input → sessões muito longas sem compactar
- **Ação**: recomendar `/compact` a cada 50 turns, `/gsd-pause-work` entre contextos diferentes

#### Vetor C: Subagents (Agent calls)
- **Threshold crítico**: Agent calls > 20/dia → provável abuso em tarefas pequenas
- **Ação**: listar top skills que geram subagents; recomendar `/gsd-fast` ou `/gsd-quick` no lugar de `/gsd-*` completos

#### Vetor D: Sessões excessivas (sessoes/dia)
- **Threshold crítico**: > 20 sessões/dia → muitas sessões curtas com boot tax repetido
- **Ação**: recomendar `claude -p "..."` para one-shots; agrupar tarefas

#### Vetor E: Bash em vez de ferramentas dedicadas
- **Threshold crítico**: Bash calls > 3× (Read + Grep + Glob) → output bruto poluindo contexto
- **Ação**: lembrar que Read/Grep/Glob são mais eficientes que Bash para cat/grep/find

### Fase 4 — Relatório final

Gerar relatório com:

1. **Dashboard numérico** (tabela: métrica, valor, status 🟢🟡🔴)
2. **Top 3 ações imediatas** com comando pronto para executar
3. **Economia estimada** por ação (% de redução)
4. **Próxima revisão** recomendada (data)

## Formato do relatório

```
# Token Optimizer — Relatório [DATA]
Janela: últimos [N] dias

## Dashboard
| Métrica | Valor | Status |
|---|---|---|
| Sessões/dia | X | 🟡 |
| Cache read | X B | 🔴 |
| MEMORY.md | X linhas | 🟡 |
| Skills ativas | X | 🔴 |
| Agent calls/dia | X | 🟡 |

## Vetores de Custo (ordenados por ROI)
1. 🔴 Boot Tax — [X]k tokens/sessão × [Y] sessões = [Z]M tokens/15d
   → Ação: /memory-dreaming | Economia: ~30-40%
2. ...

## Ações Imediatas
1. `[comando pronto]` → economia estimada X%
2. ...

## Próxima análise recomendada: [data + 15 dias]
```

### Fase 5 — Relatório HTML (sempre gerar)

Ao final da análise, SEMPRE gerar um relatório HTML em `/tmp/token-optimizer-report.html` e abrir com `open`. Usar o template padrão ZX LAB abaixo, substituindo os valores dinâmicos pelos números reais da análise.

**Template obrigatório** (dark theme, Inter + JetBrains Mono, paleta `#0a0a0f` / `#8b5cf6`):

```html
<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="UTF-8">
<title>Token Optimizer — Relatório</title>
<style>
:root{--bg:#0a0a0f;--card:#14141c;--border:#2a2a3a;--text:#e5e5ec;--muted:#8a8a9a;--purple:#8b5cf6;--green:#10b981;--yellow:#f59e0b;--red:#ef4444;--blue:#3b82f6}
*{box-sizing:border-box;margin:0;padding:0}
body{font-family:'Inter',-apple-system,system-ui,sans-serif;background:var(--bg);color:var(--text);line-height:1.6;padding:40px 20px;max-width:1100px;margin:0 auto}
h1{font-size:2.2rem;margin-bottom:8px;background:linear-gradient(135deg,#8b5cf6,#3b82f6);-webkit-background-clip:text;-webkit-text-fill-color:transparent}
.sub{color:var(--muted);margin-bottom:32px;font-size:0.95rem}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:16px;margin-bottom:32px}
.stat{background:var(--card);border:1px solid var(--border);border-radius:12px;padding:20px}
.stat .label{color:var(--muted);font-size:0.8rem;text-transform:uppercase;letter-spacing:0.5px}
.stat .value{font-size:1.8rem;font-weight:700;margin-top:6px;font-family:'JetBrains Mono',monospace}
.stat .delta{font-size:0.85rem;margin-top:4px}
.ok{color:var(--green)} .warn{color:var(--yellow)} .crit{color:var(--red)} .info{color:var(--blue)} .accent{color:var(--purple)}
.sprint{background:var(--card);border:1px solid var(--border);border-radius:12px;padding:24px;margin-bottom:20px}
.sprint h2{display:flex;align-items:center;gap:12px;font-size:1.3rem;margin-bottom:16px}
.badge{font-size:0.7rem;padding:4px 10px;border-radius:20px;font-weight:600;text-transform:uppercase}
.badge.done{background:rgba(16,185,129,0.15);color:var(--green);border:1px solid var(--green)}
.badge.active{background:rgba(139,92,246,0.15);color:var(--purple);border:1px solid var(--purple)}
.badge.pending{background:rgba(245,158,11,0.15);color:var(--yellow);border:1px solid var(--yellow)}
ul.tasks{list-style:none}
ul.tasks li{padding:10px 0;border-bottom:1px solid var(--border);display:flex;align-items:flex-start;gap:12px}
ul.tasks li:last-child{border-bottom:none}
.check{font-size:1.1rem;flex-shrink:0;width:20px}
.check.done{color:var(--green)} .check.todo{color:var(--muted)}
.done-text{text-decoration:line-through;color:var(--muted)}
.meta{font-size:0.85rem;color:var(--muted);margin-top:12px;font-style:italic}
table{width:100%;border-collapse:collapse;margin-top:12px;font-size:0.9rem}
th,td{padding:10px 12px;text-align:left;border-bottom:1px solid var(--border)}
th{color:var(--muted);text-transform:uppercase;font-size:0.75rem;letter-spacing:0.5px}
td.num{font-family:'JetBrains Mono',monospace;text-align:right}
footer{text-align:center;color:var(--muted);font-size:0.85rem;margin-top:32px;padding-top:20px;border-top:1px solid var(--border)}
code{background:rgba(139,92,246,0.1);padding:2px 6px;border-radius:4px;font-family:'JetBrains Mono',monospace;font-size:0.85em;color:var(--purple)}
</style></head><body>

<h1>Token Optimizer — Economia de Tokens Claude Code</h1>
<div class="sub">Rafael Castro · ZX LAB · Atualizado {{DATA}}</div>

<div class="grid">
  <!-- 6 stat cards: Sessões/dia, Cache Read, Skills, MEMORY.md, ~/CLAUDE.md, Economia projetada -->
  <!-- Classes de cor: .ok .warn .crit .info .accent -->
</div>

<!-- Um bloco .sprint por sprint, com badge done/active/pending e ul.tasks -->
<!-- Usar ✓ + .check.done + .done-text para concluídos, ○ + .check.todo para pendentes -->

<div class="sprint">
  <h2>Economia Projetada</h2>
  <table>
    <tr><th>Ação</th><th style="text-align:right">Economia</th></tr>
    <!-- Linhas por sprint -->
  </table>
</div>

<footer>
  Projeto: <code>~/projetos/token-optimizer/</code> · Skill: <code>/token-optimizer</code> · Próxima ação: {{PROXIMA_ACAO}}
</footer>

</body></html>
```

**Regras do relatório HTML:**
1. Sempre salvar em `/tmp/token-optimizer-report.html` e abrir com `open /tmp/token-optimizer-report.html`
2. 6 stat cards no topo (Sessões/dia, Cache Read, Skills, MEMORY.md, ~/CLAUDE.md, Economia projetada)
3. Um bloco `.sprint` por sprint do plano com checkboxes ✓/○ e badge de status
4. Tabela final de "Economia Projetada" com totais
5. Cores: 🟢 `.ok` / 🟡 `.warn` / 🔴 `.crit` / 🔵 `.info` / 🟣 `.accent`
6. Se o projeto `~/projetos/token-optimizer/CLAUDE.md` existir, ler e sincronizar os checkboxes do relatório com o estado real lá.

## Regras

- Nunca recomendar trocar de modelo (usuário mantém Opus por razão válida)
- Sempre mostrar os números reais antes de fazer qualquer recomendação
- Se `fix` não foi passado, apenas recomendar — não executar
- Se MEMORY.md > 150 linhas, invocar `/memory-dreaming` automaticamente
