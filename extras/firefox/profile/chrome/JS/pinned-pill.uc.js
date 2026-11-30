// ==UserScript==
// @name           Pinned extensions in the right-side pill
// @description    Joins pinned toolbar extension buttons to the puzzle + hamburger capsule
// @include        main
// ==/UserScript==

(() => {
  const FALLBACK_SEGMENT = 38;
  const SELECTOR =
    '#nav-bar-customization-target > toolbaritem[id$="-browser-action"]:not([hidden])';
  let observer = null;
  let scheduled = false;

  const segmentWidth = () => {
    const value = getComputedStyle(document.documentElement)
      .getPropertyValue("--uc-pinned-ext-segment-width");
    const px = Number.parseFloat(value);
    return Number.isFinite(px) && px > 0 ? px : FALLBACK_SEGMENT;
  };

  const update = () => {
    scheduled = false;
    const buttons = [...document.querySelectorAll(SELECTOR)];
    const count = buttons.length;
    const width = segmentWidth();

    // The tab strip reserves this much extra space so tabs cannot slide under
    // the adopted icons.
    document.documentElement.style.setProperty(
      "--uc-pinned-ext-width",
      `${count * width}px`,
    );
    document.documentElement.toggleAttribute("data-uc-pinned-exts", count > 0);

    buttons.forEach((button, index) => {
      // DOM order is left-to-right. The last button sits nearest the puzzle,
      // so its right offset is one segment; earlier buttons add one each.
      button.classList.toggle("uc-ext-first", index === 0);
      button.style.setProperty(
        "--uc-ext-extra",
        `${(count - index) * width}px`,
      );
    });
  };

  const schedule = () => {
    if (scheduled) return;
    scheduled = true;
    requestAnimationFrame(update);
  };

  const listener = {
    onWidgetAdded: schedule,
    onWidgetRemoved: schedule,
    onWidgetMoved: schedule,
    onWidgetOverflow: schedule,
    onWidgetUnderflow: schedule,
    onAreaNodeRegistered: schedule,
  };

  const init = () => {
    const target = document.getElementById("nav-bar-customization-target");
    if (!target) {
      setTimeout(init, 500);
      return;
    }

    update();

    // Extension buttons are added/removed when the user pins/unpins them, and
    // hidden when Firefox moves one into the overflow panel.
    observer = new MutationObserver(schedule);
    observer.observe(target, {
      childList: true,
      subtree: true,
      attributes: true,
      attributeFilter: ["hidden"],
    });

    CustomizableUI.addListener(listener);
    window.addEventListener("aftercustomization", schedule);
    window.addEventListener("customizationchange", schedule);
    window.addEventListener("resize", schedule);
  };

  const teardown = () => {
    observer?.disconnect();
    CustomizableUI.removeListener(listener);
    window.removeEventListener("aftercustomization", schedule);
    window.removeEventListener("customizationchange", schedule);
    window.removeEventListener("resize", schedule);
  };

  window.addEventListener("unload", teardown, { once: true });

  if (document.readyState === "complete") {
    setTimeout(init, 800);
  } else {
    window.addEventListener("load", () => setTimeout(init, 800), {
      once: true,
    });
  }
})();
