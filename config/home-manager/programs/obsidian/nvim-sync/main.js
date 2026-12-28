// Scrolls together with Neovim (lua/configs/obsidian_sync.lua in the nvchad
// repo) over a unix socket named after the vault, one JSON message per line:
//   both ways       {"path": "note.md", "line": 12, "at": "center"}
//   Neovim tells    {"sync": true}   whether it is syncing
//   Obsidian asks   {"sync": false}  to turn it on or off
// "line" is the one in the middle of the view; "at" is "top" or "bottom" when
// the view is at that end of the note.
const { Plugin, Notice } = require("obsidian");
const { EditorView } = require("@codemirror/view");
const net = require("net");
const fs = require("fs");

const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

const scroller = (view) =>
  view.getMode() === "preview"
    ? view.previewMode.containerEl.querySelector(".markdown-preview-view")
    : view.editor.cm.scrollDOM;

// the note line in the middle of the view, and whether it is at either end
function position(view) {
  const el = scroller(view);
  if (el.scrollTop <= 1) return { line: 0, at: "top" };
  const rect = el.getBoundingClientRect();
  const middle = rect.top + rect.height / 2;
  let line;
  if (view.getMode() === "preview") {
    // only the sections near the view are in the page
    for (const section of view.previewMode.renderer.sections) {
      if (!section.el.isConnected) continue;
      const box = section.el.getBoundingClientRect();
      if (box.top > middle) break;
      const part = box.height ? Math.min(1, (middle - box.top) / box.height) : 0;
      line = section.start.line + part * (section.end.line - section.start.line);
    }
  } else {
    const { cm } = view.editor;
    const block = cm.lineBlockAtHeight(middle - cm.documentTop);
    line = cm.state.doc.lineAt(block.from).number - 1;
  }
  if (line === undefined) return;
  const end = el.scrollTop + el.clientHeight >= el.scrollHeight - 2;
  return { line, at: end ? "bottom" : "center" };
}

function scrollTo(view, { line, at }) {
  if (at === "top") {
    scroller(view).scrollTop = 0;
    return;
  }
  if (view.getMode() === "preview") {
    // brings the line into the page, at the top of the view
    view.previewMode.applyScroll(line);
    const el = scroller(view);
    el.scrollTop =
      at === "bottom"
        ? el.scrollHeight
        : el.scrollTop - el.clientHeight / 2;
  } else {
    const { cm } = view.editor;
    const number = Math.min(Math.max(Math.floor(line) + 1, 1), cm.state.doc.lines);
    cm.dispatch({
      effects: EditorView.scrollIntoView(cm.state.doc.line(number).from, {
        y: at === "bottom" ? "end" : "center",
      }),
    });
  }
}

module.exports = class NvimSync extends Plugin {
  onload() {
    const runtime = process.env.XDG_RUNTIME_DIR;
    if (!runtime) return;
    this.socket = `${runtime}/nvim-obsidian-${this.app.vault.getName()}.sock`;
    // left behind if Obsidian was killed
    fs.rmSync(this.socket, { force: true });
    // every connected Neovim, and whether it is syncing
    this.connections = new Map();
    this.server = net.createServer((connection) => {
      let buffer = "";
      this.connections.set(connection, false);
      connection.on("close", () => this.connections.delete(connection));
      connection.on("error", () => {});
      connection.on("data", (data) => {
        const lines = (buffer + data).split("\n");
        buffer = lines.pop();
        for (const line of lines) this.receive(connection, line);
      });
    });
    this.server.on("error", (error) => console.error("nvim-sync", error));
    this.server.listen(this.socket);
    // scroll events do not bubble: catch them on the way down
    this.registerDomEvent(document, "scroll", (event) => this.report(event), {
      capture: true,
    });
    this.addCommand({
      id: "toggle",
      name: "Toggle scroll sync",
      callback: () => this.toggle(),
    });
  }

  receive(connection, line) {
    try {
      const message = JSON.parse(line);
      if ("sync" in message) this.connections.set(connection, message.sync);
      else this.queue(message);
    } catch (error) {
      console.error("nvim-sync", error);
    }
  }

  syncing() {
    return [...this.connections].filter(([, sync]) => sync).map(([c]) => c);
  }

  toggle() {
    if (!this.connections.size) {
      new Notice("No Neovim with a note of this vault is connected");
      return;
    }
    const sync = !this.syncing().length;
    for (const connection of this.connections.keys()) {
      this.connections.set(connection, sync);
      connection.write(`${JSON.stringify({ sync })}\n`);
    }
    new Notice(`Neovim scroll sync ${sync ? "on" : "off"}`);
  }

  // tell Neovim where the user scrolled to, at most every 30 ms
  report(event) {
    if (this.timer || !this.syncing().length) return;
    const target = event.target;
    // a timer: animation frames stall while the window is in the background
    this.timer = setTimeout(() => {
      this.timer = null;
      // our own scrolling: sending it back would make the two ends chase
      if (this.busy || Date.now() < this.quietUntil) return;
      const view = this.app.workspace
        .getLeavesOfType("markdown")
        .map((leaf) => leaf.view)
        .find((v) => v.containerEl?.contains(target));
      const at = view?.file && position(view);
      if (!at) return;
      const message = `${JSON.stringify({ path: view.file.path, ...at })}\n`;
      for (const connection of this.syncing()) connection.write(message);
    }, 30);
  }

  // one at a time: positions arriving while a note opens replace each other
  async queue(message) {
    this.next = message;
    if (this.busy) return;
    this.busy = true;
    while (this.next) {
      const newest = this.next;
      this.next = null;
      try {
        await this.follow(newest);
      } catch (error) {
        console.error("nvim-sync", error);
      }
    }
    this.busy = false;
  }

  async follow(message) {
    const { workspace, vault } = this.app;
    const leaves = workspace.getLeavesOfType("markdown");
    let leaf = leaves.find((l) => l.view.file?.path === message.path);
    if (!leaf) {
      const file = vault.getFileByPath(message.path);
      if (!file) return;
      leaf = leaves[0] ?? workspace.getLeaf();
      await leaf.openFile(file, { active: false });
      // a note that just opened ignores a scroll until it has rendered
      await pause(200);
    }
    // bring a background tab forward, without taking focus
    await workspace.revealLeaf(leaf);
    this.quietUntil = Date.now() + 300;
    scrollTo(leaf.view, message);
  }

  onunload() {
    clearTimeout(this.timer);
    this.connections?.forEach((_, connection) => connection.destroy());
    this.server?.close();
    if (this.socket) fs.rmSync(this.socket, { force: true });
  }
};
