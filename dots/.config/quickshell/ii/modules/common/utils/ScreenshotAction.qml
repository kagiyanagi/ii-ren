pragma ComponentBehavior: Bound
pragma Singleton
import qs
import qs.modules.common
import qs.modules.common.utils
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Controls
import Qt.labs.synchronizer
import Quickshell

Singleton {
    id: root

    enum Action {
        Copy,
        Edit,
        Search,
        CharRecognition,
        Record,
        RecordWithSound,
        QrScan
    }

    property string imageSearchEngineBaseUrl: Config.options.search.imageSearch.imageSearchEngineBaseUrl
    // Lens fetches the crop from a public URL, so it has to be uploaded
    // somewhere first. Free anonymous hosts come and go (uguu.se's DNS went
    // dark in Dec 2026, 0x0.st closed uploads, litterbox blocks some IPs), so
    // the search tries each in turn and says so when none answers.
    property string fileUploadApiEndpoint: "https://uguu.se/upload"
    // freeimage.host's documented public API key; uploads expire after 5 min,
    // long enough for Lens to fetch the image once.
    property string fallbackUploadApiEndpoint: "https://freeimage.host/api/1/upload?key=6d207e02198a847aa98d0a2a901485a5"

    function getCommand(x, y, width, height, screenshotPath, action, saveDir = "", previewPath = "") {
        // Set command for action
        const rx = Math.round(x);
        const ry = Math.round(y);
        const rw = Math.round(width);
        const rh = Math.round(height);
        // grim writes these screenshots as PPM - it is ~150ms faster than PNG -
        // and magick keeps whatever format it was handed unless told otherwise.
        // So every consumer has to name the format it wants: `png:-` for the
        // pipes, a .png path for the files. Cropping onto the source path is
        // the one case that legitimately stays PPM, because only tesseract
        // reads it.
        const cropBase = `magick '${StringUtils.shellSingleQuoteEscape(screenshotPath)}' `
            + `-crop ${rw}x${rh}+${rx}+${ry} +repage`
        const cropToStdout = `${cropBase} png:-`
        const cropInPlace = `${cropBase} '${StringUtils.shellSingleQuoteEscape(screenshotPath)}'`
        const cleanup = `rm '${StringUtils.shellSingleQuoteEscape(screenshotPath)}'`
        const slurpRegion = `${rx},${ry} ${rw}x${rh}`
        const uploadAndGetUrl = (filePath) => {
            const file = StringUtils.shellSingleQuoteEscape(filePath)
            // Each host gets 20s; the first one that hands back an http URL wins.
            return `{ curl -sf -m 20 -F 'files[]=@${file};type=image/png' `
                + `'${root.fileUploadApiEndpoint}' | jq -r '.files[0].url // empty' | grep -m1 '^https\\?://' `
                + `|| curl -sf -m 20 -F 'source=@${file};type=image/png' -F format=txt -F expiration=PT5M `
                + `'${root.fallbackUploadApiEndpoint}' | grep -m1 '^https\\?://'; }`
        }
        const annotationCommand = `${Config.options.regionSelector.annotation.useSatty ? "satty" : "swappy"} -f -`;
        // Both families' snip surfaces build their command here at the moment of
        // capture, so the shutter is here once. Only for a picture someone keeps.
        if (action === ScreenshotAction.Action.Copy || action === ScreenshotAction.Action.Edit)
            SoundService.playEvent("screenshot");
        switch (action) {
            case ScreenshotAction.Action.Copy:
                if (saveDir === "") {
                    if (previewPath !== "") {
                        // Keep the crop on disk so the preview popup has
                        // something to show, save or edit afterwards. The popup
                        // owns that file from here on - it deletes it if the
                        // user discards or ignores it.
                        const preview = `'${StringUtils.shellSingleQuoteEscape(previewPath)}'`
                        return ["bash", "-c", `${cropBase} ${preview} && wl-copy < ${preview} && ${cleanup}`]
                    }
                    // not saving the screenshot, just copy to clipboard
                    return ["bash", "-c", `${cropToStdout} | wl-copy && ${cleanup}`]
                    break;
                }
                return [
                    "bash", "-c",
                    `mkdir -p '${StringUtils.shellSingleQuoteEscape(saveDir)}' && \
                    saveFileName="screenshot-$(date '+%Y-%m-%d_%H.%M.%S').png" && \
                    savePath='${StringUtils.shellSingleQuoteEscape(saveDir)}'/"$saveFileName" && \
                    ${cropToStdout} | tee >(wl-copy) > "$savePath" && \
                    ${cleanup}`
                ]

                break;
            case ScreenshotAction.Action.Edit:
                return ["bash", "-c", `${cropToStdout} | ${annotationCommand} && ${cleanup}`]
                break;
            case ScreenshotAction.Action.Search: {
                /*
                 * The browser opens Lens. We never do.
                 *
                 * Uploading the crop to Google ourselves and opening the results
                 * URL it hands back does not work, however correct that URL
                 * looks: the visual-search session belongs to whoever uploaded,
                 * so one minted by curl is not a session the browser may use. It
                 * loads as "Expired visual search" and the page sits on
                 * "Thinking a little longer" forever. Giving xdg-open the
                 * uploadbyurl link instead lets the browser mint its own session
                 * against its own cookies, which is the only arrangement that
                 * returns results - and is what upstream has always done.
                 *
                 * The crop also has to be a real PNG. grim writes PPM here for
                 * speed and magick's crop-in-place keeps that format, so the old
                 * code uploaded raw Netpbm: Google accepted it, could not decode
                 * it, and issued a stub session whose page never stops thinking.
                 * Cropping to a .png path is what converts it - the extension
                 * picks the encoder. Measured, same image, same second:
                 *
                 *     PPM  -> session type 1, no backend block, timestamp 0
                 *     PNG  -> session type 2, backend block, real timestamp
                 *
                 * The upload is public for as long as the host keeps it, which
                 * is the price of Lens being able to fetch it at all.
                 */
                const searchPath = `${screenshotPath}.png`
                const searchFile = `'${StringUtils.shellSingleQuoteEscape(searchPath)}'`
                const failedTitle = StringUtils.shellSingleQuoteEscape(Translation.tr("Image search failed"))
                const failedBody = StringUtils.shellSingleQuoteEscape(Translation.tr("Couldn't upload the selection for Lens. Check your connection and try again"))
                return ["bash", "-c",
                    `${cropBase} ${searchFile} && `
                    + `imageUrl=$(${uploadAndGetUrl(searchPath)}); `
                    + `rm -f ${searchFile} '${StringUtils.shellSingleQuoteEscape(screenshotPath)}'; `
                    + `if [ -n "$imageUrl" ]; then xdg-open "${root.imageSearchEngineBaseUrl}$imageUrl"; `
                    + `else notify-send -a Shell '${failedTitle}' '${failedBody}'; fi`]
            }
            case ScreenshotAction.Action.CharRecognition:
                return ["bash", "-c", `${cropInPlace} && tesseract '${StringUtils.shellSingleQuoteEscape(screenshotPath)}' stdout -l $(tesseract --list-langs | awk 'NR>1{print $1}' | tr '\\n' '+' | sed 's/\\+$/\\n/') | wl-copy && ${cleanup}`]
                break;
            case ScreenshotAction.Action.Record:
                return ["bash", "-c", `${Directories.recordScriptPath} --region '${slurpRegion}'`]
                break;
            case ScreenshotAction.Action.RecordWithSound:
                return ["bash", "-c", `${Directories.recordScriptPath} --region '${slurpRegion}' --sound`]
                break;
            case ScreenshotAction.Action.QrScan: {
                // zbarimg exits 4 with no output when the crop holds no code, so
                // the empty case is a notification, not an empty clipboard - and
                // a missing zbar says so instead of claiming there was no code.
                const copiedTitle = StringUtils.shellSingleQuoteEscape(Translation.tr("QR code copied"))
                const emptyTitle = StringUtils.shellSingleQuoteEscape(Translation.tr("No QR code found"))
                const emptyBody = StringUtils.shellSingleQuoteEscape(Translation.tr("Nothing in that region decoded"))
                const missingTitle = StringUtils.shellSingleQuoteEscape(Translation.tr("QR scanning needs zbar"))
                const missingBody = StringUtils.shellSingleQuoteEscape(Translation.tr("Install zbar, then try again"))
                // Notification bodies are parsed as markup, so a scanned URL with
                // a bare `&` in its query is dropped by the daemon unescaped.
                const escapeMarkup = `sed 's/&/\\&amp;/g; s/</\\&lt;/g; s/>/\\&gt;/g'`
                return ["bash", "-c",
                    `command -v zbarimg > /dev/null 2>&1 || { ${cleanup}; notify-send -a Shell '${missingTitle}' '${missingBody}'; exit 0; }; `
                    + `text=$(${cropToStdout} | zbarimg -q --raw -1 -); ${cleanup}; `
                    // `-- "$text"`: decoded text starting with a dash is an
                    // option to notify-send otherwise, and nothing is shown.
                    + `if [ -n "$text" ]; then printf '%s' "$text" | wl-copy && notify-send -a Shell '${copiedTitle}' -- "$(printf '%s' "$text" | ${escapeMarkup})"; `
                    + `else notify-send -a Shell '${emptyTitle}' '${emptyBody}'; fi`]
            }
            default:
                console.warn("[Region Selector] Unknown snip action, skipping snip.");
                return;
        }
    }
}
