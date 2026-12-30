"""Check official deck slots and play real cross-renderer rooms.

Local fixtures exercise a cosmetic rollback with tool/with_worker.sh.
LSCARDS_PUBLISHED=1 also checks the Japanese rules update on the live sites.
Each match uses two new browser contexts.
"""
import base64
import json
import os
import re
import zlib

from custom_room import Player
from official_store import Fixture, choose, detail, local_index, open_shop, search
from supply import drag
from support import ROOT, start_browser


# Only 1.1.0 units without a deployment target. Every hand can be played
# after at most three turns without relying on a particular room seed.
NEW_UNITS = {
    'rifle38': 4, 'mg99': 3, 'kokoda': 3, 'bicycle': 4, 'train': 4,
    'spotter': 3, 'airfield': 3, 'teKe': 4, 'kaMi': 3, 'regiment41': 4, 'ruFe': 4,
}


def new_deck(name):
    cards = ['japan.' + k for k, n in NEW_UNITS.items() for _ in range(n)]
    assert len(cards) == 39
    payload = json.dumps({'cards': cards, 'name': name, 'faction': 'japan'},
                         ensure_ascii=False, sort_keys=True, separators=(',', ':')).encode()
    return 'LSD1.' + base64.urlsafe_b64encode(zlib.compress(payload, 9)).decode().rstrip('=')


def deploy_new(player):
    p = player.page
    label = r'.*费.*可打出'
    if not p.get_by_role('button', name=re.compile(label)).count():
        return False
    hqs = p.get_by_role('button', name=re.compile('^东京')).all()
    boxes = [button.bounding_box() for button in hqs]
    hq = max((b for b in boxes if b), key=lambda b: b['y'])
    drag(p, label, (hq['x'] - 55, hq['y'] + hq['height'] / 2))
    return True


def receipt(player):
    index = local_index(player)
    assert index['mods'] == []
    return next(r for r in index['official']
                if index['activeOfficial'] == player.slug + '@' + r['version'])


def switch(player, version, *, download):
    open_shop(player)
    player.expect('已验签')
    search(player, player.mod_title)
    detail(player, player.mod_title)
    choose(player, version)
    if download:
        player.button('下载安装')
    player.button('启用此版本')
    player.expect(f'已启用 {player.mod_title} v{version}')
    player.home()
    result = receipt(player)
    assert result['version'] == version
    return result


def install(player, version, *, new_cards=False):
    player.home()
    if not version:
        Fixture(player)
        player.slug, player.mod_title, player.deck_title = 'buoy', '夜航信标', '夜航编队'
        player.install(player.slug, player.mod_title, None, True, official=True)
        return receipt(player)
    player.slug, player.mod_title = 'deepshawn', '中国与日本'
    player.deck_title = '东京增援' if new_cards else '东京巡防'
    result = switch(player, version, download=True)
    code = (new_deck(player.deck_title) if new_cards else
            (ROOT / 'test/fixtures/official/deepshawn.txt').read_text().strip())
    player.expect(player.mod_title)
    player.button('卡组构筑')
    player.button('导入卡组')
    player.type_text(code)
    player.button('确认')
    player.expect('39 / 39')
    player.button('完成')
    player.home()
    return result


def play(host, guest, *, restore=None):
    host.button('好友联机')
    host.button('创建房间')
    host.expect('将邀请码发给好友')
    code = re.search(r'[2-9A-HJ-NP-Z]{5}-[2-9A-HJ-NP-Z]{5}',
                     host.page.locator('body').aria_snapshot()).group()
    host.expect(host.deck_title)
    host.button('准备')
    guest.join(code)
    if restore:
        guest.expect('卡包规则不同')
        assert guest.errors == ['pack'] and not host.errors
        guest.errors.clear()
        guest.home()
        new = switch(guest, restore['version'], download=False)
        assert new['sha256'] == restore['sha256']
        assert len(local_index(guest)['official']) == 2
        print('PASS • wrong rules refused, switched back without reimport', flush=True)
        guest.join(code)
    # The deck imported before rollback must be available without reimport.
    guest.expect(guest.deck_title)
    guest.button('准备')
    guest.expect('等待房主开始对战')
    host.button('进入战场')

    def position(kind, seq):
        head = host.event(kind, seq)
        assert head == guest.event(kind, seq) and head[2]
        return host if head[3] == 'a' else guest

    position('live', 0)
    host.button('保留全部')
    guest.button('保留全部')
    position('commit', 1)
    active = position('commit', 2)
    played = set()
    for seq in range(3, 21):
        active.page.bring_to_front()
        active.expect('结束回合')
        active.page.wait_for_timeout(1500)
        can_play = active.renderer not in played
        if can_play and (deploy_new(active) if restore else
                         active.play_custom(combined=active.slug == 'deepshawn')):
            played.add(active.renderer)
            print(active.renderer, active.deck_title, 'deployed', flush=True)
        else:
            active.button('结束回合')
        active = position('commit', seq)
        if len(played) == 2:
            break
    assert played == {'wasm', 'js'}
    guest.home()
    guest.button('好友联机')
    guest.button('重连')
    assert guest.event('live', seq)[2:] == host.event('commit', seq)[2:]
    guest.button('对局菜单')
    guest.button('认输')
    guest.button('确认')
    position('commit', seq + 1)
    host.expect('胜利')
    guest.expect('战败')
    assert host.winner == guest.winner == 'a'
    assert not host.errors and not guest.errors
    print('PASS • both played,', seq + 1,
          'matching action hashes, reconnected and settled', flush=True)


def check(browser, version):
    a, b = Player(browser, 'wasm'), Player(browser, 'js')
    updated = version == '1.1.0'
    try:
        current = install(a, version, new_cards=updated)
        peer = install(b, version, new_cards=updated)
        assert peer['sha256'] == current['sha256']
        assert peer['rulesHash'] == current['rulesHash']
        older = switch(b, '1.0.0', download=True)
        assert len(local_index(b)['official']) == 2
        assert older['sha256'] != current['sha256']
        if updated:
            assert older['rulesHash'] != current['rulesHash']
            assert current['collectible'] == 260 and older['collectible'] == 177
            b.button('卡组构筑')
            b.expect('复制预组')
            assert b.deck_title not in b.page.locator('body').aria_snapshot()
            b.home()
        else:
            assert older['rulesHash'] == current['rulesHash']
        print('Wasm', current['version'], 'JS', older['version'], flush=True)
        play(a, b, restore=current if updated else None)
    finally:
        a.context.close()
        b.context.close()


if __name__ == '__main__':
    live = os.environ.get('LSCARDS_PUBLISHED') == '1'
    with start_browser(live=live) as (browser, _):
        if live:
            check(browser, '1.1.0')
            check(browser, '1.0.1')
        else:
            check(browser, None)
