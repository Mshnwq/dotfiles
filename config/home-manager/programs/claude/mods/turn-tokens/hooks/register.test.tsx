import { expect, test } from 'claude-code/testing'

test('the duration line shows its turn tokens', async ($, on) => {
  on('turn.complete', (_, e) => ({ text: e.answer }))
  on('ui.render', () => ({ type: 'Text', children: ['Crunched for 32s'] }))

  await $.turn.complete({
    turnId: 't',
    answer: '',
    durationMs: 32000,
    isAborted: false,
    reason: 'answer',
    usage: {
      model: 'm',
      input_tokens: 100,
      output_tokens: 1500,
      cache_read_input_tokens: 40000,
      cache_creation_input_tokens: 900,
    },
  })

  const ui = await $.ui.mount({
    plugin: 'turn-tokens',
    surface: 'terminal',
    component: 'TurnDuration',
    requestId: 'x',
    props: { word: 'Crunched', durationMs: 32000 },
  })

  expect(await ui.find({ type: 'Text', text: /1\.5k out · 41\.0k in \(40\.0k cached\)/ })).toBeDefined()
  await ui.unmount()
})
