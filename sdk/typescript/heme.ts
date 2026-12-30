// Heme extension SDK for TypeScript. Copy this file next to your extension.
// No dependencies. Runs unchanged on Bun, Node 22.18+ (23.6+ on 23.x), and Deno.

export const PROTOCOL_API = 1;
export const MAX_MESSAGE_BYTES = 4 * 1024 * 1024;

export type JsonValue =
  | string
  | number
  | boolean
  | null
  | JsonValue[]
  | { [key: string]: JsonValue };
export type Settings = Record<string, JsonValue>;

export type Tone = "info" | "success" | "error";

export interface OpenEffect {
  type: "open";
  target: string;
}
export interface RevealEffect {
  type: "reveal";
  path: string;
}
export interface CopyEffect {
  type: "copy";
  text: string;
}
export interface ToastEffect {
  type: "toast";
  message: string;
  tone: Tone;
}
export interface PushEffect {
  type: "push";
  view: View;
}
export interface PopEffect {
  type: "pop";
}
export interface CloseEffect {
  type: "close";
}
/** Runs a program in the user's terminal. Heme quotes the arguments. */
export interface TerminalEffect {
  type: "terminal";
  args: [string, ...string[]];
  cwd?: string;
}
/** Opens an installed app by its name, or the first installed one from a list. */
export interface LaunchEffect {
  type: "launch";
  app: string | [string, ...string[]];
}
export type Effect =
  | OpenEffect
  | RevealEffect
  | CopyEffect
  | ToastEffect
  | PushEffect
  | PopEffect
  | TerminalEffect
  | LaunchEffect
  | CloseEffect;

export interface Action {
  id: string;
  title: string;
  effects?: Effect[];
}

export interface Item {
  id: string;
  title: string;
  subtitle?: string;
  icon?: string;
  accessory?: string;
  keywords?: string[];
  actions?: Action[];
}

export interface Meta {
  label: string;
  value: string;
}

export interface ListView {
  type: "list";
  items: Item[];
  placeholder?: string;
  empty?: string;
}

export interface DetailView {
  type: "detail";
  markdown: string;
  metadata?: Meta[];
  actions?: Action[];
}

export interface Option {
  value: string;
  title: string;
}

export interface FieldBase {
  id: string;
  label: string;
  placeholder?: string;
  required?: boolean;
  error?: string;
}

export interface TextField extends FieldBase {
  type: "text" | "multiline" | "password";
  value?: string;
}

export interface CheckboxField extends FieldBase {
  type: "checkbox";
  value?: boolean;
}

export interface SelectField extends FieldBase {
  type: "select";
  options: Option[];
  value?: string;
}

export type Field = TextField | CheckboxField | SelectField;

export interface FormView {
  type: "form";
  id: string;
  submit_title: string;
  fields: Field[];
}

export type View = ListView | DetailView | FormView;

export type FieldValue = string | boolean;
export type FormValues = Record<string, FieldValue>;

export interface Reply {
  view?: View;
  effects?: Effect[];
}

export interface InitializeParams {
  api: number;
  heme_version: string;
  extension_id: string;
  settings: Settings;
  data_dir: string;
  cache_dir: string;
  appearance: string;
}

export interface OpenParams {
  command: string;
  query: string;
}

export interface QueryParams {
  command: string;
  text: string;
}

export interface ActionParams {
  command: string;
  action: string;
  item?: string;
}

export interface SubmitParams {
  command: string;
  form: string;
  values: FormValues;
}

export interface Paths {
  data: string;
  cache: string;
}

export interface Context {
  signal: AbortSignal;
  settings: Settings;
  paths: Paths;
  appearance: string;
}

export type Handler<P> = (
  params: P,
  context: Context,
) => Reply | void | Promise<Reply | void>;

export interface Handlers {
  open?: Handler<OpenParams>;
  query?: Handler<QueryParams>;
  action?: Handler<ActionParams>;
  submit?: Handler<SubmitParams>;
}

interface ProcessLike {
  versions?: { bun?: string };
  stdin?: AsyncIterable<Uint8Array | string>;
  stdout?: {
    write(chunk: string, callback?: () => void): unknown;
  };
  stderr?: { write(chunk: string): unknown };
  exit(code: number): never;
}

