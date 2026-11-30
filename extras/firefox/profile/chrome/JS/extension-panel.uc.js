// ==UserScript==
// @name           Extensions into unified panel
// @description    Move the Bitwarden and Multi-Account Containers buttons into the extensions panel (once)
// @include        main
// @onlyonce
// ==/UserScript==

(() => {
  const IDS = [
    "_446900e4-71c2-419f-a6a7-df9c091e268b_-browser-action", // Bitwarden
    "_testpilot-containers-browser-action",                   // Firefox Multi-Account Containers
  ];
  const AREA = "unified-extensions-area";
  const PREF = "extensions.foxone.panelMoved";
  let tries = 0;

  // Only move each button once. Without this, a button the user pins later is
  // dragged back into the panel on every restart, which also fights the
  // pinned-pill.uc.js feature.
  const readMoved = () => {
    try {
      return new Set(
        (Services.prefs.getStringPref(PREF, "") || "").split(",").filter(Boolean),
      );
    } catch {
      return new Set();
    }
  };

  const writeMoved = (moved) => {
    try {
      Services.prefs.setStringPref(PREF, [...moved].join(","));
    } catch (e) {
      console.error("[theme] could not save extension-panel state", e);
    }
  };

  const move = () => {
    let pending = false;
    const moved = readMoved();

    for (const id of IDS) {
      if (!CustomizableUI.getWidget(id)) {
        pending = true;
        continue;
      }
      if (moved.has(id)) {
        continue;
      }

      const placement = CustomizableUI.getPlacementOfWidget(id);
      if (!placement || placement.area !== AREA) {
        try {
          CustomizableUI.addWidgetToArea(id, AREA);
        } catch (e) {
          console.error("[theme] could not move extension button", id, e);
        }
      }
      moved.add(id);
    }

    writeMoved(moved);
    if (pending && ++tries < 20) setTimeout(move, 500);
  };

  setTimeout(move, 1000);
})();
