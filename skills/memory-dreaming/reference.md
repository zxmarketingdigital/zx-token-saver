---
name: memory-dreaming
description: "Auditoria e consolidação periódica da memória Claude. Use quando MEMORY.md > 150 linhas, qualquer arquivo > 10KB, Claude esquecendo coisas, ou a cada 2-3 semanas. Também pode ser invocado manualmente: /memory-dreaming"
model: sonnet
effort: high
---

# /memory-dreaming — Consolidação e Otimização da Memória

Processo periódico de "dreaming" para auditar, consolidar e otimizar os arquivos de memória Claude.

## Quando usar

- `MEMORY.md` ultrapassou 150 linhas
- Qualquer arquivo de memória > 10KB com 2+ temas misturados
- Claude esqueceu algo que estava documentado
- Última rodada de dreaming há mais de 2-3 semanas
- Sessão intensa que gerou muitas novas memórias

## Fase 1 — Diagnóstico

1. Listar todos os arquivos de memória:
```bash
ls -lh $MEM_DIR/*.md | sort -k5 -rh
wc -l $MEM_DIR/MEMORY.md
```

2. Identificar problemas:
   - **Órfãos**: arquivos que existem no disco mas NÃO estão no MEMORY.md
   - **Duplicatas**: pointer que aparece 2x no MEMORY.md
   - **Dados errados**: números, paths, tokens desatualizados
   - **Arquivos monstro**: > 10KB com 2+ temas diferentes
   - **Arquivos obsoletos**: conteúdo que não é mais verdade
   - **Missing pointers**: conteúdo importante sem entrada no MEMORY.md

3. Montar tabela de diagnóstico:

| Tipo | Problema | Arquivo(s) | Impacto |
|------|---------|-----------|---------|
| Órfão | ... | ... | ... |

## Fase 2 — Correções Rápidas (sem risco)

Executar em ordem:
- Indexar órfãos no MEMORY.md
- Remover duplicatas do MEMORY.md
- Corrigir dados errados (números, paths, tokens)
- Limpar tokens expirados de reference_all_credentials.md

## Fase 3 — Dividir arquivos monstro

Para cada arquivo > 10KB com 2+ temas:

1. Identificar os temas claramente separáveis
2. Para cada tema → criar arquivo dedicado `feedback_{tema}.md` ou `project_{tema}.md`
3. Reescrever o arquivo original como **índice compacto** (~30 linhas máximo):
   - 1 linha por regra
   - Cada linha aponta para o arquivo temático dedicado
4. Atualizar MEMORY.md: substituir pointer antigo pelos novos

**Formato do arquivo temático:**
```markdown
---
name: nome_do_arquivo
description: Descrição específica — usada para decidir relevância
type: feedback | project | reference | user
---

## Título da Regra

**Regra:** [a regra em si]

**Why:** [por que existe]

**How to apply:** [quando aplicar]
```

## Fase 4 — Separar issues ativos vs resolvidos

Se `project_known_issues.md` cresceu muito:
- `project_known_issues_active.md` — apenas problemas em aberto/monitoramento
- `project_known_issues_resolved.md` — arquivo histórico com ~~strikethrough~~
- Deletar o arquivo monolítico após migração

## Fase 5 — Salience Audit (decay-aware)

Avaliar quais memórias têm **baixa salience** — existem mas perderam força. O `session-harvest` grava `confidence` + `last_confirmed` nas memórias `feedback_*`/`project_*`; esta fase aplica o **decay temporal** e arquiva o que afundou.

**Passo 1 — aplicar decay.** Para cada `feedback_*.md`/`project_*.md` com frontmatter `confidence`:
- Calcular semanas desde `last_confirmed` e subtrair `0.02 × semanas` do `confidence` (decay; memória que não reaparece envelhece).
- Memória sem `confidence` (legado) → tratar como `0.7` e gravar o campo agora, com `last_confirmed` = data conhecida mais recente do conteúdo (ou hoje se indeterminado).

```bash
# listar confidence + last_confirmed de todas as memórias com o campo
cd $MEM_DIR/
grep -lE '^\s*confidence:' *.md | while read f; do
  printf '%s\t%s\t%s\n' "$f" \
    "$(grep -E '^\s*confidence:' "$f" | head -1 | grep -oE '[0-9.]+')" \
    "$(grep -E '^\s*last_confirmed:' "$f" | head -1 | grep -oE '[0-9-]+')"
done | sort -k2 -n
```

**Passo 2 — agir pelo confidence pós-decay:**