interface Reader {
  read(): Promise<{ done: boolean; value?: Uint8Array }>;
}

interface DenoLike {
  stdin?: { readable?: { getReader(): Reader } };
  stdout?: { writeSync?(bytes: Uint8Array): number };
  stderr?: { writeSync?(bytes: Uint8Array): number };
  exit(code: number): never;
}

const globals = globalThis as unknown as { process?: ProcessLike; Deno?: DenoLike };
const proc = globals.process;
const deno = globals.Deno;
const encoder = new TextEncoder();

// Diagnostics must never reach stdout, which carries only protocol lines.
const stderrConsole = console.error.bind(console);
console.log = stderrConsole;
console.info = stderrConsole;
console.warn = stderrConsole;
console.debug = stderrConsole;

function writeStderr(text: string): void {
  try {
    if (deno?.stderr?.writeSync) {
      const bytes = encoder.encode(text);
      let offset = 0;
      while (offset < bytes.length) {
        const n = deno.stderr.writeSync(bytes.subarray(offset));
        if (n <= 0) break;
        offset += n;
      }
      return;
    }
    proc?.stderr?.write(text);
  } catch {
    // A closed stderr must not kill the extension.
  }
}

let writeChain: Promise<void> = Promise.resolve();

function writeRaw(text: string): Promise<void> {
  try {
    if (deno?.stdout?.writeSync) {
      const bytes = encoder.encode(text);
      let offset = 0;
      while (offset < bytes.length) {
        const n = deno.stdout.writeSync(bytes.subarray(offset));
        if (n <= 0) break;
        offset += n;
      }
      return Promise.resolve();
    }
    const stdout = proc?.stdout;
    if (!stdout) return Promise.resolve();
    if (proc?.versions?.bun) {
      stdout.write(text);
      return Promise.resolve();
    }
    return new Promise<void>((resolve) => {
      try {
        stdout.write(text, () => resolve());
      } catch {
        resolve();
      }
    });
  } catch {
    return Promise.resolve();
  }
}

function writeOut(text: string): void {
  writeChain = writeChain.then(() => writeRaw(text));
}

let stopping = false;
let controllers = new Map<number, AbortController>();
let baseSettings: Settings = {};
let basePaths: Paths = { data: "", cache: "" };
let baseAppearance = "";
let resolveDone: () => void = () => {};

function errorMessage(err: unknown): string {
  if (err instanceof Error && err.message) return err.message;
  const text = String(err);
  return text || "Extension callback failed";
}

function writeResult(id: number, result: unknown): void {
  let line: string;
  try {
    line = JSON.stringify({ jsonrpc: "2.0", result, id });
  } catch (err) {
    writeError(id, -32603, `Could not encode reply: ${errorMessage(err)}`);
    return;
  }
  if (encoder.encode(line).length > MAX_MESSAGE_BYTES) {
    writeError(id, -32603, "Reply is larger than the 4 MiB message limit");
    return;
  }
  if (!stopping) writeOut(`${line}\n`);
}

function writeError(id: number, code: number, message: string): void {
  if (stopping) return;
  let line = JSON.stringify({ jsonrpc: "2.0", error: { code, message }, id });
  if (encoder.encode(line).length > MAX_MESSAGE_BYTES) {
    line = JSON.stringify({
      jsonrpc: "2.0",
      error: { code, message: "Reply is larger than the 4 MiB message limit" },
      id,
    });
  }
  writeOut(`${line}\n`);
}

function stop(): void {
  if (stopping) return;
  stopping = true;
  for (const controller of controllers.values()) controller.abort();
  controllers.clear();
  writeChain.then(() => {
    resolveDone();
    if (deno?.exit) deno.exit(0);
    else proc?.exit(0);
  });
}

