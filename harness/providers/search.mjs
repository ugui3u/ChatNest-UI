// Only public assistant messages and website URLs cross the client boundary.
// Reasoning items (including summaries and encrypted state) stay upstream.
export function pageURL(raw) {
  if (typeof raw !== "string" || raw.length > 4096) return;
  try {
    const url = new URL(raw);
    if (/^https?:$/.test(url.protocol) && !url.username && !url.password) return url;
  } catch {}
}

export class SearchActivity {
  sites = new Map();
  preface = "";
  searching = false;
  commentary = new Set();

  constructor(emit) {
    this.emit = emit;
  }
  update(reset = false) {
    this.emit({
      type: "activity", text: this.preface, sites: [...this.sites.values()],
      searching: this.searching, reset,
    });
  }
  addSite(raw) {
    const url = pageURL(raw);
    if (!url || this.sites.size >= 100) return;
    const host = url.hostname.replace(/^www\./, "");
    if (!this.sites.has(host)) this.sites.set(host, url.href);
  }
  collect(item) {
    const before = this.sites.size;
    if (item.type === "web_search_call") {
      this.searching = true;
      for (const row of item.action?.sources ?? []) this.addSite(row.url);
      this.addSite(item.action?.url);
    }
    if (item.type === "message" && this.searching) {
      for (const part of item.content ?? [])
        for (const a of part.annotations ?? [])
          if (a.type === "url_citation") this.addSite(a.url);
    }
    if (this.sites.size !== before) this.update();
  }
  start(previous) {
    if (this.searching && !previous) return;
    this.searching = true;
    if (previous.trim()) this.preface = (this.preface + (this.preface ? "\n\n" : "") + previous.trim()).slice(0,12000);
    this.update(!!previous);
  }
  note(text) {
    if (!text) return;
    this.preface = (this.preface + text).slice(0, 12000);
    this.update();
  }
}

// Some compatible providers return only offsets, without inline Markdown.
// Insert at the end of the cited span, never remove any original prose.
export function placeCitations(answer, parts) {
  const inserts = [];
  const seen = new Set();
  for (const part of parts) {
    if (!part.text) continue;
    const base = answer.indexOf(part.text);
    if (base < 0) continue;
    for (const a of part.annotations ?? []) {
      const url = pageURL(a.url);
      if (a.type !== "url_citation" || !url || answer.includes(a.url) ||
          !Number.isInteger(a.end_index) || a.end_index < 1) continue;
      const chars = Array.from(part.text);
      if (a.end_index > chars.length) continue;
      const at = base + chars.slice(0, a.end_index).join("").length;
      const key = at + url.href;
      if (seen.has(key)) continue;
      seen.add(key);
      const link = url.href.replaceAll("(", "%28").replaceAll(")", "%29");
      inserts.push({ at, text: " ([" + url.hostname.replace(/^www\./, "") + "](" + link + "))" });
    }
  }
  for (const { at, text } of inserts.sort((a,b) => b.at - a.at))
    answer = answer.slice(0, at) + text + answer.slice(at);
  return answer;
}
