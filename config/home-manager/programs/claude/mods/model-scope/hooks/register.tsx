import type { EngineInterface, Register } from 'claude-code'

// /model and /effort without the global default:
//   Enter, or a typed value   this session only: what Claude saved is put back
//   s                         this project: .claude/settings.local.json, which ~/.config/git/ignore ignores
type Settings = Record<string, unknown>

const readJson = async ($: EngineInterface, path: string): Promise<Settings> => {
  const text = await $.fs.read(path).catch(() => '{}')
  return JSON.parse(text) as Settings
}

const userSettings = async ($: EngineInterface) =>
  `${(await $.env.get('CLAUDE_CONFIG_DIR')) ?? `${await $.env.get('HOME')}/.claude`}/settings.json`

// Only the keys these commands write; the rest of the file may have changed meanwhile.
const putBack = async ($: EngineInterface, path: string, before: Settings) => {
  const now = await readJson($, path)
  for (const key of ['model', 'modelSettings', 'effortLevel']) {
    if (key in before) now[key] = before[key]
    else delete now[key]
  }
  await $.fs.write(path, `${JSON.stringify(now, null, 2)}\n`)
}

const saveHere = async ($: EngineInterface, choice: Settings) => {
  const path = `${await $.session.root()}/.claude/settings.local.json`
  await $.fs.write(path, `${JSON.stringify({ ...(await readJson($, path)), ...choice }, null, 2)}\n`)
}

// What the settings held when the command started.
let before: Settings | undefined

// Claude's answer says which key was used.
const settle = async ($: EngineInterface, text: string) => {
  const held = before
  before = undefined
  if (!held) return

  if (/saved as your default/.test(text)) return putBack($, await userSettings($), held)
  if (!/this session only/.test(text)) return

  const choice: Settings = {}
  // The family, not the version, so the project moves on with new releases.
  if (text.includes('Set model to')) choice.model = (await $.session.model()).replace(/^claude-([a-z]+)-[\d-]+/, '$1')
  // `max` cannot be stored: it stays with the session.
  const level = /effort level to `?(\w+)|with `?(\w+)`? effort/.exec(text)?.slice(1).find(Boolean)
  if (level && /^(low|medium|high|xhigh)$/.test(level)) choice.effortLevel = level
  if (Object.keys(choice).length > 0) await saveHere($, choice)
}

export const register: Register = on => {
  for (const command of ['model', 'effort']) {
    on('command.run', { command }, async ($, e, next) => {
      before = await readJson($, await userSettings($))
      return next(e)
    })
  }

  on('session.append', { door: 'command' }, async ($, e, next) => {
    const [block] = e.message.content
    const text = block?.type === 'text' ? block.text : ''
    if (!/^<local-command-stdout>Set (model|effort)/.test(text)) return next(e)

    await settle($, text).catch(error => $.ui.log(`not applied: ${error}`))
    const shown = text
      .replace('for this session only', 'for this project')
      .replace('(this session only)', /to (max|ultracode)/.test(text) ? '(this session only)' : '(this project)')
      .replace('and saved as your default for new sessions', 'for this session only')
      .replace('saved as your default for new sessions', 'this session only')
    return next({ ...e, message: { ...e.message, content: [{ ...block, type: 'text', text: shown }] } })
  })
}
