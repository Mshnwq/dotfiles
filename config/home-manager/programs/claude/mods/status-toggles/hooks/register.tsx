import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import type { Count } from '../types'

const count = atom({ plugin: 'status-toggles', key: 'count' } as const, null)
const git = atom({ plugin: 'status-toggles', key: 'git' } as const, [])
const effort = atom({ plugin: 'status-toggles', key: 'effort' } as const, '')

const WIDTH = 16

// Tokens (one count per response) and compactions, read from the transcript once
// per session; after that both are counted as they happen.
const COUNT = `reduce (inputs | fromjson? // empty) as $l ({u:{},c:0};
  if $l.isCompactSummary then .c += 1
  elif $l.message.usage then .u[$l.message.id // $l.uuid] = ($l.message.usage
    | .input_tokens + .output_tokens + (.cache_read_input_tokens // 0) + (.cache_creation_input_tokens // 0))
  else . end) | "\\([.u[]] | add // 0) \\(.c)"`

const short = (n: number) =>
  n < 1000 ? `${n}` : n < 1e6 ? `${Math.round(n / 1000)}k` : `${(n / 1e6).toFixed(1)}M`

const left = (ms: number) => {
  const min = Math.max(0, Math.floor(ms / 60000))
  const h = Math.floor(min / 60)
  return h >= 24 ? `${Math.floor(h / 24)}d ${h % 24}h` : h > 0 ? `${h}h ${min % 60}m` : `${min}m`
}

const pretty = (id: string) => {
  const m = /claude-([a-z]+)-(\d+)(?:-(\d{1,2})(?!\d))?/.exec(id)
  if (!m) return id
  const [, name = '', major, minor] = m
  return `${name[0]!.toUpperCase()}${name.slice(1)} ${major}${minor ? `.${minor}` : ''}`
}

// Same width as what it covers, so nothing beside it moves.
const fit = (text: string, width: number) => {
  const cut = text.slice(0, width)
  return cut.padStart(Math.floor((width + cut.length) / 2)).padEnd(width)
}

const NO_REPO = ['⎇ no git', '(no git)']

// Reads the whole transcript: only for a session not counted yet.
const seed = async ($: EngineInterface) => {
  const id = await $.session.id()
  const { transcriptPath } = await $.session.info()
  const { stdout } = await $.process.run(['jq', '-rnR', COUNT, transcriptPath])
  const [total = 0, compactions = 0] = stdout.trim().split(' ').map(n => Number(n) || 0)
  const counted: Count = { id, total, compactions }
  await update($, count, () => counted)
}

const readGit = async ($: EngineInterface) => {
  const cwd = await $.session.cwd()
  // No optional locks: a background read must not block the person's own git.
  const run = (...args: string[]) => $.process.run(['git', '--no-optional-locks', '-C', cwd, ...args])
  const branch = await run('branch', '--show-current')
  let parts = NO_REPO
  if (branch.exitCode === 0) {
    const { stdout } = await run('diff', 'HEAD', '--shortstat')
    const added = /(\d+) insertion/.exec(stdout)?.[1] ?? 0
    const removed = /(\d+) deletion/.exec(stdout)?.[1] ?? 0
    parts = [`⎇ ${branch.stdout.trim() || 'detached'}`, `(+${added},-${removed})`]
  }
  const shown = await read($, git)
  if (shown.join() !== parts.join()) await update($, git, () => parts)
}

