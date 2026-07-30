# ZX Token Saver

**Pack de skills, hooks e scripts para não estourar a cota do Claude Code.**

Extraído da operação real da ZX LAB — a mesma configuração que roda campanhas, CRM,
webhooks e automações todos os dias. Não é teoria: cada peça aqui nasceu de um estouro
de cota real e da medição do que estava queimando token.

> 📊 Apresentado na MasterClass do **Programa Agência IA 50K** · 30/07/2026

---

## Por que isto existe

Medição real de uma semana de operação (33.999 turnos, 1.080 sessões):

| Achado | Número |
|---|---:|
| Volume consumido em 7 dias | **8,01 bilhões** de tokens |
| `cache_read` + `cache_write` | **85% de todo o custo** |
| Turnos rodando acima de 200k de contexto | **45,3%** |
| ...e quanto esses turnos representavam do gasto | **71,9%** |
| Uma **única** sessão de 1.201 turnos | **7,5% da semana inteira** |
| Boot tax (mediana por sessão nova) | **77.122 tokens** |

**A lição que resume tudo:** o problema quase nunca é *quantas* mensagens você manda.
É o **tamanho do contexto** em que cada mensagem roda. Cada turno paga o contexto inteiro
de novo — um turno a 500k custa **2,7×** o mesmo turno a 182k, pela mesma resposta.

Depois de aplicar o que está neste pack, na semana seguinte:

| | Antes | Depois |
|---|---:|---:|
| Turnos acima de 500k | 9,3% | **5,3%** |
| p90 de contexto | 490k | **410k** |

O volume total não caiu — porque foi feito *mais* trabalho. O que caiu foi o **custo por
unidade de trabalho**. Esse é o objetivo certo.

---

## O que tem aqui

### Skills

| Skill | O que faz |
|---|---|
| **`token-optimizer`** | Mede os últimos N dias de uso real, classifica os vetores de desperdício (boot tax, cache replay, sessões longas) e gera plano priorizado por ROI. Começa por aqui. |
| **`memory-dreaming`** | Auditoria e consolidação da memória. Índice inchado é imposto cobrado em *toda* sessão nova. |
| **`modo-economico`** | Dois freios manuais e combináveis: **CODEX** (delega a escrita de código a outro provedor) e **SOLO** (corta fan-out caro de subagentes). Liga quando a cota aperta, desliga no reset. |
| **`codex-handoff`** | Gera um contexto autocontido para continuar o trabalho numa sessão limpa — mais barato que arrastar a sessão até o limite. |
| **`revisar-com-codex`** | Segundo par de olhos num modelo de outro provedor, sem gastar cota do Claude. |
| **`sync-codex`** | Espelha suas skills e seu contexto para o Codex CLI via symlink. Trabalho em dois provedores, uma fonte de verdade só. |
| **`usar-kimi`** | Fallback de LLM barato para tarefas mecânicas de alto volume. |

### Hooks

| Hook | O que faz |
|---|---|
| **`context-handoff-chip.js`** | **A peça mais importante do pack.** Detecta quando o contexto passa de ~300k e sugere handoff para sessão limpa. Tem também gatilho absoluto por número de turnos, para janelas menores. |
| **`modo-economico-nudge.sh`** | Injeta o estado ao vivo do modo econômico nos prompts relevantes, para o modelo não operar com informação velha. |

### Scripts

| Script | O que faz |
|---|---|
| **`bin/modo-economico.sh`** | Toggle dos dois eixos: `on` / `off` / `status` / `solo on` / `codex on`. |
| **`bin/sync-codex.sh`** | Refaz os symlinks Claude → Codex. Idempotente, com `--dry-run`. |

---

## Instalação

```bash
git clone https://github.com/zxmarketingdigital/zx-token-saver.git
cd zx-token-saver
bash install.sh
```

