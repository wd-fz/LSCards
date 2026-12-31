"""Real Wasm host, JavaScript guest and UI-imported sample mod.

Run from the repository root with the same tools as tool/test_web_pair.py.
By default, use local workerd. LSCARDS_PUBLISHED=1 uses both deployed domains.
Add --buoy for the rules demo, --relay for scripts, shared keywords and HQ defeat.
Add --official to either example to use the store on both devices.
Add --multi to load the other sample in reverse order on the two peers.
"""
import argparse
import json
import os
import re

from support import ARCHIVES, ROOT, Tab, start_browser
from official_store import Fixture, install_latest
from supply import drag


# Observe the labels that actually reached the accessibility tree. This
# works across both canvas renderers even when a short animation completes
# while Playwright is still dragging or waiting for a network acknowledgement.
IMPACT = """
new MutationObserver(() => {
  const labels = document.querySelectorAll('flt-semantics');
  for (const node of labels) {
    const label = node.getAttribute('aria-label') || node.innerText || '';
    if (!label || label.length > 150) continue;
    if (label.includes('最后一击')) window.finalFrames.impact ??= performance.now();
    if (/^(胜利|战败)$/.test(label.trim())) window.finalFrames.result ??= performance.now();
  }
}).observe(document, {subtree:true, childList:true, attributes:true, characterData:true});
window.finalFrames = {};
"""


class Player(Tab):
    def __init__(self, browser, renderer):
        super().__init__(browser, renderer)
        self.winner = None

    def observe(self, frame):
        super().observe(frame)
        if frame != 'pong':
            msg = json.loads(frame)
            if msg['t'] == 'commit':
                self.winner = msg['after'].get('winner')

    def enable(self, sample, name, hq, *, official=False):
        if official:
            install_latest(self, name)
        else:
            path = ARCHIVES / 'docs/examples' / (sample + '.kpack')
            self.button('模组工坊')
            self.page.once('filechooser', lambda dialog: dialog.set_files(path))
            self.button('导入模组')
            self.expect(name)
            self.button('导入副本')
            self.expect(hq)
            self.button('启用')
            self.expect('停用')
        self.home()
        self.expect(name)

    def install(self, sample, name, hq, custom, *, official=False, multi=False):
        folder = 'test/fixtures/official' if sample == 'deepshawn' else 'docs/examples'
        deck = (ROOT / folder / (sample + '.txt')).read_text().strip()
        projects = [(sample, name, hq, official)]
        if multi:
            extra = (('buoy', '夜航信标', '灯船站') if sample == 'relay'
                     else ('relay', '信号群岛', '主灯塔'))
            projects.append((*extra, False))
            if self.renderer == 'js':
                projects.reverse()
        for slug, title, base, signed in projects:
            self.enable(slug, title, base, official=signed)
        for _, title, _, _ in projects:
            self.expect(title)
        self.button('卡组构筑')
        self.button('导入卡组')
        self.type_text(deck)
        self.button('确认')
        self.expect('39 / 39' if custom else '盟国 12 / 12')
        self.button('完成')
        self.page.wait_for_timeout(700)
        self.home()
        print(self.renderer, name, 'sample mod and deck loaded', flush=True)

    def play_custom(self, relay=False, *, combined=False):
        # The opening deck is shuffled by the actual room. Prefer a triggered
        # order or a card with counters. Each entry is a real accessible hand
        # control. Always land a unit on the host/guest's own support line.
        page = self.page
        choices = (('群岛中继站', '流星通信车', '海风巡察机', '灯船守备队', '护航装甲车',
                    '潮线报务员', '引水小队', '雾笛哨兵', '联络灯火') if relay else
                   ('领航炮手', '夜间接应', '潮汐观测站', '破浪巡兵', '近岸观察员',
                    '岸线巡逻车', '校射炮组', '交接航图', '布标员'))
        hq_label = '主灯塔' if relay else '灯船站'
        if combined:
            choices = ('竹林斥候', '铁路工兵', '山岳支队', '海岸步兵', '九四式轻装甲车',
                       '九五式轻战车', '九二式步兵炮', '九七式战斗机', '一式隼', '九九式舰爆')
            hq_label = '东京'
        for name in choices:
            label = name + '.*费.*可打出'
            if not page.get_by_role('button', name=re.compile('^' + label)).count():
                continue
            target = None
            if name not in ('夜间接应', '交接航图', '联络灯火'):
                hqs = page.get_by_role('button', name=re.compile('^' + hq_label)).all()
                boxes = [button.bounding_box() for button in hqs]
                hq = max((b for b in boxes if b), key=lambda b: b['y'])
                target = (hq['x'] - 55, hq['y'] + hq['height'] / 2)
            drag(page, label, target)
            print(self.renderer, 'played', name, flush=True)
            return True
        return False


