---
name: token-optimizer
description: "Analise e otimizacao de tokens Claude Code. Coleta metricas reais dos ultimos N dias, identifica maiores desperdicadores (boot tax, cache replay, subagents, skills bloat), e gera plano de acao priorizado por ROI. Use SEMPRE que o usuario disser: analisar tokens, otimizar tokens, estou estourando o uso, economia de tokens, reduzir custo claude, token usage, diagnostico de tokens, quantos tokens estou usando, plano de economia."
model: sonnet
effort: high
---

# /token-optimizer

Analisa últimos N dias de `~/.claude/projects/` e gera plano de ação priorizado para reduzir consumo sem trocar modelo.

## Pipeline

1. Coleta métricas (input/output/cache_read/cache_write por modelo)
2. Audita boot tax (MEMORY.md, CLAUDE.md, skills/)
3. Classifica vetores de custo (boot, cache replay, subagents, sessões, bash bruto)
4. Gera plano com ROI estimado
5. Renderiza relatório HTML em `/tmp/token-optimizer-report.html` e abre

**Detalhes completos** (script Python coleta, thresholds por vetor, template HTML, regras): ler `reference.md` (mesma pasta).

## Parâmetros
- `days`: janela (padrão 15)
- `fix`: executa correções automáticas (compactar MEMORY.md, listar skills a desativar)

## Regras
- Nunca recomendar trocar modelo
- Mostrar números reais antes de qualquer recomendação
- Sem `fix`: apenas recomendar, não executar
- MEMORY.md > 150 linhas → invocar `/memory-dreaming`
