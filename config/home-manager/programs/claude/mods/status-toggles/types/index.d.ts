export type Count = { id: string; total: number; compactions: number }

declare module 'claude-code' {
  interface PluginState {
    'status-toggles': { count: Count | null; git: string[]; effort: string }
  }
}
