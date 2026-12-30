// node services/notificationHistory.test.js
const fs = require("fs"), path = require("path"), assert = require("assert");
const src = fs.readFileSync(path.join(__dirname, "notificationHistory.js"), "utf8").replace(".pragma library", "");
const H = new Function(src + "; return { LIMIT, entryOf, parse, record, groups };")();
const n = (id, app, time, summary = "s", body = "b") => H.entryOf({ notificationId: id, appName: app, time, summary, body });

let list = [n(1, "Old", 10)];
list = H.record(list, n(1, "Files", 100, "10 %"), 50);
assert.equal(list.length, 2, "an id of an older session is another notification");
list = H.record(list, n(1, "Files", 110, "90 %"), 50);
assert.deepEqual(list.map(e => e.summary), ["s", "90 %"], "an update rewrites its entry");
for (let i = 0; i < H.LIMIT + 5; i++) list = H.record(list, n(100 + i, "Chat", 200 + i, "m" + i), 50);
assert.equal(list.length, H.LIMIT);
assert.equal(list[list.length - 1].summary, "m" + (H.LIMIT + 4), "the newest is kept");
assert.deepEqual(H.parse("not json"), []);
assert.deepEqual(H.parse('{"a":1}'), []);
assert.equal(n(1, "A", 1, "", "x".repeat(9000)).body.length, 2000);
const g = H.groups([n(1, "A", 1, "Hello"), n(2, "B", 2, "World"), n(3, "A", 3, "again")], "");
assert.deepEqual(g.map(x => [x.appName, x.items.length]), [["A", 2], ["B", 1]]);
assert.equal(g[0].items[0].summary, "again");
assert.equal(H.groups([n(1, "A", 1, "Hello"), n(2, "B", 2, "World")], "WORL")[0].appName, "B");
console.log("notificationHistory.test.js: all assertions passed");
