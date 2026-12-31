"""Real, overlapping actions on a live board. No skipped or accelerated cues."""
import argparse

from conversion import center, find
from support import Tab, start_browser


WATCH = """
(() => {
  const log = window.billboard = {cards: [], inputs: [], errors: []};
  const seen = new WeakMap();
  const stamp = () => Math.round(performance.now());
  function sample() {
    const node = document.querySelector('.lscards-showcase');
    if (!node) return;
    const face = node.querySelector('canvas');
    if (!face) return;
    if (!seen.has(node)) {
      const row = {start: stamp(), moves: 0};
      seen.set(node, row);
      log.cards.push(row);
      if (node.style.pointerEvents !== 'none' || face.style.pointerEvents !== 'none' ||
          node.getAttribute('aria-hidden') !== 'true') log.errors.push('interactive duplicate');
    }
    const row = seen.get(node);
    row.moves++;
    if (parseFloat(node.style.opacity) >= .98) row.full ??= stamp();
    if (row.full && parseFloat(node.style.opacity) < .05) row.faded ??= stamp();
  }
  const changes = new MutationObserver(sample);
  changes.observe(document, {subtree:true, childList:true, attributes:true,
                             attributeFilter:['style']});
  window.addEventListener('pointerdown', () => {
    const node = document.querySelector('.lscards-showcase');
    log.inputs.push({time: stamp(), visible: !!node && parseFloat(node.style.opacity) > 0});
  }, true);
})();
"""


# The flying face has just a title. Only its actionable hand button carries
# the kind and cost. Observe both transitions even on a slow software renderer.
WATCH_DRAW = """
() => {
  const log = window.arrival = {};
  const observer = new MutationObserver(() => {
    let inHand = false, inFlight = false;
    for (const node of document.querySelectorAll('flt-semantics')) {
      const label = node.getAttribute('aria-label') || node.textContent || '';
      if (label.includes('抽牌 ×1')) inFlight = true;
      if (label.includes('银鸥战斗机，战斗机，')) inHand = true;
    }
    const now = performance.now();
    if (inFlight) log.flight ??= now;
    if (inHand) log.hand ??= now;
    if (inFlight && inHand) log.duplicate = true;
    if (log.flight && !inFlight) log.done ??= now;
    if (log.done && log.hand) observer.disconnect();
  });
  observer.observe(document, {subtree: true, childList: true, characterData: true,
                              attributes: true, attributeFilter: ['aria-label']});
}
"""


def lesson(tab, name, start):
    page = tab.page
    tab.home()
    tab.button('战术训练')
    tab.expect('已完成 0 / 28')
    chooser = find(page, name)
    for _ in range(10):
        box = chooser.bounding_box() if chooser.count() else None
        if box and 40 < box['y'] < 704:
            break
        page.mouse.move(640, 512)
        page.mouse.wheel(0, 500)
        page.wait_for_timeout(520)
    chooser.click(force=True)
    tab.expect(start)
    page.wait_for_timeout(1650)
    page.evaluate(WATCH)


def drag(page, source, target=None, overlap=False):
    x, y = center(page, source)
    point = center(page, target) if target else (420, 320)
    if overlap:
        page.wait_for_function(f"billboard.cards[{overlap - 1}]?.full", timeout=32000)
    page.mouse.move(x, y)
    page.mouse.down()
    if overlap:
        log = page.evaluate('window.billboard')
        assert log['inputs'][-1]['visible'], log
        assert not log['errors'], log
        assert log['cards'][overlap - 1]['moves'] > 1, log
    page.mouse.move(x, y - 48, steps=3)
    page.mouse.move(*point, steps=8)
    page.wait_for_timeout(150)
    page.mouse.up()


def orders(tab):
    page = tab.page
    lesson(tab, '港口扩建', '指挥点 3/3')
    drag(page, '沙漠油车队')
    tab.expect('指挥点 5/3')
    # The other card has settled into the middle of the hand.
    page.wait_for_timeout(200)
    page.evaluate(WATCH_DRAW)
    drag(page, '扩建码头', overlap=1)
    tab.expect('指挥点 3/4')
    page.wait_for_function('billboard.cards[1]?.full', timeout=32000)
    tab.capture('order')
    log = page.evaluate('window.billboard')
    assert len(log['cards']) == 2 and not log['errors'], log
    page.wait_for_function('arrival.hand && arrival.done', timeout=32000)
    arrival = page.evaluate('window.arrival')
    assert arrival['flight'] < arrival['done'] <= arrival['hand'], arrival
    assert not arrival.get('duplicate'), arrival
    tab.capture('draw-landed')
    print(tab.renderer, 'PASS: hand button appeared after draw', arrival, flush=True)
    assert not tab.errors, tab.errors
    print(tab.renderer, 'PASS: interrupted order, immediate second play, credits 3/3 → 5/3 → 3/4', log, flush=True)


def counter(tab):
    page = tab.page
    lesson(tab, '铁壁缺口', '指挥点 8/8')
    assert '频段干扰' not in page.locator('body').aria_snapshot()
    drag(page, '海上烟幕', '鳗式轻型坦克')
    tab.expect('指挥点 7/8')
    page.wait_for_function('billboard.cards[0]?.full', timeout=32000)
    tab.capture('before-counter')
    drag(page, '近海齐射', '玄武重型坦克', overlap=2)
    tab.expect('指挥点 5/8')
    page.wait_for_function('billboard.cards[2]?.full', timeout=32000)
    log = page.evaluate('window.billboard')
    assert len(log['cards']) == 3 and log['cards'][0].get('faded'), log
    assert not tab.errors and not log['errors'], (tab.errors, log)
    print(tab.renderer, 'PASS: hidden counter, full order, interrupted counter and new order', log, flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published', action='store_true')
    args = parser.parse_args()
    with start_browser(live=args.published) as (browser, _):
        for renderer in ('wasm', 'js'):
            for check in (orders, counter):
                tab = Tab(browser, renderer)
                try:
                    check(tab)
                except Exception:
                    print(tab.page.locator('body').aria_snapshot()[:2200], flush=True)
                    print(tab.page.evaluate('window.billboard'), flush=True)
                    print(tab.page.evaluate('window.arrival'), flush=True)
                    tab.capture('initiative-error')
                    raise
                finally:
                    tab.context.close()
