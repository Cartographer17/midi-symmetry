(() => {
  const enhanced = new WeakSet();
  const viewportMargin = 8;
  const anchorGap = 4;
  const maxMenuRem = 28;
  let openSelect = null;
  let frame = 0;

  function positionMenu(select) {
    if (!select.isOpen) return;

    const control = select.$control[0];
    const menu = select.$dropdown[0];
    const content = select.$dropdown_content[0];
    const anchor = control.getBoundingClientRect();
    const viewport = window.visualViewport;
    const left = (viewport?.offsetLeft ?? 0) + viewportMargin;
    const top = (viewport?.offsetTop ?? 0) + viewportMargin;
    const right = left + (viewport?.width ?? window.innerWidth) - 2 * viewportMargin;
    const bottom = top + (viewport?.height ?? window.innerHeight) - 2 * viewportMargin;
    const sidebar = control.closest('.sidebar');
    const sidebarBounds = sidebar?.getBoundingClientRect();
    const visibleTop = Math.max(top, sidebarBounds?.top ?? top);
    const visibleBottom = Math.min(bottom, sidebarBounds?.bottom ?? bottom);
    if (!anchor.width || anchor.bottom <= visibleTop || anchor.top >= visibleBottom) {
      select.close();
      return;
    }

    const width = Math.min(anchor.width, right - left);
    menu.style.width = `${width}px`;
    menu.style.left = `${Math.max(left, Math.min(anchor.left, right - width))}px`;

    const above = anchor.top - top - anchorGap;
    const below = bottom - anchor.bottom - anchorGap;
    const chrome = menu.offsetHeight - content.offsetHeight;
    const maxHeight = maxMenuRem * parseFloat(getComputedStyle(document.documentElement).fontSize);
    const desired = Math.min(content.scrollHeight, maxHeight) + chrome;
    const opensAbove = below < desired && above > below;
    const available = Math.min(maxHeight, Math.max(0, (opensAbove ? above : below) - chrome));
    menu.style.setProperty('--backup-select-available', `${available}px`);
    menu.style.top = `${opensAbove ? anchor.top - anchorGap - menu.offsetHeight : anchor.bottom + anchorGap}px`;
  }

  function enhanceControl(event) {
    if (!document.getElementById('backup_nav') || !(event.target instanceof Element)) return;
    const wrapper = event.target.closest('.tab-content .selectize-control');
    const select = wrapper?.previousElementSibling?.selectize;
    if (!select || enhanced.has(select)) return;

    enhanced.add(select);
    const menu = select.$dropdown[0];
    menu.classList.add('backup-select-dropdown');
    document.body.appendChild(menu);
    select.positionDropdown = () => positionMenu(select);
    select.on('dropdown_open', () => {
      if (select.isOpen) openSelect = select;
    });
    const forget = () => {
      if (openSelect === select) openSelect = null;
    };
    select.on('dropdown_close', forget);
    select.on('destroy', forget);
  }

  function schedulePosition(event) {
    if (!openSelect || frame) return;
    if (event.target instanceof Element && event.target.closest('.backup-select-dropdown')) return;
    frame = window.requestAnimationFrame(() => {
      frame = 0;
      if (openSelect) positionMenu(openSelect);
    });
  }

  document.addEventListener('pointerdown', enhanceControl, true);
  document.addEventListener('focusin', enhanceControl, true);
  document.addEventListener('scroll', schedulePosition, { capture: true, passive: true });
  window.addEventListener('resize', schedulePosition);
  window.visualViewport?.addEventListener('resize', schedulePosition);
  window.visualViewport?.addEventListener('scroll', schedulePosition);
})();