O instalador copia as skills para `~/.claude/skills/`, os hooks para `~/.claude/hooks/`
e os scripts para `~/bin/`. Ele **não sobrescreve** nada sem avisar, e imprime as linhas
que você precisa registrar no seu `~/.claude/settings.json` para os hooks entrarem em
vigor.

### Instalação manual (se preferir controlar)

```bash
cp -R skills/*        ~/.claude/skills/
cp    hooks/*         ~/.claude/hooks/
cp    bin/*           ~/bin/ && chmod +x ~/bin/modo-economico.sh ~/bin/sync-codex.sh
```

### `$MEM_DIR` — onde fica sua memória

As skills de memória referenciam `$MEM_DIR`. Resolva assim (o diretório do projeto é
derivado do caminho, com `/` virando `-`):

```bash
export MEM_DIR="$HOME/.claude/projects/$(pwd | sed 's|/|-|g')/memory"
```

Para a memória global do seu usuário, o caminho costuma ser
`~/.claude/projects/-Users-<seu-usuario>/memory`.

---

## As 8 táticas que mais economizam

Em ordem de impacto medido:

**1. Sessão curta vence sessão longa.** Contexto grande é o vetor nº1 — 45% dos turnos
acima de 200k consumiam 72% do gasto. Abra sessão nova por tarefa. O
`context-handoff-chip.js` avisa na hora certa.

**2. `/clear` é grátis, `/compact` não é.** O `/compact` precisa *ler* a conversa que vai
resumir — compactar um contexto grande é, em si, um request grande. Entre tarefas não
relacionadas, `/clear` é melhor e custa zero.

**3. Prompt longo e completo > vários prompts curtos.** Cada mensagem paga o contexto
acumulado de novo. Uma pergunta bem montada, com tudo que importa, custa menos que cinco
idas e vindas — e costuma dar resposta melhor.

**4. Modelo certo para a tarefa certa.** A recomendação oficial da Anthropic: Sonnet para
o rotineiro (edições que você descreve com precisão, mudanças mecânicas), Opus só para o
genuinamente difícil (bug sutil, domínio novo, decisão de arquitetura). O sinal de subir
de modelo é: *o modelo tinha todo o contexto e mesmo assim errou.*

**5. Cuidado com o `effort`.** Effort alto gera **~7× mais tokens** que effort baixo. E
mais effort nem sempre é melhor — tanto a documentação oficial quanto reviews independentes
apontam degradação por *overthinking* no nível máximo.

**6. Fan-out caro só quando vale.** Painel de agentes debatendo é a ferramenta mais cara do
arsenal. Agent teams consomem ~7× mais tokens que sessão normal. Torne isso uma decisão
consciente, não um default.

**7. Enxugue o que carrega em toda sessão.** A recomendação oficial é manter o `CLAUDE.md`
**abaixo de 200 linhas**. Regra de nicho vira skill sob demanda — skill só carrega quando
é chamada; `CLAUDE.md` carrega sempre, em toda sessão e em todo subagente.

**8. Meça antes de otimizar.** Rode o `token-optimizer` e olhe seus próprios números. Na
ZX LAB, a ação que *parecia* óbvia (podar 130 skills) valia **0,02%** — enquanto recalibrar
um único gatilho de contexto valia **16–33%**. Intuição erra; medição não.

---

## Aviso honesto

Este pack é o **núcleo de economia de cota**. O acervo completo de skills que roda a
operação ZX LAB — campanhas, CRM, webhooks, criativos, área de membros, disparos — é
exclusivo dos alunos do [ZX Control](https://zxlab.com.br/mission-control).

As skills aqui foram sanitizadas: paths pessoais, credenciais e dados internos foram
removidos. Algumas referenciam serviços que você precisa configurar (chave de API própria
para `usar-kimi`, Codex CLI instalado para `sync-codex`). Cada `SKILL.md` documenta o que
precisa.

---

## Licença

MIT — use, adapte, distribua. Se melhorar, abra um PR.

Feito por [ZX LAB](https://zxlab.com.br) · Rafael Castro