// A turn says which effort it ran at; until then, what the settings hold for the model.
const readEffort = async ($: EngineInterface) => {
  const model = (await $.session.model()).replace(/\[.*$/, '')
  let level = await $.env.get('CLAUDE_CODE_EFFORT_LEVEL')
  for (const source of ['local', 'project', 'user'] as const) {
    const held = (await $.settings.read({ source })) as {
      effortLevel?: string
      modelSettings?: Record<string, { effortLevel?: string } | undefined>
    }
    level ??= held.modelSettings?.[model]?.effortLevel ?? held.effortLevel
  }
  await update($, effort, () => level ?? '')
}

let lastModel = ''

// The model can change without a command (a shortcut, a fallback).
const refreshModel = async ($: EngineInterface) => {
  const model = await $.session.model()
  if (model === lastModel) return
  lastModel = model
  await readEffort($)
}

let isReading = false

// Off the hook's own path, one at a time, so a slow repository delays nothing.
const refreshGit = ($: EngineInterface) => {
  if (isReading) return
  isReading = true
  void readGit($)
    .catch(() => {})
    .finally(() => (isReading = false))
}

export const register: Register = on => {
  let hidden: string[] = []

  on('session.start', async ($, e, next) => {
    await $.command.register({
      name: 'bars',
      description: 'Show or hide the 5h and W bars: /bars [5h|w]',
    })
    const stored = await $.store.get('hidden')
    hidden = Array.isArray(stored) ? (stored as string[]) : []
    const started = await next(e)

    // A reload of the mod keeps its count; only another session is read anew.
    if ((await read($, count))?.id !== (await $.session.id())) void seed($).catch(() => {})
    void refreshModel($).catch(() => {})
    refreshGit($)
    // Idle upkeep: redraw the countdowns, and look at git only inside a repository.
    $.clock.every(10_000, () => {
      $.ui.invalidate('ui.render')
      void refreshModel($).catch(() => {})
      void read($, git).then(parts => {
        if (parts[0] !== NO_REPO[0]) refreshGit($)
      })
    })

    return started
  })

  // /clear, /resume, /branch and /rewind swap the transcript under the count.
  on('session.load', async ($, e, next) => {
    const loaded = await next(e)
    await seed($).catch(() => {})

    return loaded
  })

  on('turn.step', async function* ($, e, next) {
    if (e.agentId !== undefined) return yield* next(e)

    const level = String(e.effort ?? '')
    if ((await read($, effort)) !== level) await update($, effort, () => level)
    const answered = yield* next(e)
    const u = answered.usage
    if (u) {
      const spent =
        u.input_tokens + u.output_tokens + u.cache_read_input_tokens + u.cache_creation_input_tokens
      await update($, count, c => c && { ...c, total: c.total + spent })
    }

    return answered
  })

  on('turn.complete', ($, e, next) => {
    if (e.agentId === undefined) refreshGit($)

    return next(e)
  })

  on('session.compact', async ($, e, next) => {
    const done = await next(e)
    if (e.trigger !== 'precompute' && e.agentId === undefined && done.skip === undefined) {
      await update($, count, c => c && { ...c, compactions: c.compactions + 1 })
    }

    return done
  })

  on('session.measure', ($, e, next) => {
    $.ui.invalidate('ui.render')

    return next(e)
  })

  // /model and /effort, shown at once and not at the next turn. Only the row they
  // leave says what was picked (`max` is not saved anywhere).
  on('session.append', { door: 'command' }, async ($, e, next) => {
    const [block] = e.message.content
    const said = block?.type === 'text' ? /^<local-command-stdout>Set effort level to `?(\w+)|^<local-command-stdout>Set model(?:.* with `?(\w+)`? effort)?/.exec(block.text) : null
    if (!said) return next(e)

    const done = await next(e)
    const level = said[1] ?? said[2]
    lastModel = await $.session.model()
    await (level ? update($, effort, () => level) : readEffort($)).catch(() => {})
    $.ui.invalidate('ui.render')

    return done
  })

  on('command.run', { command: 'bars' }, async ($, e) => {
    const arg = e.args.trim().toLowerCase()
    const picked = arg === '5h' ? ['5h'] : arg === 'w' ? ['W'] : arg === '' ? ['5h', 'W'] : []
    if (picked.length === 0) return { text: 'Usage: /bars [5h|w]' }

    const hide = picked.some(n => !hidden.includes(n))
    const rest = hidden.filter(n => !picked.includes(n))
    hidden = hide ? [...rest, ...picked] : rest
    await $.store.set('hidden', hidden)
    $.ui.invalidate('ui.render')

    return { text: `${picked.join(' and ')} ${hide ? 'hidden' : 'shown'}.` }
  })

  on('ui.render', { component: 'StatusLine' }, async ($, e) => {
    const now = await $.clock.now()
    const counted = await read($, count)
    const gitParts = await read($, git)
    const model = pretty(await $.session.model())
    const level = await read($, effort)
    const { context, rateLimits, startedAt } = await $.session.usage()
    const { Box, Text } = $.ui.resolve(e)

    // `over` covers `text` while the pointer is on it.
    const hover = (key: string, text: string, over: string, color?: string) => (
      <Box key={key}>
        <Box>
          <Text color={color}>{text}</Text>
        </Box>
        <Box position="absolute" left={0} top={0} display="none" hover={{ display: 'flex' }}>
          <Text color={color}>{fit(over, text.length)}</Text>
        </Box>
      </Box>
    )
    const sep = <Text dimColor> | </Text>
    const bar = (name: string, color: string, percent: number, detail: string) => {
      const full = Math.min(WIDTH, Math.max(0, Math.round((percent / 100) * WIDTH)))
      return (
        <Box key={`bar-${name}`}>
          {sep}
          <Text>{name}: </Text>
          {hover(name, `[${'█'.repeat(full)}${'░'.repeat(WIDTH - full)}]`, `[${fit(detail, WIDTH)}]`, color)}
        </Box>
      )
    }
    const limit = (name: string, color: string, kind: string) => {
      const found = rateLimits.find(r => r.kind === kind)
      if (!found || hidden.includes(name)) return null
      const reset = found.resetsAt ? ` · ${left(Date.parse(found.resetsAt) - now)}` : ''
      return bar(name, color, found.percentUsed, `${Math.round(found.percentUsed)}%${reset}`)
    }
    const percent = context.percent ?? 0

    return (
      <Box flexDirection="row" flexWrap="wrap" justifyContent="space-between" width={e.props.columns}>
        <Box>
          <Text color="planMode">{model}</Text>
          {level ? <Text color="warning"> ({level})</Text> : null}
          {gitParts.map(part => (
            <Box key={part}>
              {sep}
              <Text>{part}</Text>
            </Box>
          ))}
        </Box>
        <Box>
          <Text color="warning">↻ {counted?.compactions ?? 0}</Text>
          {sep}
          {hover('total', `Total: ${short(counted?.total ?? 0)}`, `Up ${left(now - startedAt)}`)}
          {bar('Ctx', 'permission', percent, `${percent}% · ${short(context.tokens ?? 0)}/${short(context.window)}`)}
          {limit('5h', 'success', 'five_hour')}
          {limit('W', 'autoAccept', 'seven_day')}
        </Box>
      </Box>
    )
  })
}
