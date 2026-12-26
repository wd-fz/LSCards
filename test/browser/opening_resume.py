"""Test a page reload while a second-seat mulligan is locked but uncommitted.

Use local workerd by default. Set LSCARDS_PUBLISHED=1 for the deployed clients.
Only log outcomes, never the room code, seat credentials or opening hands.
"""
import json
import os
import re

from support import Tab, start_browser


def exercise(browser):
    host, guest = Tab(browser, 'wasm'), Tab(browser, 'js')
    players = (host, guest)
    try:
        host.home()
        host.button('好友联机')
        host.button('创建房间')
        host.expect('将邀请码发给好友')
        code = re.search(r'[2-9A-HJ-NP-Z]{5}-[2-9A-HJ-NP-Z]{5}',
                         host.page.locator('body').aria_snapshot()).group()
        host.button('准备')
        guest.home()
        guest.join(code)
        guest.button('准备')
        guest.expect('等待房主开始对战')
        host.button('进入战场')
        head = host.event('live', 0)
        assert head == guest.event('live', 0)
        first, second = players if head[3] == 'a' else players[::-1]
        for tab in players:
            tab.expect('保留全部')
        second.button('换掉')
        second.button('更换 1 张')
        second.expect('起手已确认')
        first.expect('保留全部')
        assert all(not any(e[0] == 'commit' for e in tab.events) for tab in players)
        print('Both seats could select immediately. Second seat confirmed first.', flush=True)

        # Destroy the second client's entire JS or Wasm process. Its queued
        # selection must survive without an extra click or changing the hash.
        commits = []

        def record(frame):
            if frame == 'pong':
                return
            message = json.loads(frame)
            if message.get('t') == 'commit':
                move = message['envelope']
                commits.append((move['playerId'], move['action'].get('indices')))

        second.page.on('websocket', lambda ws: ws.on('framereceived', record))
        second.events.clear()
        second.home()
        second.button('好友联机')
        second.button('重连')
        assert second.event('live', 0) == head
        second.expect('起手已确认')
        assert not second.page.get_by_role('button', name='保留全部', exact=True).count()
        print('Resumed a locked choice at revision zero.', flush=True)

        first.button('保留全部')
        for seq in (1, 2):
            assert first.event('commit', seq) == second.event('commit', seq)
        assert first.event('commit', 2)[3] == head[3]
        assert commits == [(head[3], []), ('b' if head[3] == 'a' else 'a', [0])]
        first.expect('结束回合')
        for tab in players:
            assert not tab.errors
            assert [e[1] for e in tab.events if e[0] == 'commit'] == [1, 2]
        print('Verified two matching commits and correct first turn.', flush=True)
        first.button('对局菜单')
        first.button('认输')
        first.button('确认')
        assert first.event('commit', 3) == second.event('commit', 3)
        second.expect('胜利')
        print('PASS • simultaneous opening, reload, automatic submission, identical outcome')
    finally:
        for tab in players:
            tab.context.close()


if __name__ == '__main__':
    with start_browser(live=os.environ.get('LSCARDS_PUBLISHED') == '1') as (browser, _):
        exercise(browser)
