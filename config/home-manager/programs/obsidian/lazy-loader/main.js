// Obsidian loads community plugins one by one before the window is usable. This
// loads the ones left out of community-plugins.json once the layout is ready.
// Nix fills in the ids, in load order (lazyPlugins in programs/obsidian/default.nix).
const { Plugin } = require("obsidian");

const PLUGIN_IDS = @pluginIds@;
const RERENDER = "post-processor-change";

const nextTask = () => new Promise((resolve) => setTimeout(resolve, 0));

module.exports = class LazyLoader extends Plugin {
  onload() {
    this.app.workspace.onLayoutReady(() => this.loadPlugins());
  }

  onunload() {
    this.stopped = true;
  }

  async loadPlugins() {
    const { plugins, workspace } = this.app;
    // Every code-block plugin asks open notes to re-render when it loads. Hold
    // those requests back and send a single one at the end.
    const trigger = workspace.trigger;
    let rerender = false;
    workspace.trigger = function (name, ...args) {
      if (name === RERENDER) rerender = true;
      else trigger.call(this, name, ...args);
    };
    try {
      for (const id of PLUGIN_IDS) {
        await nextTask(); // let the window paint and take input in between
        if (this.stopped) break;
        await plugins.enablePlugin(id); // reports its own errors
      }
    } finally {
      workspace.trigger = trigger;
      if (rerender) workspace.trigger(RERENDER);
    }
  }
};
