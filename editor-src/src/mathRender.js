// KaTeX rendering for inline math widgets. `trust: false` keeps \href, \url, \includegraphics and
// \htmlClass-style commands inert; invalid TeX becomes a visible error span, never an exception.
import katex from "katex";

export const katexOptions = Object.freeze({
  displayMode: false,
  throwOnError: false,
  errorColor: "var(--ds-error, #cc0000)",
  trust: false,
  strict: "ignore",
  output: "htmlAndMathml",
  maxSize: 50,
  maxExpand: 1000,
});

function escapeHTML(text) {
  return String(text).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
}

/** HTML for one inline formula. Never throws. */
export function renderMathToString(tex) {
  try {
    return katex.renderToString(tex, katexOptions);
  } catch (error) {
    // throwOnError:false already turns parse errors into a span; this catches anything else
    return `<span class="katex-error" title="${escapeHTML(error && error.message)}">${escapeHTML(tex)}</span>`;
  }
}
