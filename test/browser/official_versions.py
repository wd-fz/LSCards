"""Join a real room after switching only the guest to an older official file.

Use the signed fixtures and tool/with_worker.sh locally. LSCARDS_PUBLISHED=1
selects the public deployment. Each player gets a fresh browser context.
"""
import os
import re

from custom_room import Player
from official_store import Fixture, choose, detail, local_index, open_shop, search
from support import start_browser


def receipt(player):
    index = local_index(player)
    assert index['mods'] == []
    return next(r for r in index['official']
                if index['activeOfficial'] == player.slug + '@' + r['version'])


def install(player, published):
    if published:
        player.slug, player.mod_title, player.deck_title = 'deepshawn', '中国与日本', '东京巡防'
    else:
        Fixture(player)
        player.slug, player.mod_title, player.deck_title = 'buoy', '夜航信标', '夜航编队'
    player.home()
    player.install(player.slug, player.mod_title, None, True, official=True)
    return receipt(player)


def rollback(guest, previous):
    open_shop(guest)
    guest.expect('已验签')
    search(guest, guest.mod_title)
    detail(guest, guest.mod_title)
    choose(guest, previous)
    guest.button('下载安装')
    guest.button('启用此版本')
    guest.expect(f'已启用 {guest.mod_title} v{previous}')
    guest.home()
    assert len(local_index(guest)['official']) == 2
    result = receipt(guest)
    assert result['version'] == previous
    return result


def play(host, guest):
    host.button('好友联机')
    host.button('创建房间')
    host.expect('将邀请码发给好友')
    code = re.search(r'[2-9A-HJ-NP-Z]{5}-[2-9A-HJ-NP-Z]{5}',
                     host.page.locator('body').aria_snapshot()).group()
    host.expect(host.deck_title)
    host.button('准备')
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
        if active.renderer not in played and active.play_custom(combined=active.slug == 'deepshawn'):
            played.add(active.renderer)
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
    print('PASS • different files, shared deck, both played,', seq + 1,
          'matching action hashes, reconnected and settled', flush=True)


if __name__ == '__main__':
    live = os.environ.get('LSCARDS_PUBLISHED') == '1'
    with start_browser(live=live) as (browser, _):
        a, b = Player(browser, 'wasm'), Player(browser, 'js')
        try:
            current = install(a, live)
            assert install(b, live)['sha256'] == current['sha256']
            older = rollback(b, '1.0.0')
            assert older['sha256'] != current['sha256']
            assert older['rulesHash'] == current['rulesHash']
            print('Wasm', current['version'], 'JS', older['version'], flush=True)
            play(a, b)
        finally:
            a.context.close()
            b.context.close()
