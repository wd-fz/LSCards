"""Test both conversion lessons and a mid-battle reinforcement in each renderer."""
import argparse
import re

from battle_audio import PROBE
from support import ROOT, Tab, start_browser


def find(page, label):
    return page.get_by_role('button', name=re.compile('^' + label)).first


def center(page, label):
    box = find(page, label).bounding_box(timeout=8000)
    assert box, label
    return box['x'] + box['width'] / 2, box['y'] + box['height'] / 2


def lessons(tab):
    page = tab.page
    page.add_init_script(PROBE)
    tab.home()

    def reset_audio():
        tab.wait(lambda: page.evaluate('battleMix.ready'), 'Web Audio meter')
        page.evaluate('() => {battleMix.peak = 0; battleMix.buffers = 0;}')

    def check_audio(zone):
        tab.wait(lambda: page.evaluate('battleMix.peak > .001 && battleMix.buffers > 3'),
                 zone + ' conversion sound')
        print(tab.renderer, zone, page.evaluate('battleMix'), flush=True)

    def drag(source, target=None, *, deploy=False):
        page.mouse.move(*center(page, source))
        page.mouse.down()
        try:
            page.mouse.move(465, 416, steps=8)
            page.wait_for_timeout(300)
            if deploy:
                # Pick the gap to the left of our HQ in the 1280x800 viewport.
                x, y = center(page, '长桥水关')
                destination = (x - 126, y)
            else:
                destination = center(page, target) if target else (420, 320)
            page.mouse.move(*destination, steps=9)
            page.wait_for_timeout(200)
        finally:
            page.mouse.up()
        page.wait_for_timeout(940)

    find(page, '战术训练').click(force=True)
    tab.expect('已完成 0 / 28')
    page.wait_for_timeout(550)
    for _ in range(7):
        if find(page, '撕开空网').count():
            box = find(page, '撕开空网').bounding_box()
            if box and 40 < box['y'] < 682:
                break
        page.mouse.move(640, 512)
        page.mouse.wheel(0, 510)
        page.wait_for_timeout(700)
    find(page, '撕开空网').click(force=True, timeout=5000)
    tab.expect('封锁山口')
    page.wait_for_timeout(800)
    reset_audio()
    drag('封锁山口', '银鸥战斗机')
    check_audio('unit')
    # Exclude the hover preview from the count.
    units = page.get_by_role('button', name=re.compile('^散兵，步兵，支援线'))
    tab.wait(lambda: units.count() == 2, 'two converted units')
    tab.capture('cloudbreak')
    drag('岩隼轰炸机', '潮汐港')
    tab.expect('训练完成')
    print(tab.renderer, 'cloudbreak passed', flush=True)

    tab.button('下一关')
    tab.expect('以物易物')
    drag('以物易物')
    # The chooser numbers remaining targets, excluding the played order.
    # Keep checking both positions so the other fighter stays in the hand.
    machine_gun = '1 · 船闸机枪队'
    fighter = '2 · 银鸥战斗机'
    tab.expect(machine_gun)
    tab.expect(fighter)
    tab.capture('hand-choice')
    tab.button('取消')
    tab.expect('以物易物')
    drag('以物易物')
    tab.expect(machine_gun)
    tab.expect(fighter)
    reset_audio()
    find(page, machine_gun).click(force=True, timeout=6000)
    page.wait_for_timeout(1200)
    tab.expect('应急物资')
    check_audio('hand')
    drag('应急物资')
    for _ in range(2):
        drag('银鸥战斗机.*2 费', deploy=True)
    for _ in range(2):
        drag('银鸥战斗机.*可以行动', '赤石要塞')
    tab.expect('训练完成')
    tab.capture('barter')
    assert not tab.errors, tab.errors
    print(tab.renderer, 'barter passed', flush=True)


def reinforce(tab):
    """Rejoin the held line and attack with the replacement in the same turn."""
    page = tab.page
    tab.home()

    def tap(label):
        find(page, label).click(force=True)
        page.wait_for_timeout(900)

    tap('战斗记录')
    tap('导入回放')
    tab.type_text((ROOT / 'docs/replays/v1.7.1.txt').read_text().strip())
    tap('确认')
    tab.expect('/ 117')
    tap('第 23 回合 · 92')
    tab.expect('92 / 117')
    tap('下一步')
    tab.expect('93 / 117')
    tap('接手此步')
    tap('接手甲方')
    x, y = center(page, '灯火暗哨.*前线')
    a, b = center(page, '随军铆工.*支援线')
    tab.capture('reinforcement')
    page.mouse.move(a, b)
    page.mouse.down()
    page.mouse.move(a, b - 35, steps=5)
    page.mouse.move(x - 130, y, steps=10)
    page.mouse.up()

    # Start the next drag as soon as the replacement appears.
    tank = '铆钉中型坦克.*前线第 1 位.*攻 4 防 5.*重甲.*可以行动'
    page.mouse.move(*center(page, tank))
    page.mouse.down()
    page.mouse.move(*center(page, '潮汐港.*15'), steps=7)
    page.mouse.up()
    tab.wait(lambda: find(page, '潮汐港.*11').count() == 1, 'four damage to HQ')
    tab.expect('铆钉中型坦克，坦克，前线第 1 位，攻 4 防 5，重甲，本回合已行动')
    tab.expect('灯火暗哨，步兵，前线第 2 位')
    tab.capture('reinforcement-attack')
    assert not tab.errors, tab.errors
    print(tab.renderer, 'reinforcement and attack passed', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published', action='store_true')
    with start_browser(live=parser.parse_args().published) as (browser, _):
        for renderer in ('wasm', 'js'):
            for check in (lessons, reinforce):
                tab = Tab(browser, renderer)
                try:
                    check(tab)
                finally:
                    tab.context.close()
