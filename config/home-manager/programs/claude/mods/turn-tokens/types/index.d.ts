export type Spent = { durationMs: number; input: number; cached: number; output: number }

declare module 'claude-code' {
  interface PluginState {
    'turn-tokens': { turns: Spent[] }
  }
}
