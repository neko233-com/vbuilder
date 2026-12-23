'use strict';
// Minimal dependency-free LSP client for `vbuilder lsp --stdio` plus native editor launcher.
const vscode = require('vscode');
const cp = require('child_process');

let client = null;
let output = null;

function executablePath() {
  return vscode.workspace.getConfiguration('vbuilder').get('executablePath') || 'vbuilder';
}

function spawnServer(context) {
  const exe = executablePath();
  const proc = cp.spawn(exe, ['lsp', '--stdio'], { stdio: ['pipe', 'pipe', 'pipe'] });
  if (output) output.appendLine(`[vbuilder] spawned ${exe} (pid=${proc.pid})`);
  let buf = Buffer.alloc(0);
  const pending = new Map();
  let seq = 1;
  const docVersions = new Map();
  const diags = vscode.languages.createDiagnosticCollection('vbuilder-pipe');

  function send(msg) {
    const body = Buffer.from(JSON.stringify(msg), 'utf8');
    proc.stdin.write(`Content-Length: ${body.length}\r\n\r\n`);
    proc.stdin.write(body);
  }

  function request(method, params) {
    const id = seq++;
    return new Promise((resolve) => {
      pending.set(id, resolve);
      send({ jsonrpc: '2.0', id, method, params });
    });
  }

  function handleMessage(obj) {
    if (obj.method === 'textDocument/publishDiagnostics' && obj.params) {
      const uri = vscode.Uri.parse(obj.params.uri);
      const items = (obj.params.diagnostics || []).map((d) => {
        const sev = (d.severity || 1) === 1 ? vscode.DiagnosticSeverity.Error : vscode.DiagnosticSeverity.Warning;
        return new vscode.Diagnostic(
          new vscode.Range(d.range.start.line, d.range.start.character, d.range.end.line, d.range.end.character),
          d.message || '',
          sev
        );
      });
      diags.set(uri, items);
    }
    if (typeof obj.id !== 'undefined' && pending.has(obj.id)) {
      const resolve = pending.get(obj.id);
      pending.delete(obj.id);
      resolve(obj.result);
    }
  }

  proc.stdout.on('data', (chunk) => {
    buf = Buffer.concat([buf, chunk]);
    for (;;) {
      const hdrEnd = buf.indexOf('\r\n\r\n');
      if (hdrEnd < 0) break;
      const header = buf.slice(0, hdrEnd).toString('ascii');
      const m = /Content-Length:\s*(\d+)/i.exec(header);
      if (!m) { buf = buf.slice(hdrEnd + 4); continue; }
      const n = parseInt(m[1], 10);
      if (buf.length < hdrEnd + 4 + n) break;
      const body = buf.slice(hdrEnd + 4, hdrEnd + 4 + n).toString('utf8');
      buf = buf.slice(hdrEnd + 4 + n);
      try { handleMessage(JSON.parse(body)); } catch (e) { if (output) output.appendLine(String(e)); }
    }
  });

  function toLspRange(r) {
    return { start: { line: r.start.line, character: r.start.character }, end: { line: r.end.line, character: r.end.character } };
  }
  function fromLspRange(r) {
    return new vscode.Range(r.start.line, r.start.character, r.end.line, r.end.character);
  }
  function td(uri) { return { uri: uri.toString() }; }

  const selector = { language: 'vbuilder-pipe' };
  const disposables = [diags];

  disposables.push(vscode.workspace.onDidOpenTextDocument((doc) => {
    if (doc.languageId !== 'vbuilder-pipe') return;
    docVersions.set(doc.uri.toString(), doc.version);
    send({ jsonrpc: '2.0', method: 'textDocument/didOpen', params: { textDocument: { uri: doc.uri.toString(), languageId: doc.languageId, version: doc.version, text: doc.getText() } } });
  }));
  disposables.push(vscode.workspace.onDidChangeTextDocument((e) => {
    if (e.document.languageId !== 'vbuilder-pipe') return;
    send({ jsonrpc: '2.0', method: 'textDocument/didChange', params: { textDocument: { uri: e.document.uri.toString(), version: e.document.version }, contentChanges: [{ text: e.document.getText() }] } });
  }));
  disposables.push(vscode.workspace.onDidCloseTextDocument((doc) => {
    if (doc.languageId !== 'vbuilder-pipe') return;
    docVersions.delete(doc.uri.toString());
    send({ jsonrpc: '2.0', method: 'textDocument/didClose', params: { textDocument: td(doc.uri) } });
    diags.delete(doc.uri);
  }));

  disposables.push(vscode.languages.registerCompletionItemProvider(selector, {
    async provideCompletionItems(doc, pos) {
      const res = await request('textDocument/completion', { textDocument: td(doc.uri), position: { line: pos.line, character: pos.character } });
      const list = Array.isArray(res) ? res : (res && Array.isArray(res.items) ? res.items : []);
      return list.map((it) => {
        const ci = new vscode.CompletionItem(it.label, it.kind === 3 ? vscode.CompletionItemKind.Function : it.kind === 6 ? vscode.CompletionItemKind.Variable : it.kind === 14 ? vscode.CompletionItemKind.Keyword : vscode.CompletionItemKind.Snippet);
        if (it.insertText) ci.insertText = it.insertTextFormat === 2 ? new vscode.SnippetString(it.insertText) : it.insertText;
        if (it.detail) ci.detail = it.detail;
        return ci;
      });
    }
  }, '(', '|', '.'));

  disposables.push(vscode.languages.registerHoverProvider(selector, {
    async provideHover(doc, pos) {
      const res = await request('textDocument/hover', { textDocument: td(doc.uri), position: { line: pos.line, character: pos.character } });
      if (!res || !res.contents) return null;
      const val = typeof res.contents === 'string' ? res.contents : res.contents.value;
      return new vscode.Hover(new vscode.MarkdownString(val));
    }
  }));

  disposables.push(vscode.languages.registerDefinitionProvider(selector, {
    async provideDefinition(doc, pos) {
      const res = await request('textDocument/definition', { textDocument: td(doc.uri), position: { line: pos.line, character: pos.character } });
      if (!res || !res.uri || !res.range) return null;
      return new vscode.Location(vscode.Uri.parse(res.uri), fromLspRange(res.range));
    }
  }));

  disposables.push(vscode.languages.registerDocumentSymbolProvider(selector, {
    async provideDocumentSymbols(doc) {
      const res = await request('textDocument/documentSymbol', { textDocument: td(doc.uri) });
      if (!Array.isArray(res)) return [];
      return res.map((s) => {
        const kind = s.kind === 12 ? vscode.SymbolKind.Module : vscode.SymbolKind.Variable;
        return new vscode.DocumentSymbol(s.name, s.detail || '', kind, fromLspRange(s.range || s.selectionRange), fromLspRange(s.selectionRange || s.range));
      });
    }
  }));

  disposables.push(vscode.languages.registerDocumentFormattingEditProvider(selector, {
    async provideDocumentFormattingEdits(doc) {
      const res = await request('textDocument/formatting', { textDocument: td(doc.uri), options: { tabSize: 2, insertSpaces: true } });
      if (!Array.isArray(res)) return [];
      return res.map((e) => vscode.TextEdit.replace(fromLspRange(e.range), e.newText));
    }
  }));

  disposables.push(vscode.commands.registerCommand('vbuilder.runInGui', async (uri) => {
    let target = uri;
    if (!target) {
      const ed = vscode.window.activeTextEditor;
      if (ed) { await ed.document.save(); target = ed.document.uri; }
    }
    if (!target) return;
    const guiExe = executablePath().replace(/vbuilder(\.exe)?$/i, (m, ext) => `vbuilder-gui${ext || ''}`);
    const fs = require('fs');
    const actualGui = fs.existsSync(guiExe) ? guiExe : (process.platform === 'win32' ? 'vbuilder-gui.exe' : 'vbuilder-gui');
    cp.spawn(actualGui, [target.fsPath], { detached: true, stdio: 'ignore' }).unref();
  }));

  proc.on('exit', (code) => {
    if (output) output.appendLine(`[vbuilder] LSP exited with code ${code}`);
    for (const resolve of pending.values()) resolve(null);
    pending.clear();
  });

  request('initialize', { processId: process.pid, rootUri: null, capabilities: { textDocument: { hover: {}, completion: {}, documentSymbol: {}, definition: {}, formatting: {}, publishDiagnostics: {} } } }).then(() => {
    send({ jsonrpc: '2.0', method: 'initialized', params: {} });
    for (const doc of vscode.workspace.textDocuments) {
      if (doc.languageId === 'vbuilder-pipe') {
        send({ jsonrpc: '2.0', method: 'textDocument/didOpen', params: { textDocument: { uri: doc.uri.toString(), languageId: doc.languageId, version: doc.version, text: doc.getText() } } });
      }
    }
  });

  return {
    dispose() {
      try { send({ jsonrpc: '2.0', id: seq++, method: 'shutdown', params: null }); } catch (_) {}
      try { send({ jsonrpc: '2.0', method: 'exit' }); } catch (_) {}
      setTimeout(() => { try { proc.kill(); } catch (_) {} }, 500);
      for (const d of disposables) d.dispose();
    }
  };
}

function activate(context) {
  output = vscode.window.createOutputChannel('vbuilder LSP');
  client = spawnServer(context);
  context.subscriptions.push({ dispose: () => { if (client) client.dispose(); } }, output);
  context.subscriptions.push(vscode.commands.registerCommand('vbuilder.restartServer', () => {
    if (client) client.dispose();
    client = spawnServer(context);
  }));
}

function deactivate() {
  if (client) client.dispose();
  client = null;
}

module.exports = { activate, deactivate };
