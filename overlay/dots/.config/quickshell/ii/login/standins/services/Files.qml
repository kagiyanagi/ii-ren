pragma Singleton
import Quickshell

/**
 * The kernel's small files, all of a question at once: `done` gets { path: text }, "" for what
 * cannot be read. Never `open(..., false)`: waiting there, an X11 greeter goes deaf for good.
 */
Singleton {
    function read(paths: var, done: var): void {
        const texts = {};
        let left = paths.length;
        for (const path of paths) {
            const request = new XMLHttpRequest();
            request.onreadystatechange = () => {
                if (request.readyState !== XMLHttpRequest.DONE)
                    return;
                texts[path] = String(request.responseText ?? "").trim();
                if (--left === 0)
                    done(texts);
            };
            request.open("GET", `file://${path}`);
            request.send();
        }
    }
}
