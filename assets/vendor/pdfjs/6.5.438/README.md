# PDF.js for Float Plan Wizard Review

Pinned to Mozilla's stable [PDF.js 6.5.438 release](https://github.com/mozilla/pdf.js/releases/tag/v6.5.438). The files come from the official [pdfjs-dist 6.5.438 package](https://registry.npmjs.org/pdfjs-dist/-/pdfjs-dist-6.5.438.tgz).

Package SHA-512 (base64): `vg8Pw1x+AFKy4AMDvhuWl5cOYV8d698UoEANoFFhc79hqXDnZQqnOXoxw3HG907WHOg1JYOvLhP756boddFxpA==`.

| Local asset | Upstream source and purpose |
| --- | --- |
| `pdf.min.js`, `pdf.worker.min.js` | Matching prebuilt modules from `legacy/build/`. Only the filename extension changes from `.mjs` to `.js` so both use the site's existing JavaScript MIME mapping. |
| `cmaps/`, `standard_fonts/` | Upstream character maps, fallback fonts and their licenses. The `.bcmap` and `.pfb` resources have a `.bin` suffix for static IIS hosting. The Review component uses PDF.js's binary data factory option to read their original bytes on demand. |
| `wasm/` | The upstream JavaScript fallbacks for JPEG 2000 and JBIG2 images and their licenses. Review sets `useWasm: false`. |
| `LICENSE` | Apache License 2.0 for PDF.js. |

Dashboard Step 6 imports the library on demand. The worker and support files resolve relative to this versioned directory. The input is the byte content of the wizard's existing PDF blob. Reading those bytes requires no second HTTP or blob-URL request. Form widget appearances are painted into read-only canvases. The component destroys the document loading task and its worker when the preview closes or is replaced.

Ship this directory as one unit. When updating, vendor a new versioned directory, update both module references in the Review component, and change its cache key in the wizard. Serve the JavaScript modules from the same origin with a JavaScript MIME type. The integration requires no server-side renderer or build step.
