"""Filter a starter deck, then use two different sweeps in an actual replay."""
import argparse

from conversion import center, find
from support import ROOT, Tab, start_browser


def filters(tab):
    page = tab.page
    tab.home()
    for title in ('卡组构筑', '复制预组', '.*钢铁壁垒', '词条'):
        find(page, title).click(force=True)
        page.wait_for_timeout(700)
    tab.expect('同时满足选中条件')
    for label in '奋战 收缴 守护 烟幕 闪击 山地 隐蔽 伏击 老兵 冲击 动员 流亡 协力 群解'.split():
        assert page.get_by_role('checkbox', name=label, exact=True).count() == 1, label
    for label in ('收缴', '群解'):
        page.get_by_role('checkbox', name=label, exact=True).click(force=True)
        page.wait_for_timeout(400)
    tab.capture('keywords')
    tab.button('1 张')
    tab.expect('战场拆解')
    tab.capture('filtered')
    tab.button('词条 2')
    tab.button('清空')
    page.get_by_role('checkbox', name='流亡', exact=True).click(force=True)
    for _ in range(2):
        # Flutter includes the hover tooltip in the accessible name.
        find(page, r'重甲 \+').click(force=True)
        page.mouse.move(60, 40)
        page.wait_for_timeout(500)
    tab.button('1 张')
    tab.expect('远征工兵')
    tab.capture('exile-armor')
    print(tab.renderer, 'both combined filters passed', flush=True)


def sweep(tab, step):
    page = tab.page
    tab.home()

    def tap(label):
        find(page, label).click(force=True)
        page.wait_for_timeout(820)

    tap('战斗记录')
    tap('导入回放')
    tab.type_text((ROOT / 'docs/replays/v1.8.0.txt').read_text().strip())
    tap('确认')
    tab.expect('/ 94')
    turn = 24 if step == 77 else 26
    tap(f'第 {turn} 回合 · {step}')
    tab.expect(f'{step} / 94')
    tap('接手此步')
    tap('接手乙方')
    order = '断层爆破' if step == 77 else '战场拆解'
    tab.expect(order)
    tab.capture(f'before-{step}')
    a, b = center(page, order)
    page.mouse.move(a, b)
    page.mouse.down()
    try:
        page.mouse.move(a, b - 35, steps=5)
        page.wait_for_timeout(230)
        page.mouse.move(420, 320, steps=10)
        page.wait_for_timeout(280)
    finally:
        page.mouse.up()
    page.wait_for_timeout(3200)
    tab.capture(f'after-{step}')
    if step == 77:
        assert find(page, '高岭先行队.*攻 4 防 5').count() == 1
        for name in ('雪岭巡照机', '松林电讯队', '栅栏警戒队'):
            assert not find(page, name + '.*攻 2 防 3').count(), name
        assert find(page, '松针山庄.*18').count()
    else:
        assert find(page, '雪野纵队.*攻 5 防 3').count() == 1
        assert find(page, '松针山庄.*13').count()
        for name, cost in [('独行猎手', 3), ('雪线滑雪队', 2)]:
            assert find(page, f'{name}.*{cost} 费').count() == 1, name
    assert find(page, '赤石要塞.*12').count()
    print(tab.renderer, step + 1, order, 'passed', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published', action='store_true')
    with start_browser(live=parser.parse_args().published) as (browser, _):
        for renderer in ('wasm', 'js'):
            for step in (None, 85, 77):
                tab = Tab(browser, renderer)
                try:
                    tab.page.set_default_timeout(12000)
                    if step:
                        sweep(tab, step)
                    else:
                        filters(tab)
                    assert not tab.errors, tab.errors
                except Exception:
                    tab.capture('error')
                    raise
                finally:
                    tab.context.close()
