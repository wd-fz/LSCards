"""Real Wasm host, JavaScript guest and UI-imported sample mod.

Run from the repository root with the same tools as tool/test_web_pair.py.
By default, use local workerd. LSCARDS_PUBLISHED=1 uses both deployed domains.
Add --buoy to import the custom rules demo and play one of its cards per seat.
"""
import argparse
import os
import re

from support import ROOT, Tab, start_browser
from supply import drag


class Player(Tab):
    def install(self, program):
        sample = ROOT / 'docs/examples' / ('buoy.kpack' if program else 'cape-defense.kpack')
        deck = sample.with_suffix('.txt').read_text().strip()
        name = '夜航信标' if program else '海角防线'
        self.button('模组工坊')
        self.page.once('filechooser', lambda dialog: dialog.set_files(sample))
        self.button('导入模组')
        self.expect(name)
        self.button('导入副本')
        self.expect('灯船站' if program else '晨光港')
        self.button('启用')
        self.expect('停用')
        self.home()
        self.expect(name)
        self.button('卡组构筑')
        self.button('导入卡组')
        self.type_text(deck)
        self.button('确认')
        self.expect('39 / 39' if program else '盟国 12 / 12')
        self.button('完成')
        self.page.wait_for_timeout(700)
        self.home()
        print(self.renderer, name, 'sample mod and deck loaded', flush=True)

    def play_custom(self):
        # The opening deck is shuffled by the actual room. Prefer a triggered
        # order or a card with counters. Each entry is a real accessible hand
        # control. Always land a unit on the host/guest's own support line.
        page = self.page
        for name in ('领航炮手', '夜间接应', '潮汐观测站', '破浪巡兵', '近岸观察员',
                     '岸线巡逻车', '校射炮组', '交接航图', '布标员'):
            label = name + '.*费.*可打出'
            if not page.get_by_role('button', name=re.compile('^' + label)).count():
                continue
            target = None
            if name not in ('夜间接应', '交接航图'):
                hqs = page.get_by_role('button', name=re.compile('^灯船站')).all()
                boxes = [button.bounding_box() for button in hqs]
                hq = max((b for b in boxes if b), key=lambda b: b['y'])
                target = (hq['x'] - 55, hq['y'] + hq['height'] / 2)
            drag(page, label, target)
            print(self.renderer, 'played', name, flush=True)
            return True
        return False


def exercise(browser, program=False):
    name = '夜航编队' if program else '海崖驰援'
    a, b = Player(browser, 'wasm'), Player(browser, 'js')
    try:
        a.home()
        a.install(program)
        a.button('好友联机')
        a.button('创建房间')
        a.expect('将邀请码发给好友')
        code = re.search(r'[2-9A-HJ-NP-Z]{5}-[2-9A-HJ-NP-Z]{5}',
                         a.page.locator('body').aria_snapshot()).group()
        a.expect(name)
        a.button('准备')
        b.home()
        b.join(code)
        b.expect('卡包规则不同')
        assert b.errors == ['pack'] and not a.errors
        b.errors.clear()
        print('mismatched pack rejected before seating', flush=True)
        b.home()
        b.install(program)
        b.join(code)
        b.expect(name)
        b.button('准备')
        b.expect('等待房主开始对战')
        a.button('进入战场')

        def position(kind, sequence):
            head = a.event(kind, sequence)
            assert head == b.event(kind, sequence) and head[2]
            return a if head[3] == 'a' else b

        first = position('live', 0)
        second = b if first is a else a
        # Confirm in reverse play order. The second seat can select at once
        # and cannot advance the state or force the first seat to click twice.
        second.button('保留全部')
        second.expect('起手已确认')
        first.expect('保留全部')
        assert not any(e[0] == 'commit' for e in first.events + second.events)
        first.button('保留全部')
        position('commit', 1)
        active = position('commit', 2)
        assert active is first
        seq = 2
        played = set()
        for _ in range(12 if program else 1):
            active.page.bring_to_front()
            active.page.wait_for_timeout(1500)
            active.expect('结束回合')
            if program and active.renderer not in played and active.play_custom():
                seq += 1
                assert position('commit', seq) is active
                active.page.wait_for_timeout(1200)
                played.add(active.renderer)
            active.capture('sample-board')
            active.button('结束回合')
            seq += 1
            active = position('commit', seq)
            if len(played) == 2:
                break
        if program:
            assert len(played) == 2
        # Replace the host's entire browser document and verify the same seat.
        a.home()
        a.button('好友联机')
        a.button('重连')
        resumed = a.event('live', seq)
        assert resumed[2:] == b.event('commit', seq)[2:]
        a.page.wait_for_timeout(1400)
        a.button('对局菜单')
        a.button('认输')
        a.button('确认')
        position('commit', seq + 1)
        a.expect('战败')
        b.expect('胜利')
        assert not a.errors and not b.errors
        b.page.bring_to_front()
        b.capture('sample-win')
        b.button('返回联机大厅')
        b.button('联机战绩')
        b.page.get_by_text('1 胜    0 负', exact=True).first.wait_for()
        b.capture('sample-history')
        print('PASS • Wasm host, JS guest,', name, 'reload and result', flush=True)
    finally:
        a.context.close()
        b.context.close()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--buoy', action='store_true', help='Play both seats with the rule-editor sample')
    args = parser.parse_args()
    with start_browser(live=os.environ.get('LSCARDS_PUBLISHED') == '1') as (browser, _):
        exercise(browser, program=args.buoy)
