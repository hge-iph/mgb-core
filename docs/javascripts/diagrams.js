/* Retain readable source when JavaScript or the diagram renderer is unavailable. */
(async function () {
  const blocks = Array.from(document.querySelectorAll("pre > code.language-mermaid"));
  if (!blocks.length) return;

  try {
    const { default: mermaid } = await import(
      "https://cdn.jsdelivr.net/npm/mermaid@11.4.1/dist/mermaid.esm.min.mjs"
    );
    mermaid.initialize({ startOnLoad: false, securityLevel: "strict", theme: "neutral" });
    for (const [index, block] of blocks.entries()) {
      try {
        const { svg } = await mermaid.render("architecture-diagram-" + index, block.textContent);
        const container = document.createElement("div");
        container.className = "architecture-diagram";
        container.setAttribute("role", "img");
        container.setAttribute("aria-label", block.parentElement.previousElementSibling?.textContent || "Architecture diagram");
        container.innerHTML = svg;
        const diagram = container.querySelector("svg");
        const bounds = diagram.viewBox.baseVal;
        diagram.setAttribute("width", bounds.width);
        diagram.setAttribute("height", bounds.height);
        block.parentElement.replaceWith(container);
      } catch (error) {
        console.warn("Diagram source retained after rendering failure", error);
      }
    }
  } catch (error) {
    console.warn("Diagram renderer unavailable; source retained", error);
  }
})();