| Confidence (pós-decay) | Ação |
|---|---|
| `≥ 0.5` | Manter — memória viva |
| `0.4 – 0.5` | Manter, mas revisar manualmente se ainda é verdade |
| `< 0.4` | **Arquivar** em `_archive/` e tirar o pointer do MEMORY.md |

**Passo 3 — sempre:**
- `project_*.md` de projeto **concluído ou cancelado** → arquivar em `_archive/` independente do confidence.
- Contradições: dois arquivos com regras opostas sobre o mesmo tema → fundir preservando a de **maior confidence** (não a mais recente — recência ≠ validade).
- Órfãos sem pointer no MEMORY.md → indexar ou arquivar; nunca deixar solto.

**Exceções ao decay** (nunca arquivar por confidence baixo):
- `type: reference` / `type: user` — fatos estruturais, não levam confidence.
- Memórias com `permanent: true` no frontmatter (regras anti-incidente como `feedback-debug-producao`, checklist de produção). Decay não se aplica.

**Nunca remover sem arquivar** — mover para `_archive/` antes de tirar do MEMORY.md.

```bash
mv $MEM_DIR/project_X.md \
   $MEM_DIR/_archive/
```

## Fase 6 — Registrar aprendizados recentes

Verificar se as últimas sessões deixaram conteúdo importante não registrado:
- Novos sistemas criados ou integrados
- Decisões arquiteturais tomadas
- Correções de bugs com causa raiz identificada
- Padrões descobertos

## Fase 7 — Validação

⚠️ **O limite real do harness é em BYTES, não em linhas.** O MEMORY.md é truncado em ~24.4KB (24986 bytes) no carregamento — se passar, parte do índice NÃO carrega e o Claude "esquece" memórias silenciosamente (o aviso só aparece no boot da sessão seguinte). Validar SEMPRE com `wc -c`, nunca só `wc -l`. Atenção: o índice é português com acentos/emoji (`ç`, `ã`, `→`, `≠`, `×`) — em UTF-8 cada um pesa 2-3 bytes, então "200 chars" viram ~250 bytes. Alvo: **< 22KB** (margem). Com ~120 entradas isso é ~180 bytes/linha.

```bash
MEM=$MEM_DIR/MEMORY.md

# CRÍTICO: tamanho em bytes (limite harness = 24986; alvo < 22528)
wc -c "$MEM"

# Linhas individuais acima de 200 chars (devem ser ~0)
awk '{ if (length($0) > 200) c++ } END { print c+0" linhas >200 chars" }' "$MEM"

# Links quebrados (arquivos .md inexistentes no índice)
grep -oE '\]\(([a-zA-Z_0-9/.-]+\.md)\)' "$MEM" | sed -E 's/\]\(//;s/\)//' | sort -u | while read f; do [ -f "$(dirname "$MEM")/$f" ] || echo "FALTA: $f"; done

grep -r "PREENCHER" $MEM_DIR/
grep -r "<dado-que-voce-sabe-estar-errado>" $MEM_DIR/   # ex: telefone/email antigo que se propagou
```

**Critérios de sucesso:**
- **MEMORY.md < 22KB em bytes (`wc -c`)** — este é o critério que importa, NÃO contagem de linhas
- Cada entrada do índice ≤ ~180 chars (1 linha: link + hook curto; detalhe no topic file)
- Zero links quebrados (todo `(arquivo.md)` resolve no disco; órfão-de-snapshot → apontar pro `_archive/`)
- Nenhum arquivo > 10KB com temas misturados
- Zero duplicatas no índice · Nenhum `[PREENCHER]` restante

> Guardrail automático: o hook `post-memory-size-check.sh` (PostToolUse) avisa quando o MEMORY.md passa de 23.5KB após qualquer Write/Edit. Não substitui esta validação, mas pega esquecimento.

## Regras

1. **Nunca apagar conteúdo sem antes migrar** — mover para arquivo histórico se necessário
2. **Verificar duplicatas** antes de criar arquivo novo — preferir atualizar o existente
3. **Pointer MEMORY.md = 1 linha específica** — específica o suficiente para decidir relevância SEM abrir o arquivo
4. **Arquivos históricos** são válidos — issues resolvidos têm valor como padrão aprendido
5. **Dreaming não é limpeza de código** — não tocar em scripts/automações, apenas memória

## Paths de referência

| O quê | Onde |
|-------|------|
| Índice da memória | `$MEM_DIR/MEMORY.md` |
| Arquivos de memória | `$MEM_DIR/*.md` |
| Guia de boas práticas | `$MEM_DIR/feedback_memory_hygiene.md` |
