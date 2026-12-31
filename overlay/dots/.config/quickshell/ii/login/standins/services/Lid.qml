pragma Singleton
import Quickshell

/** Nobody tells a greeter of the lid; a computer that is not logged in sleeps when it closes. */
Singleton {
    function covers(screenName: string): bool {
        return false;
    }
}
