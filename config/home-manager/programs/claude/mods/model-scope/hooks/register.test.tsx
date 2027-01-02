import { expect, test } from 'claude-code/testing'

const USER = '/cfg/settings.json'
const HERE = '/repo/.claude/settings.local.json'
const GLOBAL = { model: 'sonnet', theme: 'dark', modelSettings: { 'claude-sonnet-5-6': { effortLevel: 'medium' } } }

// Stands for the engine: `saves` is what the command writes to the user settings.
const engine = (on: any, saves: object) => {
  const files: Record<string, string> = { [USER]: JSON.stringify(GLOBAL) }
  on('env.get', (_: any, e: any) => ({ value: e.name === 'CLAUDE_CONFIG_DIR' ? '/cfg' : undefined }))
  on('session.root', () => ({ value: '/repo' }))
  on('session.model', () => ({ value: 'claude-opus-5-6' }))
  on('fs.read', (_: any, e: any) => (files[e.path] === undefined ? { deny: 'ENOENT' } : { value: files[e.path] }))
  on('fs.write', (_: any, e: any) => {
    files[e.path] = e.text
    return { value: undefined }
  })
  on('command.run', () => {
    files[USER] = JSON.stringify({ ...GLOBAL, ...saves })
    return {}
  })
  return (path: string) => (files[path] === undefined ? undefined : JSON.parse(files[path]!))
}

const run = async ($: any, command: string, said: string) => {
  await $.command.run({ command, args: '' })
  const text = `<local-command-stdout>${said}</local-command-stdout>`
  const row = { type: 'user', role: 'user', content: [{ type: 'text', text }] }
  await $.session.append({ message: row, door: 'command', origin: { kind: 'unclassified' }, uuid: 'u' })
}

test('Enter leaves the global default alone', async ($, on) => {
  const held = engine(on, { model: 'opus', theme: 'light' })
  await run($, 'model', 'Set model to `Opus 5.6` and saved as your default for new sessions')
  expect(held(USER)).toEqual({ ...GLOBAL, theme: 'light' })
  expect(held(HERE)).toBeUndefined()
})

test('s saves the model and effort for the project', async ($, on) => {
  const held = engine(on, {})
  await run($, 'model', 'Set model to `Opus 5.6` for this session only with `xhigh` effort')
  expect(held(HERE)).toEqual({ model: 'opus', effortLevel: 'xhigh' })
  await run($, 'effort', 'Set effort level to low (this session only): Quick')
  expect(held(HERE)).toEqual({ model: 'opus', effortLevel: 'low' })
  expect(held(USER)).toEqual(GLOBAL)
})

test('max is not stored', async ($, on) => {
  const held = engine(on, {})
  await run($, 'effort', 'Set effort level to max (this session only): Maximum')
  expect(held(HERE)).toBeUndefined()
})
