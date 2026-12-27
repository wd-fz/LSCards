"""Use real drags and the 1.9 replay to check resource limits and secret counters."""
import argparse

from conversion import center, find
from support import ROOT, Tab, start_browser


def drag(page, label, target=None):
    x, y = center(page, label)
    page.mouse.move(x, y)
    page.mouse.down()
    try:
        page.mouse.move(x, y - 40, steps=5)
        page.wait_for_timeout(200)
        page.mouse.move(*(target or (420, 320)), steps=12)
        page.wait_for_timeout(240)
    finally:
        page.mouse.up()
    page.wait_for_timeout(750)


def dock(tab):
    page = tab.page
    tab.home()
    find(page, '战术训练').click(force=True)
    tab.expect('已完成 0 / 31')
    page.wait_for_timeout(500)
    lesson = find(page, '港口扩建')
    for _ in range(9):
        box = lesson.bounding_box() if lesson.count() else None
        if box and 40 < box['y'] < 704:
            break
        page.mouse.move(640, 512)
        page.mouse.wheel(0, 560)
        page.wait_for_timeout(650)
    lesson.click(force=True)
    tab.expect('指挥点 3/3')
    drag(page, '沙漠油车队')
    tab.expect('指挥点 5/3')
    tab.capture('overflow')
    drag(page, '扩建码头')
    tab.expect('指挥点 3/4')
    tab.capture('filled')
    x, y = center(page, '潮汐港')
    drag(page, '银鸥战斗机.*2 费', (x - 126, y))
    drag(page, '银鸥战斗机.*可以行动', center(page, '赤石要塞'))
    tab.expect('训练完成')
    tab.capture('dock')
    print(tab.renderer, 'dock 3/3 -> 5/3 -> 3/4 and victory passed', flush=True)


def counters(tab):
    page = tab.page
    tab.home()

    def tap(label):
        find(page, label).click(force=True)
        page.wait_for_timeout(820)

    tap('战斗记录')
    tap('导入回放')
    tab.type_text((ROOT / 'docs/replays/v1.9.0.txt').read_text().strip())
    tap('确认')
    tab.expect('/ 116')
    armed = '雪夜断轨，已激活的反制'
    tap('第 26 回合 · 87')
    tab.expect('87 / 116')
    tab.expect(armed)
    tab.expect('指挥点 14/14')
    tap('切换视角')
    tab.expect('指挥点 11/12')
    assert armed not in page.locator('body').aria_snapshot()
    tab.capture('opponent')
    tap('切换视角')
    tap('第 27 回合 · 95')
    tab.expect('95 / 116')
    tab.expect('雪夜断轨，反制')
    assert armed not in page.locator('body').aria_snapshot()
    tab.capture('expired')
    tap('第 25 回合 · 84')
    tap('下一步')
    tab.expect('85 / 116')
    tap('接手此步')
    tap('接手甲方')
    tab.expect('指挥点 11/12')
    drag(page, '雪夜断轨.*3 费')
    tab.expect(armed)
    tab.expect('指挥点 8/12')
    page.mouse.click(*center(page, armed))
    tab.expect('收起')
    page.keyboard.press('Enter')
    page.wait_for_timeout(550)
    tab.capture('locked')
    assert '撤回反制' not in page.locator('body').aria_snapshot()
    if find(page, '收起').count():
        tap('收起')
    tab.expect(armed)
    tab.expect('指挥点 8/12')
    print(tab.renderer, 'hidden payment, 14 slots, expiry and locked counter passed', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published', action='store_true')
    with start_browser(live=parser.parse_args().published) as (browser, _):
        for renderer in ('wasm', 'js'):
            for check in (dock, counters):
                tab = Tab(browser, renderer)
                try:
                    tab.page.set_default_timeout(14000)
                    check(tab)
                    assert not tab.errors, tab.errors
                except Exception:
                    tab.capture('error')
                    raise
                finally:
                    tab.context.close()
