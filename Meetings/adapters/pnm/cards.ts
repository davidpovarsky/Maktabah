import type { Room } from 'livekit-client';

/** Shows what a participant chose to share when their tile, or their name in the participants
 * list, is clicked. It only listens and floats above the original interface. */
type Item =
  | { kind: 'link'; url: string; title: string }
  | { kind: 'source'; shareID: string; anchor: unknown; title: string; excerpt: string };
type Card = { identity: string; displayName: string; items: Item[] };
type Session = { roomID: string; identity: string; sessionToken: string };

const words = {
  he: {
    empty: 'אין כאן מקורות או קישורים משותפים',
    mine: 'כך רואים אותך שאר המשתתפים',
    choose: 'לבחור מה להציג',
    close: 'סגירה',
    source: 'מקור',
    failed: 'לא ניתן לטעון כרגע',
    hidden: 'אזור הלימוד לא מוצג כרגע',
  },
  en: {
    empty: 'No shared sources or links here',
    mine: 'This is what others see on your card',
    choose: 'Choose what to show',
    close: 'Close',
    source: 'Source',
    failed: 'Could not load right now',
    hidden: 'The study area is not visible right now',
  },
};
const css = `.itorah-card{position:fixed;z-index:10000;width:min(320px,calc(100vw - 24px));max-height:min(420px,70vh);overflow:auto;padding:14px;border-radius:14px;background:#fffefa;color:#263c34;border:1px solid #dfe4dc;box-shadow:0 14px 44px #20372c33;font-size:14px;line-height:1.5}
.itorah-card header{display:flex;align-items:center;justify-content:space-between;gap:8px;margin-bottom:8px}.itorah-card h2{margin:0;font-size:16px;font-weight:600;overflow:hidden;text-overflow:ellipsis}
.itorah-card button,.itorah-card a{font:inherit;color:inherit;cursor:pointer;text-align:start}.itorah-card :focus-visible{outline:2px solid #2e6855;outline-offset:2px}
.itorah-card .row{display:block;width:100%;padding:9px 11px;margin-top:6px;border-radius:10px;background:#e6eee7;text-decoration:none}.itorah-card .row:hover{background:#d8e5da}.itorah-card .row b{display:block;font-weight:500;overflow-wrap:anywhere}.itorah-card small{display:block;color:#5c6b63;overflow-wrap:anywhere}
.itorah-card .close{width:30px;height:30px;text-align:center;border-radius:8px}.itorah-card .choose{margin-top:10px;padding:7px 12px;border-radius:9px;background:#2e6855;color:#fffefa}
.dark .itorah-card{background:#1b2620;color:#e7eee5;border-color:#34463a}.dark .itorah-card .row{background:#2c4737}.dark .itorah-card small{color:#a3b5a8}
.video-camera-item-inner{cursor:pointer}`;

/** The first text node is the bare name; upstream appends "(me)" and icons after it. */
const bareName = (el: Element | null) => el?.childNodes[0]?.textContent?.trim() ?? '';

/** The tile carries no identity, so follow its video element, and fall back to the shown name.
 * Two people can share a name; the caller then shows both cards. */
export function matches(
  room: Pick<Room, 'localParticipant' | 'remoteParticipants'>,
  video: unknown,
  name: string,
): string[] {
  const people = [room.localParticipant, ...room.remoteParticipants.values()];
  const owner = people.find((person) =>
    [...person.videoTrackPublications.values()].some(
      (publication) =>
        !!video && publication.track?.attachedElements.includes(video as HTMLMediaElement),
    ),
  );
  if (owner) return [owner.identity];
  return people.filter((person) => name && person.name === name).map((person) => person.identity);
}

