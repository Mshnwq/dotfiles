import { atom, read, update } from 'claude-code'
import type { Register } from 'claude-code'

import type { Spent } from '../types'

const turns = atom({ plugin: 'turn-tokens', key: 'turns' } as const, [])

const short = (n: number) =>
  n < 1000 ? `${n}` : n < 1e6 ? `${(n / 1000).toFixed(1)}k` : `${(n / 1e6).toFixed(2)}M`

export const register: Register = on => {
  on('turn.complete', async ($, e, next) => {
    const u = e.usage
    if (e.agentId === undefined && u !== undefined) {
      const spent: Spent = {
        durationMs: e.durationMs,
        input: u.input_tokens + u.cache_creation_input_tokens + u.cache_read_input_tokens,
        cached: u.cache_read_input_tokens,
        output: u.output_tokens,
      }
      await update($, turns, list => [...list, spent].slice(-200))
    }

    return next(e)
  })

  on('ui.render', { component: 'TurnDuration' }, async ($, e, next) => {
    // The line names no turn, so match on its duration.
    const spent = (await read($, turns)).findLast(
      t => Math.abs(t.durationMs - e.props.durationMs) < 500,
    )
    if (spent === undefined) return next(e)

    const { Box, Text } = $.ui.resolve(e)

    return (
      <Box flexDirection="column">
        {await next(e)}
        <Text dimColor>
          {'  '}{short(spent.output)} out · {short(spent.input)} in ({short(spent.cached)} cached)
        </Text>
      </Box>
    )
  })
}
