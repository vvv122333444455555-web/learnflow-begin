// Strict video URL handling. Only an explicit allowlist of providers is ever
// turned into an iframe, and the iframe src is rebuilt from a validated video id
// (never copied from the input), so a stored URL cannot inject another origin,
// a javascript:/data: URL, or a lookalike host such as evil-youtube.com.

export type VideoEmbed =
  | { kind: "iframe"; src: string }
  | { kind: "file"; src: string };

const YT_ID = /^[A-Za-z0-9_-]{11}$/;
const VIMEO_ID = /^\d{5,12}$/;
const YT_HOSTS = new Set(["youtube.com", "www.youtube.com", "m.youtube.com", "youtube-nocookie.com", "www.youtube-nocookie.com"]);
const VIMEO_HOSTS = new Set(["vimeo.com", "www.vimeo.com", "player.vimeo.com"]);

export function resolveVideoEmbed(input: string | null | undefined): VideoEmbed | null {
  if (!input || input.length > 2048) return null;
  let u: URL;
  try { u = new URL(input.trim()); } catch { return null; }
  if (u.protocol !== "https:" || u.username || u.password) return null;
  const host = u.hostname.toLowerCase();

  if (host === "youtu.be") {
    const id = u.pathname.split("/")[1] ?? "";
    return YT_ID.test(id) ? { kind: "iframe", src: `https://www.youtube-nocookie.com/embed/${id}` } : null;
  }
  if (YT_HOSTS.has(host)) {
    const parts = u.pathname.split("/").filter(Boolean);
    let id: string | null = null;
    if (u.pathname === "/watch") id = u.searchParams.get("v");
    else if (parts[0] === "embed" || parts[0] === "shorts") id = parts[1] ?? null;
    return id && YT_ID.test(id) ? { kind: "iframe", src: `https://www.youtube-nocookie.com/embed/${id}` } : null;
  }
  if (VIMEO_HOSTS.has(host)) {
    const id = u.pathname.split("/").filter(Boolean).pop() ?? "";
    return VIMEO_ID.test(id) ? { kind: "iframe", src: `https://player.vimeo.com/video/${id}` } : null;
  }
  // Direct files: https only, by extension on the path. No host allowlist is possible
  // for arbitrary files, but <video> cannot run script, so this is safe to render.
  if (/\.(mp4|webm)$/i.test(u.pathname)) return { kind: "file", src: u.toString() };
  return null;
}

/** For teacher forms: true when the value would actually be shown to students. */
export function isEmbeddableVideoUrl(input: string | null | undefined): boolean {
  return resolveVideoEmbed(input) !== null;
}