async function runRequest(
  handlers: Handlers,
  id: number,
  method: string,
  params: unknown,
): Promise<void> {
  const controller = new AbortController();
  controllers.set(id, controller);
  const context: Context = {
    signal: controller.signal,
    settings: baseSettings,
    paths: basePaths,
    appearance: baseAppearance,
  };
  try {
    let result: Reply | void | undefined;
    if (method === "open") {
      if (!handlers.open) return writeError(id, -32601, `Method not found: ${method}`);
      result = await handlers.open(params as OpenParams, context);
    } else if (method === "query") {
      if (!handlers.query) return writeError(id, -32601, `Method not found: ${method}`);
      result = await handlers.query(params as QueryParams, context);
    } else if (method === "action") {
      if (!handlers.action) return writeError(id, -32601, `Method not found: ${method}`);
      result = await handlers.action(params as ActionParams, context);
    } else {
      if (!handlers.submit) return writeError(id, -32601, `Method not found: ${method}`);
      result = await handlers.submit(params as SubmitParams, context);
    }
    if (controller.signal.aborted) {
      writeError(id, -32800, "Request cancelled");
    } else {
      writeResult(id, result ?? {});
    }
  } catch (err) {
    if (controller.signal.aborted || (err instanceof Error && err.name === "AbortError")) {
      writeError(id, -32800, "Request cancelled");
    } else {
      writeError(id, -32603, errorMessage(err));
    }
  } finally {
    controllers.delete(id);
  }
}

function handleLine(handlers: Handlers, line: string): void {
  let msg: unknown;
  try {
    msg = JSON.parse(line);
  } catch {
    writeStderr("heme: ignored invalid JSON line\n");
    return;
  }
  if (!msg || typeof msg !== "object") return;
  const raw = msg as {
    id?: unknown;
    method?: unknown;
    params?: unknown;
  };
  const method = typeof raw.method === "string" ? raw.method : "";
  if (!method) return;
  if (method === "cancel") {
    const id = (raw.params as { id?: unknown } | undefined)?.id;
    if (typeof id === "number") controllers.get(id)?.abort();
    return;
  }
  if (method === "shutdown") {
    stop();
    return;
  }
  if (typeof raw.id !== "number" || !Number.isInteger(raw.id)) {
    writeStderr(`heme: ignored notification ${method}\n`);
    return;
  }
  const id = raw.id;
  if (method === "initialize") {
    const p = (raw.params ?? {}) as Partial<InitializeParams>;
    baseSettings =
      p.settings && typeof p.settings === "object" ? p.settings : {};
    basePaths = {
      data: typeof p.data_dir === "string" ? p.data_dir : "",
      cache: typeof p.cache_dir === "string" ? p.cache_dir : "",
    };
    baseAppearance = typeof p.appearance === "string" ? p.appearance : "";
    writeResult(id, {});
    return;
  }
  if (
    method === "open" ||
    method === "query" ||
    method === "action" ||
    method === "submit"
  ) {
    void runRequest(handlers, id, method, raw.params ?? {});
    return;
  }
  writeError(id, -32601, `Method not found: ${method}`);
}

async function* readStdin(): AsyncGenerator<Uint8Array> {
  const readable = deno?.stdin?.readable;
  if (readable) {
    const reader = readable.getReader();
    while (true) {
      const next = await reader.read();
      if (next.done) return;
      if (next.value && next.value.length > 0) yield next.value;
    }
  }
  const stdin = proc?.stdin;
  if (stdin) {
    for await (const chunk of stdin) {
      if (typeof chunk === "string") yield encoder.encode(chunk);
      else if (chunk) yield chunk;
    }
  }
}

export function serve(handlers: Handlers = {}): Promise<void> {
  const done = new Promise<void>((resolve) => {
    resolveDone = resolve;
  });
  const decoder = new TextDecoder("utf-8");
  let pending = "";
  const consumeText = (text: string) => {
    pending += text;
    let nl = pending.indexOf("\n");
    while (nl >= 0) {
      let line = pending.slice(0, nl);
      if (line.endsWith("\r")) line = line.slice(0, -1);
      pending = pending.slice(nl + 1);
      if (line.length > 0) handleLine(handlers, line);
      nl = pending.indexOf("\n");
    }
  };
  void (async () => {
    try {
      for await (const chunk of readStdin()) {
        // stream decoding keeps a multi-byte character that spans chunks intact
        consumeText(decoder.decode(chunk, { stream: true }));
      }
      consumeText(decoder.decode());
    } catch {
      // Treat a broken stdin like end of input and exit cleanly.
    }
    stop();
  })();
  return done;
}
