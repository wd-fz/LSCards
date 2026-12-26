"""End-to-end WSS match between a released APK and the public Pages client.

Run on a clean portrait Android emulator with the official test APK installed.
Only Android's accessibility tree and touch input are used. No debug build,
modified trust store, accessibility dump, invitation or ticket in test output.
"""
import os
import re
import subprocess
import time
from xml.etree import ElementTree

from support import Tab, start_browser


def adb(*args):
    serial = os.environ['ANDROID_SERIAL']
    if not re.fullmatch(r'emulator-\d+', serial):
        raise RuntimeError('Use an isolated test emulator')
    return subprocess.check_output(['adb', '-s', serial, *args], timeout=45)


def screen():
    data = adb('exec-out', 'uiautomator', 'dump', '/dev/tty')
    first, last = data.find(b'<hierarchy'), data.find(b'</hierarchy>')
    if first < 0 or last < 0:
        return []
    tree = ElementTree.fromstring(data[first:last + len(b'</hierarchy>')])
    nodes = []
    for node in tree.iter('node'):
        if node.get('package') != 'org.wd_fz.lscards':
            continue
        bounds = re.findall(r'\d+', node.get('bounds', ''))
        if len(bounds) != 4:
            continue
        x1, y1, x2, y2 = map(int, bounds)
        label = node.get('content-desc') or node.get('text') or ''
        nodes.append((label.strip(), node.get('enabled') == 'true',
                      str((x1 + x2) // 2), str((y1 + y2) // 2)))
    return nodes


def find(label, *, interactive=False):
    deadline = time.monotonic() + 90
    normalized = ' '.join(label.split())
    while time.monotonic() < deadline:
        nodes = screen()
        for text, enabled, x, y in nodes:
            if (not interactive or enabled) and any(
                    normalized == ' '.join(line.split()) for line in text.splitlines()):
                return x, y, nodes
        if any('连接中断' in row[0] for row in nodes):
            raise AssertionError('Android lost the network connection')
    raise AssertionError(f'Android did not show {label}')


def tap(label):
    x, y, _ = find(label, interactive=True)
    adb('shell', 'input', 'tap', x, y)
    print('Android', label, flush=True)


def verify_fullscreen():
    # API 30 emulator. Check the real app window as well as the two system
    # bars. An edge-to-edge window alone could still have bars drawn over it.
    sizes = re.findall(rb'(\d+)x(\d+)', adb('shell', 'wm', 'size'))
    width, height = (int(i) for i in sizes[-1])
    bounds = f'[0,0][{width},{height}]'
    dump = adb('exec-out', 'uiautomator', 'dump', '/dev/tty')
    root = ElementTree.fromstring(dump[dump.index(b'<hierarchy'):dump.index(b'</hierarchy>') + 12])
    assert any(node.get('bounds') == bounds and node.get('package') == 'org.wd_fz.lscards'
               for node in root.iter('node')), 'app does not cover the display'
    state = adb('shell', 'dumpsys', 'window', 'displays').decode()
    for kind in ('STATUS', 'NAVIGATION'):
        sources = [line.strip() for line in state.splitlines()
                   if 'ITYPE_' + kind + '_BAR ' in line and 'visible=' in line.lower()]
        if sources:
            assert any('visible=false' in line.lower() for line in sources), sources[:1]
        else:
            windows = adb('shell', 'dumpsys', 'window', 'windows').decode()
            name = 'StatusBar' if kind == 'STATUS' else 'NavigationBar'
            bars = [block for block in re.split(r'Window #\d+ Window\{', windows)
                    if name + '}' in block.splitlines()[0]]
            assert any('isVisible=false' in bar or 'isOnScreen=false' in bar
                       for bar in bars), name + ' still visible'
    print('Verified immersive fullscreen and hidden status/navigation bars', flush=True)


def run(browser):
    web = Tab(browser, 'wasm')
    web.home()
    find('好友联机')
    verify_fullscreen()
    tap('好友联机')
    find('局域网')
    tap('创建房间')
    _, _, room = find('将邀请码发给好友')
    invite = re.search(r'[2-9A-HJ-NP-Z]{5}-[2-9A-HJ-NP-Z]{5}',
                       ' '.join(row[0] for row in room))
    assert invite is not None
    tap('准备')
    web.join(invite.group())
    web.button('准备')
    web.expect('等待房主开始对战')
    tap('进入战场')
    state = web.event('live', 0)
    # Neither platform should be waiting for the first seat to pick.
    find('保留全部', interactive=True)
    web.expect('保留全部')
    if state[3] == 'a':
        web.button('保留全部')
        web.expect('起手已确认')
        tap('保留全部')
    else:
        tap('保留全部')
        find('起手已确认')
        web.button('保留全部')
    web.event('commit', 1)
    state = web.event('commit', 2)
    print('Both openings confirmed in reverse order', flush=True)
    for step in (3, 4):
        action = '结束回合'
        web.page.wait_for_timeout(1500)
        if state[3] == 'a':
            tap(action)
        else:
            assert state[3] == 'b'
            web.button(action)
            print('Pages', action, flush=True)
        state = web.event('commit', step)
    assert state[2] and not web.errors
    web.home()
    web.button('好友联机')
    web.button('重连')
    assert web.event('live', 4)[2:] == state[2:]
    print('Verified the same committed state after reloading Pages', flush=True)
    web.page.wait_for_timeout(1400)
    web.button('对局菜单')
    web.button('认输')
    web.button('确认')
    web.event('commit', 5)
    web.expect('战败')
    find('胜利')
    web.events.clear()
    tap('更换卡组')
    tap('岩岭军团 · 初始')
    find('岩岭军团 · 初始')
    web.button('再来一局')
    tap('接受再战')
    web.event('live', 0)
    web.page.wait_for_timeout(1500)
    tap('对局菜单')
    tap('认输')
    tap('确认')
    web.event('commit', 1)
    web.expect('胜利')
    find('战败')
    tap('返回联机大厅')
    tap('联机战绩')
    find('1 胜    1 负')
    assert not web.errors
    web.context.close()
    print('PASS • Android APK and Pages over public WSS, reconnect, rematch and results')


if __name__ == '__main__':
    adb('shell', 'am', 'start', '-W', '-n', 'org.wd_fz.lscards/.MainActivity')
    with start_browser(live=True) as (browser, _):
        run(browser)
