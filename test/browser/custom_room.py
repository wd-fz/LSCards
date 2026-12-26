"""Real Wasm host, JavaScript guest and UI-imported sample mod.

Run from the repository root with the same tools as tool/test_web_pair.py.
By default, use local workerd. LSCARDS_PUBLISHED=1 uses both deployed domains.
"""
import os
import re

from support import ROOT, Tab, start_browser

SAMPLE = ROOT / 'docs/examples/cape-defense.kpack'
DECK = SAMPLE.with_suffix('.txt').read_text().strip()


class Player(Tab):
    def install(self):
        self.button('模组工坊')
        self.page.once('filechooser', lambda dialog: dialog.set_files(SAMPLE))
        self.button('导入模组')
        self.expect('海角防线')
        self.button('导入副本')
        self.expect('晨光港')
        self.button('启用')
        self.expect('停用')
        self.home()
        self.expect('海角防线')
        self.button('卡组构筑')
        self.button('导入卡组')
        self.type_text(DECK)
        self.button('确认')
        self.expect('盟国 12 / 12')
        self.button('完成')
        self.page.wait_for_timeout(700)
        self.home()
        print(self.renderer, 'sample mod and allied deck loaded', flush=True)


def exercise(browser):
    a, b = Player(browser, 'wasm'), Player(browser, 'js')
    try:
        a.home()
        a.install()
        a.button('好友联机')
        a.button('创建房间')
        a.expect('将邀请码发给好友')
        code = re.search(r'[2-9A-HJ-NP-Z]{5}-[2-9A-HJ-NP-Z]{5}',
                         a.page.locator('body').aria_snapshot()).group()
        a.expect('海崖驰援')
        a.button('准备')
        b.home()
        b.join(code)
        b.expect('卡包规则不同')
        assert b.errors == ['pack'] and not a.errors
        b.errors.clear()
        print('mismatched pack rejected before seating', flush=True)
        b.home()
        b.install()
        b.join(code)
        b.expect('海崖驰援')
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
        active.page.wait_for_timeout(1500)
        active.expect('结束回合')
        active.page.bring_to_front()
        active.capture('sample-board')
        active.button('结束回合')
        position('commit', 3)
        # Replace the host's entire browser document and verify the same seat.
        a.home()
        a.button('好友联机')
        a.button('重连')
        resumed = a.event('live', 3)
        assert resumed[2:] == b.event('commit', 3)[2:]
        a.page.wait_for_timeout(1400)
        a.button('对局菜单')
        a.button('认输')
        a.button('确认')
        position('commit', 4)
        a.expect('战败')
        b.expect('胜利')
        assert not a.errors and not b.errors
        b.page.bring_to_front()
        b.capture('sample-win')
        b.button('返回联机大厅')
        b.button('联机战绩')
        b.page.get_by_text('1 胜    0 负', exact=True).first.wait_for()
        b.capture('sample-history')
        print('PASS • Wasm host, JS guest, mod, main and ally deck, reload and result', flush=True)
    finally:
        a.context.close()
        b.context.close()


if __name__ == '__main__':
    with start_browser(live=os.environ.get('LSCARDS_PUBLISHED') == '1') as (browser, _):
        exercise(browser)
