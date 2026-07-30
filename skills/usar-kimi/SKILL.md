---
name: usar-kimi
description: "Delega tarefas de código e de análise ao Kimi (Moonshot) via API, poupando cota do Claude — alternativa/fallback ao Codex no modo econômico. IMPLEMENTAÇÃO de código usa kimi-k2.7-code; REVISÃO e PLANEJAMENTO usam kimi-k3 (regra Rafael 23/Jul/26). Use SEMPRE que o Rafael disser: usar o kimi, faz com o kimi, roda no kimi, manda pro kimi, implementa com kimi, revisa com kimi, planeja com kimi, kimi k3, kimi k2, delega pro kimi, usa o moonshot."
model: haiku
effort: low
---

# /usar-kimi — delegar código e análise ao Kimi (Moonshot)

Kimi (Moonshot) é a alternativa ao Codex pra **não gastar cota do Claude** escrevendo/revisando código.
Casa com o MODO ECONÔMICO: quando o Codex está sem quota (ou por preferência do Rafael), o Kimi assume.
**Divisão de papéis (regra Rafael 23/Jul/26):**

| Papel | Modelo | Quando |
|---|---|---|
| **Implementar código** | `kimi-k2.7-code` | escrever/editar código, gerar componentes, HTML/CSS/JS, scripts |
| **Revisar e planejar** | `kimi-k3` | code review adversarial, plano de arquitetura, análise, decisão com trade-offs |

Alternativas: `kimi-k2.7-code-highspeed` (código mais rápido/barato), `kimi-k2.6`.

## Como rodar (helper)

Helper: **`~/bin/zx-kimi`** (`~/bin/zx-kimi.py`). Lê `MOONSHOT_API_KEY` de `~/.claude/.token-saver/.env`.

```bash
# Implementar (código):
~/bin/zx-kimi --model kimi-k2.7-code --prompt-file prompt.txt --max-tokens 16000 > out.txt

# Revisar / planejar:
~/bin/zx-kimi --model kimi-k3 --prompt-file diff-e-contexto.txt --max-tokens 16000 --system "Você é revisor adversarial. Liste achados por severidade HIGH/MEDIUM/LOW." > review.txt

# stdin também funciona:
echo "sua pergunta/tarefa" | ~/bin/zx-kimi --model kimi-k3 --max-tokens 8000
```

Flags: `--model` · `--prompt-file` (ou stdin) · `--system` · `--max-tokens` (default 8000) · `--temperature` (default 1).

## Gotchas (descobertos 23/Jul/26 — não repetir na marra)

1. **Base URL = `https://api.moonshot.ai/v1`** (OpenAI-compatível). **NÃO** use `.cn` — retorna lista de modelos VAZIA pra esta chave.
2. **São modelos de REASONING** — gastam `reasoning_tokens` antes do output. `max_tokens` baixo (ex: 20) → **content vem VAZIO** (o budget foi todo pro raciocínio). Sempre `--max-tokens` folgado: ≥8000, e 16000 pra tarefas grandes.
3. **`kimi-k2.7-code` só aceita `temperature=1`** (400 `invalid temperature` em qualquer outro valor). O helper já usa 1 por default.
4. **Chave:** `MOONSHOT_API_KEY` em `~/.claude/.token-saver/.env`. Probe dos modelos: `curl -s https://api.moonshot.ai/v1/models -H "Authorization: Bearer $MOONSHOT_API_KEY"`.

## Padrão de uso pra edição de arquivo (preservar o resto)

Pra editar um arquivo existente sem risco de o modelo dropar/alterar o que não pode mudar:
**peça BLOCOS delimitados** (`===CSS===`, `===SECTION===`, etc.), não o arquivo inteiro reescrito — e o Claude
insere cada bloco via Edit nos pontos de âncora. Assim o form/pixel/trechos sensíveis ficam 100% preservados
(a inserção é determinística, não depende do modelo re-emitir o arquivo fiel).

## Encadeamento

- **Modo econômico / dev-autonomo:** quando o `codex exec`/`codex review` estiver sem quota (`hit your usage limit`),
  o fallback documentado é o Kimi — `kimi-k2.7-code` implementa no lugar do Codex Terra; `kimi-k3` revisa no lugar do Codex Sol.
  Ver `feedback_dev_autonomo_obrigatorio_para_codigo` e a skill `modo-economico`.
- Memory: `reference_kimi_moonshot_como_rodar`.
