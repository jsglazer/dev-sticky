import { test } from "node:test";
import assert from "node:assert/strict";
import { createChangeReporter, canApplyRemote } from "../src/reporter.js";

function fakeTimers() {
  let now = 0;
  let next = 1;
  const timers = new Map();
  return {
    setTimer(fn, ms) {
      const id = next++;
      timers.set(id, { at: now + ms, fn });
      return id;
    },
    clearTimer(id) {
      timers.delete(id);
    },
    advance(ms) {
      now += ms;
      for (const [id, t] of [...timers]) {
        if (t.at <= now) {
          timers.delete(id);
          t.fn();
        }
      }
    },
  };
}

test("changes are posted at most 150 ms after the first unsent keystroke", () => {
  const clock = fakeTimers();
  const posts = [];
  const r = createChangeReporter({ post: (t) => posts.push(t), setTimer: clock.setTimer, clearTimer: clock.clearTimer });
  r.changed("a");
  clock.advance(100);
  r.changed("ab");
  clock.advance(49);
  assert.deepEqual(posts, []);
  clock.advance(1);
  assert.deepEqual(posts, ["ab"]);
  assert.equal(r.hasPending, false);
});

test("blur posts immediately and cancels the timer", () => {
  const clock = fakeTimers();
  const posts = [];
  const r = createChangeReporter({ post: (t) => posts.push(t), setTimer: clock.setTimer, clearTimer: clock.clearTimer });
  r.changed("x");
  r.blur();
  assert.deepEqual(posts, ["x"]);
  clock.advance(500);
  assert.deepEqual(posts, ["x"]);
  assert.equal(r.blur(), false, "nothing left to post");
});

test("remote edits apply only to the text Swift computed them against", () => {
  assert.equal(canApplyRemote("hello", { from: 0, to: 5, insert: "bye", baseText: "hello" }), true);
  assert.equal(canApplyRemote("hello!", { from: 0, to: 5, insert: "bye", baseText: "hello" }), false);
  assert.equal(canApplyRemote("hello", { from: 3, to: 9, insert: "", baseText: "hello" }), false);
});
