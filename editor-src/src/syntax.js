// The Markdown grammar the editor and the pure planner share: CommonMark + GFM (tables, task
// lists, strikethrough, autolinks) + the inline-math `$` rule. No subscript/superscript/emoji, so
// `^` and `~` inside prose stay literal.
import { GFM, parser } from "@lezer/markdown";
import { InlineMath } from "./mathRule.js";

export const stickyExtensions = [GFM, InlineMath];

/** A standalone parser for headless use (tests). The editor builds the same grammar via lang-markdown. */
export const stickyParser = parser.configure(stickyExtensions);
