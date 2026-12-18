// Kanji hover for Tentou (local dataset + API fallback).
// Scans #kanjiHover, wraps each kanji in a hover target, lazily loads the
// bundled _kanjiData.js on first hover/tap, and shows a centered dark tooltip
// styled like the Example 3 overlay. Kanji missing from the local dataset fall
// back to kanjiapi.dev. Card renders instantly; nothing blocks on load.
(function () {
  function initializeKanjiHover() {
  var ROOT = document.getElementById("kanjiHover");
  if (!ROOT) return;

  // Anki keeps the reviewer webview alive across cards, so elements appended to
  // <body> persist. Reuse a single tooltip and reset it on every card render so
  // a tooltip left open when the card changed is never carried to the next card.
  var tip = document.getElementById("kanjiHoverTip");
  if (!tip) {
    tip = document.createElement("div");
    tip.id = "kanjiHoverTip";
    tip.className = "kanji-hover-div";
    document.body.appendChild(tip);
  }
  tip.innerHTML = "";
  tip.style.display = "none";

  // inject the tooltip styles once, not once per card
  if (!document.getElementById("kanjiHoverStyle")) {
    var style = document.createElement("style");
    style.id = "kanjiHoverStyle";
    style.textContent =
    "\n" +
    ".kanji-hover-div {" +
    "  position: fixed;" +
    "  top: 50%;" +
    "  left: 50%;" +
    "  -webkit-transform: translate(-50%, -50%);" +
    "  transform: translate(-50%, -50%);" +
    "  width: 30vw;" +
    "  max-width: 640px;" +
    "  background-color: #1E1A1E;" +
    "  color: #fff;" +
    "  text-align: center;" +
    "  padding: 6px 12px;" +
    "  border-radius: 6px;" +
    "  z-index: 1000;" +
    "  display: none;" +
    "  font-size: 20px;" +
    "  line-height: 1.6;" +
    "  pointer-events: none;" +
    "  box-shadow: 0 8px 24px rgba(0,0,0,0.4);" +
    "  white-space: normal;" +
    "  word-break: break-word;" +
    "}" +
    ".kanji-hover-div .kh-label { color: #e95464; }" +
    "@media only screen and (max-width: 768px) {" +
    "  .kanji-hover-div { width: 90vw; }" +
    "}" +
    "\n";
    document.head.appendChild(style);
  }

  function isKanji(ch) {
    return /[\u4E00-\u9FAF]/.test(ch);
  }

  // wrap each kanji in a hover target; readings (<rt>) stay untouched so the
  // word keeps its furigana and the front/back positions stay identical
  function wrapText(node) {
    var parent = node.parentNode;
    if (parent && parent.tagName === "RT") return;
    var text = node.textContent;
    var frag = null;
    var i;
    for (i = 0; i < text.length; i++) {
      var c = text[i];
      if (isKanji(c)) {
        if (!frag) {
          frag = document.createDocumentFragment();
          if (i > 0) frag.appendChild(document.createTextNode(text.slice(0, i)));
        }
        var span = document.createElement("span");
        span.className = "kanjiHoverTarget";
        span.textContent = c;
        frag.appendChild(span);
      } else if (frag) {
        frag.appendChild(document.createTextNode(c));
      }
    }
    if (frag) parent.replaceChild(frag, node);
  }

  (function walk(el) {
    var kids = Array.prototype.slice.call(el.childNodes);
    for (var i = 0; i < kids.length; i++) {
      var k = kids[i];
      if (k.nodeType === Node.TEXT_NODE) {
        wrapText(k);
      } else if (k.nodeType === Node.ELEMENT_NODE) {
        var tag = k.tagName;
        if (tag === "RT" || tag === "SCRIPT" || tag === "STYLE") continue;
        walk(k);
      }
    }
  })(ROOT);

  var data = {}; // char -> tooltip HTML
  var pending = {}; // char -> in-flight promise

  // The local dataset is referenced from the template (data-kanji-src) so Anki
  // includes it when sharing a deck, but only loaded on first hover/tap.
  var dataSrc = ROOT.getAttribute("data-kanji-src") || "_kanjiData.js";

  function loadKanjiData() {
    if (window.KANJI_DATA) return Promise.resolve(window.KANJI_DATA);
    if (window.__kanjiHoverDataPromise) return window.__kanjiHoverDataPromise;
    window.__kanjiHoverDataPromise = new Promise(function (resolve, reject) {
      var script = document.createElement("script");
      script.src = dataSrc;
      script.async = true;
      script.onload = function () {
        if (window.KANJI_DATA) resolve(window.KANJI_DATA);
        else reject(new Error("Kanji data missing"));
      };
      script.onerror = function () {
        reject(new Error("Failed to load " + dataSrc));
      };
      document.head.appendChild(script);
    }).catch(function () {
      window.__kanjiHoverDataPromise = null;
      return null;
    });
    return window.__kanjiHoverDataPromise;
  }

  function compactKanji(char, entry) {
    return {
      kanji: char,
      meanings: entry.m || [],
      kun_readings: entry.k || [],
      on_readings: entry.o || [],
    };
  }

  function localData(char) {
    if (!data[char] && window.KANJI_DATA && window.KANJI_DATA[char]) {
      data[char] = buildString(compactKanji(char, window.KANJI_DATA[char]));
    }
    return data[char];
  }

  function buildString(k) {
    var s = '<span class="kh-label">Kanji:</span> ' + k.kanji + "<br>";
    s += '<span class="kh-label">Meaning:</span> ' + (k.meanings || []).join(", ");
    if (k.kun_readings && k.kun_readings.length)
      s += "<br>" + '<span class="kh-label">Kun\'yomi:</span> ' + k.kun_readings.join(", ");
    if (k.on_readings && k.on_readings.length)
      s += "<br>" + '<span class="kh-label">On\'yomi:</span> ' + k.on_readings.join(", ");
    s +=
      '<div class="kh-stroke-block">' +
      '<div class="kh-label">Stroke order:</div>' +
      '<div class="kh-stroke-order" lang="ja">' + k.kanji + "</div>" +
      "</div>";
    return s;
  }

  function fetchKanji(char) {
    if (data[char] || localData(char)) return Promise.resolve();
    if (pending[char]) return pending[char];
    var p = loadKanjiData()
      .then(function (dataset) {
        if (dataset && dataset[char]) {
          data[char] = buildString(compactKanji(char, dataset[char]));
          return;
        }
        return fetch("https://kanjiapi.dev/v1/kanji/" + encodeURIComponent(char))
          .then(function (r) {
            if (!r.ok) throw new Error("HTTP " + r.status);
            return r.json();
          })
          .then(function (item) {
            data[char] = buildString(item);
          });
      })
      .catch(function () {
        delete pending[char];
      });
    pending[char] = p;
    return p;
  }

  function showTip(char) {
    if (!data[char]) return;
    tip.innerHTML = data[char];
    tip.style.display = "block";
  }

  function showLoading(char) {
    tip.innerHTML =
      '<span class="kh-label">Kanji:</span> ' +
      char +
      '<br><span style="opacity:0.7">Loading\u2026</span>';
    tip.style.display = "block";
  }

  function hideTip() {
    tip.innerHTML = "";
    tip.style.display = "none";
  }

  // Touch devices cannot hover: a single tap opens a kanji tooltip and a double
  // tap on the word plays audio. Desktop keeps mouseenter/mouseleave hover.
  var userAgent = navigator.userAgent || "";
  var isTouch = /Android|iPhone|iPad|iPod/i.test(userAgent) ||
    (/Macintosh/i.test(userAgent) && navigator.maxTouchPoints > 1);

  var targets = document.getElementsByClassName("kanjiHoverTarget");

  if (isTouch) {
    // mobile: a single tap immediately opens its kanji tooltip. A rapid second
    // tap anywhere on the word, or a repeat tap on that kanji, plays audio.
    var openChar = "";
    var lastTap = 0;
    var doubleTapDelay = 500;

    function playDictAudio() {
      var holder = document.getElementById("js_audiodict");
      if (!holder) return;
      var btn = holder.querySelector(".replay-button, .replaybutton, .soundLink");
      if (btn) btn.click();
    }

    function handleDoubleTap() {
      lastTap = 0;
      if (openChar) {
        openChar = "";
        hideTip();
      }
      playDictAudio();
    }

    var word = ROOT.querySelector(".display-word") || ROOT;
    word.classList.add("tappable");
    word.addEventListener(
      "touchend",
      function (e) {
        e.stopPropagation();
        var now = Date.now();
        var target =
          e.target && e.target.closest
            ? e.target.closest(".kanjiHoverTarget")
            : null;
        var ch = target ? target.textContent : "";
        var rapidDoubleTap = lastTap && now - lastTap < doubleTapDelay;
        var tapOnOpenKanji = openChar && ch && openChar === ch;

        if (rapidDoubleTap || tapOnOpenKanji) {
          handleDoubleTap();
          return;
        }
        lastTap = now;
        if (!target) return;
        openChar = ch;
        if (data[ch] || localData(ch)) {
          showTip(ch);
        } else {
          showLoading(ch);
          fetchKanji(ch).then(function () {
            if (openChar === ch) showTip(ch);
          });
        }
      },
      { passive: true }
    );

    // a plain tap anywhere outside the word closes an open tooltip
    document.addEventListener(
      "touchend",
      function (e) {
        if (!word.contains(e.target) && openChar) {
          openChar = "";
          lastTap = 0;
          hideTip();
        }
      },
      true
    );
  } else {
    var currentChar = "";
    Array.prototype.forEach.call(targets, function (el) {
      el.addEventListener("mouseenter", function () {
        currentChar = el.textContent;
        var ch = currentChar;
        if (data[ch] || localData(ch)) {
          showTip(ch);
          return;
        }
        showLoading(ch);
        fetchKanji(ch).then(function () {
          if (currentChar === ch) showTip(ch);
        });
      });
      el.addEventListener("mouseleave", function () {
        if (currentChar === el.textContent) {
          currentChar = "";
          hideTip();
        }
      });
    });
  }

  }

  if (typeof onUpdateHook !== "undefined" && onUpdateHook && typeof onUpdateHook.push === "function") {
    onUpdateHook.push(initializeKanjiHover);
  } else {
    initializeKanjiHover();
  }
})();
