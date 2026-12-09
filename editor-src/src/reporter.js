// Change reporting (decision D5). Pure and timer-injected so it is tested in Node: the editor posts
// its full text to Swift at most `delay` ms after the last keystroke, and at once on blur or flush.

/**
 * @param {{delay?: number, post: (text: string) => void, setTimer: Function, clearTimer: Function}} options
 */
export function createChangeReporter({ delay = 150, post, setTimer, clearTimer }) {
  let timer = null;
  let pending = null; // text not yet posted

  function flush() {
    if (timer !== null) {
      clearTimer(timer);
      timer = null;
    }
    if (pending === null) return false;
    const text = pending;
    pending = null;
    post(text);
    return true;
  }

  return {
    /** The document changed; post within `delay` ms (debounced from the first unsent change). */
    changed(text) {
      pending = text;
      if (timer === null) {
        timer = setTimer(() => {
          timer = null;
          flush();
        }, delay);
      }
    },
    /** The editor lost focus: post now. */
    blur: flush,
    flush,
    get hasPending() {
      return pending !== null;
    },
  };
}

/**
 * Decides whether a remote edit from Swift can be applied. Swift computes the edit against the
 * text it holds; if the editor holds anything else (an unsent keystroke), the edit is refused and
 * the editor's text is posted instead, so Swift merges rather than overwriting the keystroke.
 */
export function canApplyRemote(currentText, edit) {
  return typeof edit.baseText === "string" && currentText === edit.baseText && edit.from >= 0 && edit.to >= edit.from && edit.to <= currentText.length;
}
