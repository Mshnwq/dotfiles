// Toggles body.transparent-editor (styles.css). Seeing the desktop needs the
// transparent-window Obsidian patch in programs/obsidian/default.nix.
// State is per vault, in this plugin's data.json (not managed by Nix).
const { Plugin } = require("obsidian");

module.exports = class EditorTransparency extends Plugin {
  async onload() {
    this.enabled = (await this.loadData())?.enabled ?? true;
    this.apply();
    this.addCommand({
      id: "toggle",
      name: "Toggle editor transparency",
      callback: () => this.set(!this.enabled),
    });
  }

  async set(enabled) {
    this.enabled = enabled;
    this.apply();
    await this.saveData({ enabled });
  }

  apply() {
    document.body.toggleClass("transparent-editor", this.enabled);
  }

  onunload() {
    document.body.removeClass("transparent-editor");
  }
};
