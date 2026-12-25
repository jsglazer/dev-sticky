// A small Stata mode, because CodeMirror has none: comments, strings, macros, numbers and common commands.
const words = (text) => new Set(text.split(/\s+/));

const commands = words(`about adopath append areg args arima assert bootstrap browse by bysort capture cap cd clear clonevar codebook collapse
  compress confirm constraint contract correlate count cross datasignature decode describe des destring di display do drop duplicates edit egen
  encode ereturn erase esttab eststo estimates estout exit expand export file fillin foreach format forvalues gen generate global graph gsort help
  histogram if import in include infile input insheet inspect ivregress ivreg2 joinby kdensity keep label levelsof lincom list local log logit
  logistic lookfor macro margins marginsplot mark markout matrix mean merge mkdir more mvdecode mvencode nbreg newey nlcom notes numlabel ologit
  oneway order outreg2 outsheet poisson postclose postfile predict preserve probit program pwcorr quietly qui noisily noi recast recode reg regress
  reghdfe rename replace reshape restore return rvfplot sample save scalar scatter set simulate sort sreturn statsby stcox stset summarize sum
  suest syntax sysuse tab table tabstat tabulate tempfile tempname tempvar test testparm timer tokenize tostring trace tsset ttest twoway unab use
  using version webuse which while winsor2 xi xtreg xtset else end mata python continue`);
const types = words("byte int long float double str strL");

function macro(stream) {
  // `name', which can hold others: `x`i''
  let depth = 1;
  while (depth > 0 && !stream.eol()) {
    const next = stream.next();
    if (next === "`") depth++;
    else if (next === "'") depth--;
  }
}

export const stata = {
  name: "stata",
  startState: () => ({ comment: 0, compound: 0 }),
  copyState: (state) => ({ ...state }),
  token(stream, state) {
    if (state.comment > 0) {
      while (!stream.eol()) {
        if (stream.match("/*")) state.comment++;
        else if (stream.match("*/")) { if (--state.comment === 0) break; } else stream.next();
      }
      return "comment";
    }
    if (stream.sol() && state.compound === 0 && stream.match(/^\s*\*.*/)) return "comment";
    if (state.compound > 0) {
      while (!stream.eol()) {
        if (stream.match('`"')) state.compound++;
        else if (stream.match("\"'")) { if (--state.compound === 0) break; } else stream.next();
      }
      return "string";
    }
    if (stream.eatSpace()) return null;
    if (stream.match("/*")) { state.comment = 1; return "comment"; }
    // `//` needs a space before it, so that a web address is not a comment
    if ((stream.pos === 0 || /\s/.test(stream.string.charAt(stream.pos - 1))) && stream.match(/^\/\/.*/)) return "comment";
    if (stream.match('`"')) { state.compound = 1; return "string"; }
    if (stream.match(/^"[^"]*"?/)) return "string";
    if (stream.eat("`")) { macro(stream); return "atom"; }
    if (stream.match(/^\$(\{[^}]*\}|[A-Za-z_]\w*)/)) return "atom";
    if (stream.match(/^(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?/)) return "number";
    const word = stream.match(/^[A-Za-z_]\w*/);
    if (word) {
      if (stream.peek() === "(") return "builtin";
      if (commands.has(word[0])) return "keyword";
      return types.has(word[0]) || /^str\d+$/.test(word[0]) ? "typeName" : "variableName";
    }
    if (stream.match(/^[-+*/^=<>!~&|#]+/)) return "operator";
    if (stream.match(/^[()[\]{}]/)) return "bracket";
    stream.next();
    return null;
  },
  languageData: { commentTokens: { line: "//", block: { open: "/*", close: "*/" } } },
};
