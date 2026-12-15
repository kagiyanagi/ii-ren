// What a tool call's expanded row shows: its arguments, and what came back.
//
// node services/agent/toolCalls.test.js

/** The full argument set, as the expanded tool row shows it. */
function formatArgs(args) {
    if (!args || typeof args !== "object")
        return "";
    const keys = Object.keys(args);
    if (keys.length === 0)
        return "";
    // A lone `command`/`code` argument is the thing itself -- printing it as
    // JSON would bury a shell line in quotes and escapes.
    if (keys.length === 1 && ["command", "code", "query", "text"].includes(keys[0]))
        return (args[keys[0]] ?? "").toString();
    try {
        return JSON.stringify(args, null, 2);
    } catch (e) {
        return "";
    }
}

/**
 * What a tool handed back, as text: a command answers {output, exit_code}, a
 * failure {error}, read_file {content, ...}, most tools a bare value. Reading
 * `output` alone left the box empty, and so hidden, for all but commands.
 */
function resultText(result) {
    if (result === null || result === undefined)
        return "";
    if (typeof result !== "object")
        return `${result}`;
    if ((result.error ?? null) !== null)
        return `${result.error}`;
    if (typeof result.output === "string")
        return result.output;
    // As JSON, what read_file read was one escaped string.
    if (typeof result.content === "string")
        return result.content;
    try {
        return JSON.stringify(result, null, 2);
    } catch (e) {
        return "";
    }
}

if (typeof module !== "undefined")
    module.exports = { formatArgs, resultText };
