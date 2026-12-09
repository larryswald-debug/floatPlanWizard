import { AnnotationMode, getDocument, GlobalWorkerOptions } from "../../vendor/pdfjs/6.5.438/pdf.min.js";

const assets = new URL("../../vendor/pdfjs/6.5.438/", import.meta.url);
GlobalWorkerOptions.workerSrc = new URL("pdf.worker.min.js", assets).href;
const cssPixelsPerPoint = 96 / 72;

// IIS can serve these binary resources without installing new MIME mappings
// for Adobe character maps (.bcmap) or Type 1 fonts (.pfb).
class ReviewPdfData {
  constructor(paths) { this.paths = paths; }
  async fetch({ kind, filename }) {
    const name = /\.(bcmap|pfb)$/.test(filename) ? filename + ".bin" : filename;
    const response = await fetch(new URL(encodeURIComponent(name), this.paths[kind]));
    if (!response.ok) throw new Error("Unable to load PDF support data.");
    return new Uint8Array(await response.arrayBuffer());
  }
}

export default {
  props: { blob: { type: Blob, required: true } },
  template: `
    <section ref="workspace" class="review-workspace" :class="{ 'is-expanded': expanded }" aria-label="Float plan PDF preview">
      <p v-if="error" class="review-notice alert alert-warning" role="alert">{{ error }}</p>
      <p v-else-if="!sizes.length" class="review-notice" role="status">Loading PDF preview…</p>
      <template v-else>
        <nav class="review-sidebar" aria-label="PDF pages">
          <strong>Pages ({{ sizes.length }})</strong>
          <div class="review-thumbnails">
            <button v-for="(_, i) in sizes" :key="i" class="review-thumb" type="button"
                    :aria-label="'Show PDF page ' + (i + 1)" :aria-current="current === i + 1 ? 'page' : null" @click="go(i + 1)">
              <span data-thumb-surface></span><span class="review-thumb-number">{{ i + 1 }}</span>
            </button>
          </div>
        </nav>
        <div class="review-document">
          <div class="review-toolbar" role="group" aria-label="PDF controls">
            <span class="review-doc-name"><svg aria-hidden="true" viewBox="0 0 24 24"><path d="M5 2h9l5 5v15H5zM14 2v6h5"/></svg>Float Plan (PDF)</span>
            <div class="review-pagination">
              <button type="button" aria-label="Previous PDF page" :disabled="current === 1" @click="go(current - 1)"><svg aria-hidden="true" viewBox="0 0 24 24"><path d="m14 6-6 6 6 6"/></svg></button>
              <span aria-live="polite">Page {{ current }} of {{ sizes.length }}</span>
              <button type="button" aria-label="Next PDF page" :disabled="current === sizes.length" @click="go(current + 1)"><svg aria-hidden="true" viewBox="0 0 24 24"><path d="m10 6 6 6-6 6"/></svg></button>
            </div>
            <div class="review-zoom">
              <button type="button" aria-label="Zoom out" :disabled="zoom <= 25" @click="adjustZoom(-25)">−</button>
              <output aria-label="Zoom level">{{ zoom }}%</output>
              <button type="button" aria-label="Zoom in" :disabled="zoom >= 200" @click="adjustZoom(25)">+</button>
              <button type="button" class="review-expand" :aria-label="expanded ? 'Exit expanded preview' : 'Expand preview'" :aria-pressed="expanded" @click="toggleExpanded">
                <svg aria-hidden="true" viewBox="0 0 24 24"><path :d="expanded ? 'M3 8h5V3m8 0v5h5M3 16h5v5m8 0v-5h5' : 'M9 3H3v6m12-6h6v6M3 15v6h6m12-6v6h-6'"/></svg>
              </button>
            </div>
          </div>
          <div ref="scroller" class="review-scroll" tabindex="0" aria-label="Scrollable PDF pages" @scroll.passive="syncPage">
            <div class="review-paper-stack">
              <div v-for="(size, i) in sizes" :key="i" class="review-paper" role="img" :aria-label="'Float plan, page ' + (i + 1)"
                   :style="{ width: size.width * zoom / 100 + 'px', aspectRatio: size.width + '/' + size.height }"></div>
            </div>
          </div>
        </div>
      </template>
    </section>`,

  setup(props) {
    const { ref, onMounted, onBeforeUnmount, nextTick } = window.Vue;
    const workspace = ref(null);
    const scroller = ref(null);
    const sizes = ref([]);
    const current = ref(1);
    const zoom = ref(100);
    const expanded = ref(false);
    const error = ref("");
    let live = true;
    let fitWidth = true;
    let navigationScrollTop = null;
    let pages = [];
    let loadTask;
    let observer;
    let revision = 0;
    const documentRenders = new Set();
    const thumbnailRenders = new Set();

    function sheets() {
      return scroller.value.querySelectorAll(".review-paper");
    }
    function go(number) {
      if (!scroller.value || number < 1 || number > pages.length) return;
      const frame = scroller.value;
      const top = sheets()[number - 1].getBoundingClientRect().top - frame.getBoundingClientRect().top;
      frame.scrollTop += top - 10;
      // At low zoom, two pages can share the last scroll position. Retain
      // the requested page until the reader actually scrolls somewhere else.
      navigationScrollTop = frame.scrollTop;
      current.value = number;
    }
    function syncPage() {
      const frame = scroller.value;
      if (!frame) return;
      if (navigationScrollTop !== null && Math.abs(frame.scrollTop - navigationScrollTop) < 1) return;
      navigationScrollTop = null;
      const items = Array.from(sheets());
      const nearTop = frame.getBoundingClientRect().top + Math.min(80, frame.clientHeight / 3);
      const reached = items.filter(sheet => sheet.getBoundingClientRect().top <= nearTop);
      current.value = frame.scrollTop > 0 && frame.scrollTop + frame.clientHeight >= frame.scrollHeight - 1
        ? items.length : Math.max(1, reached.length);
    }

    // Render into a detached canvas. A cancelled zoom or a closed wizard can
    // never replace a newer page, or render into a canvas still in use.
    async function paint(page, target, scale, tasks) {
      const viewport = page.getViewport({ scale });
      const canvas = document.createElement("canvas");
      canvas.width = Math.ceil(viewport.width);
      canvas.height = Math.ceil(viewport.height);
      const task = page.render({ canvas, viewport, annotationMode: AnnotationMode.ENABLE });
      tasks.add(task);
      try {
        await task.promise;
        if (live && tasks.has(task)) {
          if (target.firstChild) target.firstChild.width = target.firstChild.height = 0;
          target.replaceChildren(canvas);
        }
      } catch (err) {
        if (err.name !== "RenderingCancelledException" && live) throw err;
      } finally {
        tasks.delete(task);
        if (!canvas.isConnected) canvas.width = canvas.height = 0;
      }
    }
    function cancel(tasks) {
      for (const task of tasks) task.cancel();
      tasks.clear();
    }
    async function paintDocument() {
      const id = ++revision;
      cancel(documentRenders);
      const scale = cssPixelsPerPoint * zoom.value / 100 * Math.min(window.devicePixelRatio || 1, 2);
      const targets = sheets();
      try {
        for (let i = 0; i < pages.length && live && id === revision; i++) {
          await paint(pages[i], targets[i], scale, documentRenders);
        }
      } catch {
        if (live && id === revision) error.value = "Unable to render the PDF preview.";
      }
    }
    function setZoom(value) {
      if (!live || value === zoom.value) return;
      const page = current.value;
      zoom.value = value;
      nextTick(() => {
        if (!live || !scroller.value) return;
        go(page);
        paintDocument();
      });
    }
    function adjustZoom(delta) {
      fitWidth = false;
      setZoom(Math.max(25, Math.min(200, zoom.value + delta)));
    }
    function fittedZoom() {
      const widest = Math.max(...sizes.value.map(size => size.width));
      return Math.max(1, Math.min(100, Math.floor((scroller.value.clientWidth - 28) * 100 / widest)));
    }
    function fullscreenChanged() {
      expanded.value = document.fullscreenElement === workspace.value;
    }
    function collapseOnEscape(event) {
      if (expanded.value && event.key === "Escape" && !document.fullscreenElement) expanded.value = false;
    }
    async function toggleExpanded() {
      if (expanded.value) {
        if (document.fullscreenElement === workspace.value) await document.exitFullscreen();
        expanded.value = false;
      } else {
        try {
          if (workspace.value.requestFullscreen) await workspace.value.requestFullscreen();
        } catch { /* Embedded and mobile browsers may only allow in-page expansion. */ }
        if (live) expanded.value = true;
      }
    }
    onMounted(async () => {
      document.addEventListener("fullscreenchange", fullscreenChanged);
      document.addEventListener("keydown", collapseOnEscape);
      try {
        const data = await props.blob.arrayBuffer();
        if (!live) return;
        loadTask = getDocument({
          data,
          BinaryDataFactory: ReviewPdfData,
          cMapUrl: new URL("cmaps/", assets).href,
          standardFontDataUrl: new URL("standard_fonts/", assets).href,
          wasmUrl: new URL("wasm/", assets).href,
          useWasm: false
        });
        const pdf = await loadTask.promise;
        if (!live) return;
        pages = await Promise.all(Array.from({ length: pdf.numPages }, (_, i) => pdf.getPage(i + 1)));
        if (!live) return;
        sizes.value = pages.map(page => {
          const { width, height } = page.getViewport({ scale: cssPixelsPerPoint });
          return { width, height };
        });
        await nextTick();
        if (!live) return;
        zoom.value = fittedZoom();
        await nextTick();
        if (!live) return;
        observer = new ResizeObserver(() => {
          if (live && fitWidth && scroller.value) setZoom(fittedZoom());
        });
        observer.observe(scroller.value);
        paintDocument();
        const targets = workspace.value.querySelectorAll("[data-thumb-surface]");
        for (let i = 0; live && i < pages.length; i++) {
          await paint(pages[i], targets[i], 260 * cssPixelsPerPoint / sizes.value[i].width, thumbnailRenders);
        }
      } catch {
        if (live) error.value = "Unable to render the PDF preview.";
      }
    });
    onBeforeUnmount(() => {
      live = false;
      observer?.disconnect();
      document.removeEventListener("fullscreenchange", fullscreenChanged);
      document.removeEventListener("keydown", collapseOnEscape);
      cancel(documentRenders);
      cancel(thumbnailRenders);
      for (const canvas of workspace.value.querySelectorAll("canvas")) canvas.width = canvas.height = 0;
      if (loadTask) loadTask.destroy().catch(() => {});
      pages = [];
    });
    return { workspace, scroller, sizes, current, zoom, expanded, error, go, syncPage, adjustZoom, toggleExpanded };
  }
};
