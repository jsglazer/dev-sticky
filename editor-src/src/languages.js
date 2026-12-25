// The languages that a fenced code block can name (```r, ```{r}, ```python …). Bundled, because the page loads nothing from the
// network. JavaScript, CSS and HTML come with the Markdown package; the others are CodeMirror's small stream modes.
import { StreamLanguage } from "@codemirror/language";
import { cssLanguage } from "@codemirror/lang-css";
import { htmlLanguage } from "@codemirror/lang-html";
import { javascriptLanguage, jsxLanguage, tsxLanguage, typescriptLanguage } from "@codemirror/lang-javascript";
import { c, cpp, csharp, java, kotlin } from "@codemirror/legacy-modes/mode/clike";
import { diff } from "@codemirror/legacy-modes/mode/diff";
import { go } from "@codemirror/legacy-modes/mode/go";
import { json } from "@codemirror/legacy-modes/mode/javascript";
import { julia } from "@codemirror/legacy-modes/mode/julia";
import { python } from "@codemirror/legacy-modes/mode/python";
import { r } from "@codemirror/legacy-modes/mode/r";
import { ruby } from "@codemirror/legacy-modes/mode/ruby";
import { rust } from "@codemirror/legacy-modes/mode/rust";
import { shell } from "@codemirror/legacy-modes/mode/shell";
import { standardSQL } from "@codemirror/legacy-modes/mode/sql";
import { stex } from "@codemirror/legacy-modes/mode/stex";
import { swift } from "@codemirror/legacy-modes/mode/swift";
import { toml } from "@codemirror/legacy-modes/mode/toml";
import { xml } from "@codemirror/legacy-modes/mode/xml";
import { yaml } from "@codemirror/legacy-modes/mode/yaml";
import { stata } from "./stata.js";

const names = [
  [["js", "javascript", "node", "mjs"], javascriptLanguage],
  [["jsx"], jsxLanguage],
  [["ts", "typescript"], typescriptLanguage],
  [["tsx"], tsxLanguage],
  [["css"], cssLanguage],
  [["html", "htm"], htmlLanguage],
  [["c", "h"], c],
  [["cpp", "c++", "cc", "hpp"], cpp],
  [["csharp", "cs", "c#"], csharp],
  [["java"], java],
  [["kotlin", "kt"], kotlin],
  [["diff", "patch"], diff],
  [["go", "golang"], go],
  [["json", "jsonc", "json5"], json],
  [["julia", "jl"], julia],
  [["python", "py", "python3"], python],
  [["r", "rscript", "splus"], r],
  [["ruby", "rb"], ruby],
  [["rust", "rs"], rust],
  [["sh", "shell", "bash", "zsh", "console"], shell],
  [["sql", "sqlite", "mysql", "postgresql"], standardSQL],
  [["tex", "latex"], stex],
  [["stata", "do", "ado"], stata],
  [["swift"], swift],
  [["toml", "ini"], toml],
  [["xml", "svg", "plist"], xml],
  [["yaml", "yml"], yaml],
];

const modes = new Map(names.flatMap(([keys, mode]) => keys.map((key) => [key, mode])));
const languages = new Map();

/** The language for a fence's info string, or null. Also takes R Markdown's `{r, echo=FALSE}` and Pandoc's `{.python}`. */
export function codeLanguage(info) {
  const name = /^\{?\.?([^\s,{}]*)/.exec(String(info).trim())[1].toLowerCase();
  const mode = modes.get(name);
  if (!mode) return null;
  // a stream mode is wrapped once, the first time a note uses it
  if (!languages.has(mode)) languages.set(mode, typeof mode.token === "function" ? StreamLanguage.define(mode) : mode);
  return languages.get(mode);
}
