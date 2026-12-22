// Picking on a canvas page: tools/canvas.py puts it into the page, whose
// `data-pick` and `data-note` hold the picks already recorded. A change is
// kept in this browser until the page itself holds another answer.
(() => {
  const el = (tag, className, props = {}) =>
    Object.assign(document.createElement(tag), { className, ...props });
  // "4’ü": the accusative of a number's last spoken word.
  const suffix = (n) =>
    n % 10
      ? ["", "i", "si", "ü", "ü", "i", "sı", "si", "i", "u"][n % 10]
      : ["", "u", "si", "u", "ı", "si", "ı", "i", "i", "ı"][(n / 10) % 10];
  const key = `canvas:${location.pathname}`;
  let drafts = {};
  try {
    drafts = JSON.parse(localStorage.getItem(key)) || {};
  } catch {
    // No storage here: the picks last until the page closes.
  }

  const rows = [...document.querySelectorAll("[data-row]")].map((section) => {
    const code = section.dataset.row;
    const columns = [...section.querySelectorAll("[data-option]")];
    const note = el("input", "cv-note", {
      type: "text",
      placeholder: "Not: istersen bir cümle",
      value: section.dataset.note || "",
    });
    note.setAttribute("aria-label", `${code} için not`);
    const row = { code, columns, note };
    row.pick = columns.find((c) => "pick" in c.dataset)?.dataset.option;
    row.recorded = answer(row);
    const draft = drafts[code];
    if (draft && draft.recorded === row.recorded) {
      row.pick = columns.find((c) => c.dataset.option === draft.pick)?.dataset.option;
      note.value = draft.note;
    }

    section.querySelector("h2")?.prepend(el("span", "cv-code", { textContent: code }));
    for (const column of columns) {
      const { option } = column.dataset;
      const title = column.querySelector("h3") || column.insertBefore(el("h3", ""), column.firstChild);
      const radio = el("input", "cv-radio", { type: "radio", name: `cv-${code}` });
      radio.setAttribute("aria-label", `${code} ${option}: ${title.textContent}`);
      title.prepend(radio, el("span", "cv-code", { textContent: option }));
      if ("rec" in column.dataset) title.append(el("span", "cv-rec", { textContent: "Önerilen" }));
      radio.addEventListener("change", () => choose(row, option));
      column.addEventListener("click", (event) => {
        // A drawing's live parts keep their own clicks.
        if (event.target.closest("a[href], input, textarea, select, summary, video, audio")) {
          if (event.target !== radio) return;
        } else if (row.pick === option) {
          return choose(row, undefined);
        }
        choose(row, option);
      });
    }
    note.addEventListener("input", update);
    section.append(note);
    return row;
  });

  const count = el("div", "cv-count");
  const line = el("div", "cv-line");
  const copy = el("button", "cv-copy", { type: "button" });
  const text = el("div", "");
  text.append(count, line);
  const bar = el("div", "cv-bar");
  bar.append(text, copy);
  document.body.append(bar);
  copy.addEventListener("click", async () => {
    const copied = await write(line.textContent);
    copy.textContent = copied ? "Kopyalandı" : "Satırı seçip kopyala";
    if (!copied) getSelection().selectAllChildren(line);
  });
  update();

  function choose(row, option) {
    row.pick = option;
    update();
  }

  /** The row's part of the line, empty while it has no answer. */
  function answer(row) {
    // The note ends at the next quote.
    const note = row.note.value.replace(/["“”\s]+/g, " ").trim();
    if (!row.pick && !note) return "";
    return [row.code, row.pick, note && `"${note}"`].filter(Boolean).join(" ");
  }

  function update() {
    for (const row of rows) {
      for (const column of row.columns) {
        const picked = column.dataset.option === row.pick;
        column.toggleAttribute("data-pick", picked);
        column.querySelector(".cv-radio").checked = picked;
      }
    }
    const picked = rows.filter((row) => row.pick).length;
    count.textContent =
      picked === 0
        ? `${rows.length} soru, henüz seçim yok`
        : picked === rows.length
          ? `${rows.length} sorunun hepsi seçildi`
          : `${rows.length} sorudan ${picked}’${suffix(picked)} seçildi`;
    line.textContent = rows.map(answer).filter(Boolean).join(" · ");
    copy.textContent = "Cevapları kopyala";
    copy.disabled = !line.textContent;
    drafts = {};
    for (const row of rows) {
      if (answer(row) === row.recorded) continue;
      drafts[row.code] = { pick: row.pick, note: row.note.value, recorded: row.recorded };
    }
    try {
      localStorage.setItem(key, JSON.stringify(drafts));
    } catch {
      // As above.
    }
  }

  /** Copies [value]; a page opened from disk may not have the new API. */
  async function write(value) {
    const area = el("textarea", "", { value });
    area.style.cssText = "position:fixed;opacity:0";
    document.body.append(area);
    area.select();
    const copied = document.execCommand("copy");
    area.remove();
    copy.focus();
    if (copied) return true;
    try {
      await navigator.clipboard.writeText(value);
      return true;
    } catch {
      return false;
    }
  }
})();