export function attachCards(room: Room, session: Session, active: () => boolean) {
  const { roomID, identity, sessionToken } = session;
  let panel: HTMLElement | undefined;
  let timer: ReturnType<typeof setTimeout> | undefined;
  let opened = 0;
  const t = () => words[document.documentElement.lang.startsWith('he') ? 'he' : 'en'];
  const frame = () => {
    const url = new URL('/study', location.origin);
    url.searchParams.set('room', roomID);
    const found = document.querySelector<HTMLIFrameElement>(
      '.external-display-link-wrapper iframe',
    );
    return found?.src === url.href && found.contentWindow?.location.href === url.href
      ? found.contentWindow
      : undefined;
  };
  const close = () => {
    opened++;
    clearTimeout(timer);
    panel?.remove();
    panel = undefined;
  };
  const tell = (message: object) => {
    const target = frame();
    if (!target) return note(t().hidden);
    target.postMessage({ roomID, ...message }, location.origin);
    close();
  };
  const el = <K extends keyof HTMLElementTagNameMap>(tag: K, text = '', className = '') => {
    const node = document.createElement(tag);
    node.textContent = text;
    node.className = className;
    if (node instanceof HTMLButtonElement) node.type = 'button';
    return node;
  };
  const note = (text: string) => {
    const status = panel?.querySelector('[role=status]');
    if (status) status.textContent = text;
  };
  const draw = (cards: Card[]) => {
    if (!panel) return;
    const focused = panel.contains(document.activeElement);
    panel.replaceChildren();
    const shut = el('button', '×', 'close');
    shut.setAttribute('aria-label', t().close);
    shut.onclick = close;
    if (!cards.length) panel.append(shut);
    cards.forEach((card, index) => {
      const header = el('header');
      const title = el('h2', card.displayName);
      title.dir = 'auto';
      header.append(title);
      if (!index) header.append(shut);
      panel!.append(header);
      if (card.identity === identity) panel!.append(el('small', t().mine));
      if (!card.items.length) panel!.append(el('p', t().empty));
      for (const item of card.items) {
        const row = item.kind === 'link' ? el('a', '', 'row') : el('button', '', 'row');
        const name = el('b', item.title);
        name.dir = 'auto';
        row.append(name);
        if (item.kind === 'link') {
          const link = row as HTMLAnchorElement;
          const url = new URL(item.url);
          if (url.protocol !== 'https:') continue;
          link.href = url.href;
          link.target = '_blank';
          link.rel = 'noopener noreferrer';
          // Always show the real address, whatever title the participant wrote.
          const host = el('small', url.hostname);
          host.dir = 'ltr';
          link.append(host);
        } else {
          const { shareID, anchor } = item;
          const place = el('small', item.excerpt || t().source);
          place.dir = 'auto';
          row.append(place);
          row.onclick = () => tell({ type: 'itorah.study.open', shareID, anchor });
        }
        panel!.append(row);
      }
      if (card.identity === identity) {
        const choose = el('button', t().choose, 'choose');
        choose.onclick = () => tell({ type: 'itorah.study.card' });
        panel!.append(choose);
      }
    });
    const status = el('p');
    status.setAttribute('role', 'status');
    panel.append(status);
    if (focused) shut.focus({ preventScroll: true });
  };
  const show = (people: string[], box?: DOMRect) => {
    close();
    if (!active() || !people.length) return;
    const run = opened;
    panel = el('div', '', 'itorah-card');
    panel.setAttribute('role', 'dialog');
    panel.setAttribute('aria-label', t().choose);
    panel.dir = document.documentElement.lang.startsWith('he') ? 'rtl' : 'ltr';
    panel.tabIndex = -1;
    document.body.append(panel);
    const place = () => {
      if (!panel) return;
      const { offsetWidth: w, offsetHeight: h } = panel;
      const x = box ? (box.left > w + 20 ? box.left - w - 8 : box.right + 8) : (innerWidth - w) / 2;
      const y = box ? box.top : (innerHeight - h) / 2;
      panel.style.left = Math.max(12, Math.min(x, innerWidth - w - 12)) + 'px';
      panel.style.top = Math.max(12, Math.min(y, innerHeight - h - 12)) + 'px';
    };
    let last = '';
    const load = async () => {
      try {
        const res = await fetch(
          '/api/meetings/v2/rooms/' + encodeURIComponent(roomID) + '/cards',
          {
            headers: { Authorization: 'Bearer ' + sessionToken },
            redirect: 'error',
            cache: 'no-store',
          },
        );
        if (!res.ok) throw Error('cards');
        const { cards }: { cards: Card[] } = await res.json();
        if (run !== opened) return;
        if (!active()) return close();
        const chosen = cards.filter((card) => people.includes(card.identity));
        if (!chosen.length) return close();
        if (JSON.stringify(chosen) !== last) {
          last = JSON.stringify(chosen);
          panel?.setAttribute('aria-label', chosen.map((card) => card.displayName).join(', '));
          draw(chosen);
          place();
        }
      } catch {
        if (run !== opened || !panel) return;
        if (!last) {
          draw([]);
          place();
        }
        note(t().failed);
      }
      if (run === opened) timer = setTimeout(load, 3000);
    };
    panel.focus({ preventScroll: true });
    void load();
  };
  const click = (event: MouseEvent) => {
    const target = event.target instanceof Element ? event.target : null;
    if (!target || panel?.contains(target)) return;
    if (panel) close();
    if (target.closest('button, a, input, [role=menuitem]')) return;
    const tile = target.closest('.video-camera-item-inner');
    if (tile)
      return show(
        matches(room, tile.querySelector('video'), bareName(tile.querySelector('.name'))),
        tile.getBoundingClientRect(),
      );
    const row = target.closest('.all-participants-wrap .left');
    const name = bareName(row?.querySelector('p') ?? null);
    if (row && name) show(matches(room, undefined, name), row.getBoundingClientRect());
  };
  const key = (event: KeyboardEvent) => {
    if (event.key === 'Escape' && panel) close();
  };
  const message = (event: MessageEvent) => {
    if (
      event.origin === location.origin &&
      event.data?.type === 'itorah.card.show' &&
      event.data.roomID === roomID &&
      typeof event.data.identity === 'string' &&
      event.source === frame()
    )
      show([event.data.identity]);
  };
  const style = el('style', css);
  document.head.append(style);
  document.addEventListener('click', click);
  document.addEventListener('keydown', key);
  window.addEventListener('message', message);
  return () => {
    close();
    style.remove();
    document.removeEventListener('click', click);
    document.removeEventListener('keydown', key);
    window.removeEventListener('message', message);
  };
}
