pragma Singleton
import Quickshell

/** The sentences of this theme in the shell's language, which come with the look. */
Singleton {
    id: root
    property var words: ({})
    function tr(text): string {
        return root.words[text] ?? text;
    }
}
