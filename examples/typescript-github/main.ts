import { execFile } from "node:child_process";
import { serve } from "./heme.ts";
import type { Context, DetailView, Item, Meta, Reply } from "./heme.ts";

interface GitHubRepo {
  id: number;
  full_name: string;
  description: string | null;
  html_url: string;
  stargazers_count: number;
  forks_count: number;
  language: string | null;
  updated_at: string;
  default_branch?: string;
}

interface SearchResponse {
  items?: GitHubRepo[];
  message?: string;
}

const DEFAULT_API_URL = "https://api.github.com";

function apiUrl(ctx: Context): string {
  const configured = ctx.settings.api_url;
  const base =
    typeof configured === "string" && configured.trim().length > 0
      ? configured.trim()
      : DEFAULT_API_URL;
  return base.replace(/\/+$/, "");
}

let cachedToken: string | null | undefined;

function ghToken(signal: AbortSignal): Promise<string | null> {
  return new Promise((resolve) => {
    let settled = false;
    const finish = (value: string | null) => {
      if (settled) return;
      settled = true;
      resolve(value);
    };
    try {
      execFile(
        "gh",
        ["auth", "token"],
        { encoding: "utf8", timeout: 2000, signal },
        (err, stdout) => {
          if (err) finish(null);
          else finish(String(stdout).trim() || null);
        },
      );
    } catch {
      finish(null);
    }
  });
}

async function token(signal: AbortSignal): Promise<string | null> {
  if (cachedToken !== undefined) return cachedToken;
  // config.toml may be synced with dotfiles, so tokens come only from the environment or gh.
  const fromEnv = (process.env.GITHUB_TOKEN || process.env.GH_TOKEN || "").trim();
  if (fromEnv) {
    cachedToken = fromEnv;
    return cachedToken;
  }
  const value = await ghToken(signal);
  if (!signal.aborted) cachedToken = value;
  return value;
}

async function request(
  url: string,
  accept: string,
  signal: AbortSignal,
): Promise<Response> {
  const headers: Record<string, string> = {
    "User-Agent": "heme-extension",
    Accept: accept,
  };
  if (url.toLowerCase().startsWith("https://")) {
    const auth = await token(signal);
    if (auth) headers.Authorization = `Bearer ${auth}`;
  }
  let response: Response;
  try {
    response = await fetch(url, { headers, signal });
  } catch (err) {
    if (signal.aborted || (err instanceof Error && err.name === "AbortError")) {
      throw err;
    }
    throw new Error(
      "Could not reach GitHub. Check your network connection, or set api_url in settings.",
    );
  }
  if (!response.ok) {
    let message = "";
    try {
      const body = (await response.json()) as { message?: string };
      if (typeof body.message === "string") message = body.message;
    } catch (err) {
      if (signal.aborted || (err instanceof Error && err.name === "AbortError")) {
        throw err;
      }
    }
    const remaining = response.headers.get("x-ratelimit-remaining");
    if (response.status === 429 || remaining === "0" || /rate limit/i.test(message)) {
      let wait = " Set GITHUB_TOKEN or sign in with gh to raise the limit.";
      const reset = response.headers.get("x-ratelimit-reset");
      if (reset && /^\d+$/.test(reset)) {
        const seconds = Number(reset) - Math.floor(Date.now() / 1000);
        if (seconds > 0) {
          wait = ` Try again in about ${Math.ceil(seconds / 60)} minute(s), or set GITHUB_TOKEN and sign in with gh.`;
        }
      }
      throw new Error(`GitHub API rate limit reached.${wait}`);
    }
    if (response.status === 404) {
      throw new Error(`GitHub returned HTTP 404: ${message || "Not Found"}`);
    }
    throw new Error(
      `GitHub returned HTTP ${response.status}${message ? `: ${message}` : ""}`,
    );
  }
  return response;
}

function subtitle(repo: GitHubRepo): string {
  const parts: string[] = [];
  if (repo.description) parts.push(repo.description);
  if (repo.language) parts.push(repo.language);
  parts.push(`Forks ${repo.forks_count}`);
  return parts.join(" · ");
}

