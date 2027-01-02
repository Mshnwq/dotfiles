import { expect, test } from 'claude-code/testing'

const STATUS = {
  plugin: 'status-toggles',
  surface: 'terminal',
  component: 'StatusLine',
  requestId: 'status',
  props: { text: null, isManaged: false, isWorking: false, maxRows: 5, columns: 160 },
} as const

const USAGE = {
  model: 'm',
  input_tokens: 1_000,
  output_tokens: 9_000,
  cache_read_input_tokens: 80_000,
  cache_creation_input_tokens: 10_000,
}

// Stands for the engine; returns the commands the mod ran.
const engine = (on: any, { isRepo = false } = {}) => {
  const ran: string[] = []
  const session = { id: 'one', model: 'claude-opus-5-6' }
  on('command.register', () => ({ value: { command: 'bars' } }))
  on('session.start', (_: any, e: any) => ({ cwd: e.cwd }))
  // A stand-in may only answer `skip` here, so the swap is made by hand.
  on('session.load', () => {
    session.id = 'two'
    return { skip: 'test' }
  })
  on('session.id', () => ({ value: session.id }))
  on('session.info', () => ({ value: { transcriptPath: `/${session.id}` } }))
  on('session.cwd', () => ({ value: '/' }))
  on('session.model', () => ({ value: session.model }))
  on('env.get', () => ({ value: undefined }))
  on('settings.read', (_: any, e: any) => ({
    value: e.source === 'user' ? { modelSettings: { 'claude-opus-5-6': { effortLevel: 'xhigh' } } }
      : e.source === 'project' ? { modelSettings: { 'claude-sonnet-5-6': { effortLevel: 'low' } } } : {},
  }))
  on('session.append', (_: any, e: any, next: any) => {
    if (/Sonnet/.test(e.message.content[0].text)) session.model = 'claude-sonnet-5-6'
    return next(e)
  })
  on('session.usage', () => ({
    value: {
      startedAt: -8_040_000,
      context: { window: 1_000_000, tokens: 90_000, percent: 9 },
      rateLimits: [
        { kind: 'five_hour', percentUsed: 23, resetsAt: '1970-01-01T02:14:00Z' },
        { kind: 'seven_day', percentUsed: 41, resetsAt: '1970-01-04T05:00:00Z' },
      ],
    },
  }))
  on('session.compact', (_: any, e: any) => ({ messages: e.messages }))
  on('clock.now', () => ({ value: 0 }))
  on('clock.every', () => ({ value: undefined }))
  on('store.get', () => ({ value: undefined }))
  on('store.set', () => ({ value: undefined }))
  on('turn.complete', (_: any, e: any) => ({ text: e.answer }))
  on('turn.step', async function* (_: any, e: any) {
    return { turnId: e.turnId, index: e.index, answer: '', toolUses: [], stopReason: 'end_turn', usage: USAGE }
  })
  on('process.run', (_: any, e: any) => {
    const isJq = e.argv[0] === 'jq'
    ran.push(isJq ? 'jq' : 'git')
    const stdout = isJq
      ? e.argv.at(-1) === '/one' ? '4400000 1\n' : '200000 0\n'
      : e.argv.includes('diff') ? ' 1 file changed, 12 insertions(+), 3 deletions(-)\n' : 'main\n'
    return {
      value: {
        exitCode: isJq || isRepo ? 0 : 128,
        stdout: isJq || isRepo ? stdout : '',
        stderr: '',
        isStdoutTruncated: false,
        isStderrTruncated: false,
      },
    }
  })
  return ran
}

const settle = async () => {
  for (let i = 0; i < 200; i++) await Promise.resolve()
}
const start = async ($: any) => {
  await $.session.start({ cwd: '/', surface: 'terminal', isInteractive: true })
  await settle()
}
const step = async ($: any, more = {}) => {
  const s = $.turn.step({ turnId: 't', index: 0, model: 'm', effort: 'high', messageCount: 1, ...more })
  for await (const _ of s);
  await settle()
}
const shows = async ($: any, ...texts: RegExp[]) => {
  const ui = await $.ui.mount(STATUS)
  for (const text of texts) expect(await ui.find({ type: 'Text', text })).toBeDefined()
  await ui.unmount()
}

test('draws everything, hover details included', async ($, on) => {
  engine(on)
  await start($)
  await shows($, /Opus 5\.6/, /no git/, /↻ 1/, /Total: 4\.4M/, /Up 2h 14m/, /9% · 90k\/1\.0M/, /23% · 2h 14m/, /41% · 3d 5h/)
})

test('counts responses and compactions without reading the transcript again', async ($, on) => {
  const ran = engine(on)
  await start($)
  await step($)
  await step($)
  await step($, { agentId: 'sub' })
  await $.turn.complete({ turnId: 't', answer: '', durationMs: 1, isAborted: false, reason: 'answer' })
  await $.session.compact({ trigger: 'manual', messages: [{ role: 'user', text: 'hi', toolUses: [] }] })
  await settle()

  await shows($, /Total: 4\.6M/, /↻ 2/, /\(high\)/)
  expect(ran.filter(c => c === 'jq').length).toBe(1)
})

test('another session is counted afresh', async ($, on) => {
  engine(on)
  await start($)
  await $.session.load({})
  await settle()
  await shows($, /Total: 200k/, /↻ 0/)
})

test('git shows the branch and its changes', async ($, on) => {
  engine(on, { isRepo: true })
  await start($)
  await shows($, /⎇ main/, /\(\+12,-3\)/)
})

test('/bars hides and shows a bar', async ($, on) => {
  engine(on)
  await start($)
  await $.command.run({ command: 'bars', args: 'w' } as any)
  const ui = await $.ui.mount(STATUS)
  expect(await ui.find({ type: 'Text', text: /41%/ })).toBeUndefined()
  expect(await ui.find({ type: 'Text', text: /23%/ })).toBeDefined()
  await ui.unmount()
  await $.command.run({ command: 'bars', args: 'w' } as any)
  await shows($, /41%/)
})

// The row a command leaves, as Claude Code 2.1.358 writes it.
const said = async ($: any, output: string) => {
  const text = `<local-command-stdout>${output}</local-command-stdout>`
  const row = { type: 'user', role: 'user', content: [{ type: 'text', text }] }
  await $.session.append({ message: row, door: 'command', origin: { kind: 'unclassified' }, uuid: 'u' })
}

test('the effort shows before the first turn and follows /effort and /model', async ($, on) => {
  engine(on)
  await start($)
  await shows($, /Opus 5\.6/, /\(xhigh\)/)
  await said($, 'Set effort level to max (this session only): Maximum capability')
  await shows($, /\(max\)/)
  await said($, 'Set model to `Sonnet 5.6` for this session only')
  await shows($, /Sonnet 5\.6/, /\(low\)/)
  await said($, 'Set model to `Sonnet 5.6` for this session only with `high` effort')
  await shows($, /\(high\)/)
})