def exercise(browser, program=False, relay=False, official=False, multi=False):
    if relay:
        sample = ('relay', '信号群岛', '主灯塔', True)
        name = '灯塔接力'
    elif program:
        sample = ('buoy', '夜航信标', '灯船站', True)
        name = '夜航编队'
    else:
        sample = ('cape-defense', '海角防线', '晨光港', False)
        name = '海崖驰援'
    a, b = Player(browser, 'wasm'), Player(browser, 'js')
    try:
        if relay:
            for player in (a, b):
                player.page.add_init_script(IMPACT)
        if official and os.environ.get('LSCARDS_PUBLISHED') != '1':
            for player in (a, b):
                Fixture(player)
        a.home()
        a.install(*sample, official=official, multi=multi)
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
        b.install(*sample, official=official, multi=multi)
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
        def reconnect():
            # Drop the entire document and verify the seat and revision.
            a.home()
            a.button('好友联机')
            a.button('重连')
            resumed = a.event('live', seq)
            assert resumed[2:] == b.event('commit', seq)[2:]
            a.page.wait_for_timeout(1400)

        played = set()
        for turn in range(26 if relay else 12 if program else 1):
            if turn == 2 and relay:
                reconnect()
            active.page.bring_to_front()
            active.page.wait_for_timeout(1500)
            active.expect('结束回合')
            attempt = relay or (program and active.renderer not in played)
            if attempt and active.play_custom(relay):
                seq += 1
                assert position('commit', seq) is active
                played.add(active.renderer)
                if a.winner:
                    break
                active.page.wait_for_timeout(1200)
            if not relay or turn == 4:
                active.capture('sample-board')
            active.button('结束回合')
            seq += 1
            active = position('commit', seq)
            if a.winner or (not relay and len(played) == 2):
                break
        if program or relay:
            assert len(played) == 2
        if not relay:
            reconnect()
            a.button('对局菜单')
            a.button('认输')
            a.button('确认')
            position('commit', seq + 1)
            assert a.winner == 'b'
        assert a.winner and a.winner == b.winner
        won, lost = (a, b) if a.winner == 'a' else (b, a)
        lost.expect('战败')
        won.expect('胜利')
        assert not a.errors and not b.errors
        if relay:
            for seat in (a, b):
                times = seat.page.evaluate('() => window.finalFrames')
                assert 'impact' in times and 'result' in times, (seat.renderer, times)
                assert times['result'] - times['impact'] >= 350, (seat.renderer, times)
                print(seat.renderer, 'final impact before result',
                      round(times['result'] - times['impact']), 'ms', flush=True)
        won.page.bring_to_front()
        won.capture('sample-win')
        won.button('返回联机大厅')
        won.button('联机战绩')
        won.page.get_by_text('1 胜    0 负', exact=True).first.wait_for()
        won.capture('sample-history')
        print('PASS • Wasm host, JS guest,', name, 'reload and result', flush=True)
    except Exception:
        for player in (a, b):
            player.capture('sample-error')
        raise
    finally:
        a.context.close()
        b.context.close()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    demo = parser.add_mutually_exclusive_group()
    demo.add_argument('--relay', action='store_true', help='Script a lethal HQ hit and verify both animations')
    demo.add_argument('--buoy', action='store_true', help='Play both seats with the rule-editor sample')
    parser.add_argument('--official', action='store_true', help='Install both seats through the signed catalog')
    parser.add_argument('--multi', action='store_true', help='Also enable the other sample, in opposite order')
    args = parser.parse_args()
    if args.official and not (args.relay or args.buoy):
        parser.error('--official requires --relay or --buoy')
    with start_browser(live=os.environ.get('LSCARDS_PUBLISHED') == '1') as (browser, _):
        exercise(browser, program=args.buoy, relay=args.relay, official=args.official,
                 multi=args.multi)