async function search(text: string, ctx: Context): Promise<Reply> {
  const query = text.trim();
  if (query.length === 0) {
    return {
      view: {
        type: "list",
        placeholder: "Search public GitHub repositories",
        empty: "Type to search public repositories",
        items: [],
      },
    };
  }
  const url = `${apiUrl(ctx)}/search/repositories?q=${encodeURIComponent(query)}&per_page=10`;
  const response = await request(url, "application/vnd.github+json", ctx.signal);
  const data = (await response.json()) as SearchResponse;
  const repos = Array.isArray(data.items) ? data.items : [];
  const items: Item[] = repos.map((repo) => ({
    id: repo.full_name,
    title: repo.full_name,
    subtitle: subtitle(repo),
    icon: "globe",
    accessory: `★ ${repo.stargazers_count}`,
    keywords: [repo.full_name, repo.description ?? "", repo.language ?? ""].filter(
      (word) => word.length > 0,
    ),
    actions: [
      { id: "readme", title: "Show README" },
      { id: "open", title: "Open in browser", effects: [{ type: "open", target: repo.html_url }] },
      { id: "copy", title: "Copy URL", effects: [{ type: "copy", text: repo.html_url }] },
    ],
  }));
  return {
    view: {
      type: "list",
      placeholder: "Search public GitHub repositories",
      empty: `No repositories match "${query}"`,
      items,
    },
  };
}

async function detail(fullName: string, ctx: Context): Promise<DetailView> {
  const api = apiUrl(ctx);
  const encoded = fullName
    .split("/")
    .map((part) => encodeURIComponent(part))
    .join("/");
  const repoUrl = `${api}/repos/${encoded}`;
  const repoResponse = await request(repoUrl, "application/vnd.github+json", ctx.signal);
  const repo = (await repoResponse.json()) as GitHubRepo;

  let readme = "";
  try {
    const readmeResponse = await request(
      `${repoUrl}/readme`,
      "application/vnd.github.raw",
      ctx.signal,
    );
    readme = (await readmeResponse.text()).trim();
  } catch (err) {
    if (ctx.signal.aborted || (err instanceof Error && err.name === "AbortError")) {
      throw err;
    }
    if (!(err instanceof Error && err.message.includes("HTTP 404"))) throw err;
  }
  const markdown = readme.length > 0
    ? readme
    : `# ${fullName}\n\nNo README found for this repository.`;
  const htmlUrl = repo.html_url || `https://github.com/${fullName}`;
  const metadata: Meta[] = [
    { label: "Repository", value: repo.full_name || fullName },
    { label: "Description", value: repo.description || "None" },
    { label: "Stars", value: String(repo.stargazers_count ?? 0) },
    { label: "Forks", value: String(repo.forks_count ?? 0) },
    { label: "Language", value: repo.language || "Unknown" },
    { label: "Updated", value: repo.updated_at || "Unknown" },
  ];
  return {
    type: "detail",
    markdown,
    metadata,
    actions: [
      { id: "open", title: "Open in browser", effects: [{ type: "open", target: htmlUrl }] },
      { id: "copy", title: "Copy URL", effects: [{ type: "copy", text: htmlUrl }] },
      { id: "back", title: "Back", effects: [{ type: "pop" }] },
    ],
  };
}

await serve({
  open(params, ctx) {
    if (params.command !== "search") {
      throw new Error(`Unknown command: ${params.command}`);
    }
    return search(params.query, ctx);
  },
  query(params, ctx) {
    if (params.command !== "search") {
      throw new Error(`Unknown command: ${params.command}`);
    }
    return search(params.text, ctx);
  },
  async action(params, ctx) {
    if (params.command !== "search") {
      throw new Error(`Unknown command: ${params.command}`);
    }
    if (params.action === "readme") {
      if (!params.item) throw new Error("Show README needs a repository item");
      const view = await detail(params.item, ctx);
      return { effects: [{ type: "push", view }] };
    }
    if (params.action === "open" || params.action === "copy") {
      if (!params.item) throw new Error(`${params.action} needs a repository item`);
      const target = `https://github.com/${params.item}`;
      if (params.action === "open") return { effects: [{ type: "open", target }] };
      return { effects: [{ type: "copy", text: target }] };
    }
    throw new Error(`Unknown action: ${params.action}`);
  },
});
