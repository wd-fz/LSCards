"""End-to-end WSS match between a released APK and the public Pages client.

Run on a clean portrait Android emulator with the released arm64-v8a APK installed.
Only the accessibility tree, taps and keyboard input are used. No debug build,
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


def screen(*, diagnostics=False, editors=False):
    # Some emulator builds do not provide a tty to adb exec-out. Use an
    # ephemeral file under the shell user's private test directory.
    data = adb('exec-out', 'f=$(mktemp /data/local/tmp/lscards.XXXXXX) || exit 1; '
               'trap \'rm -f "$f"\' EXIT; uiautomator dump "$f" && cat "$f"')
    first, last = data.find(b'<hierarchy'), data.find(b'</hierarchy>')
    if first < 0 or last < 0:
        if diagnostics:
            print('No UI hierarchy, idle timeout', b'idle state' in data)
        return []
    tree = ElementTree.fromstring(data[first:last + len(b'</hierarchy>')])
    if diagnostics:
        packages = {node.get('package', '') for node in tree.iter('node')}
        print('Visible packages', sorted(p for p in packages if re.fullmatch(r'[\w.]+', p)))
    nodes = []
    for node in tree.iter('node'):
        if node.get('package') != 'org.wd_fz.lscards':
            continue
        if editors and node.get('class') != 'android.widget.EditText':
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


def check_startup():
    # These diagnostics run before creating a room. Do not export raw logcat,
    # screen contents, user data or identifiers from the emulator.
    def running():
        return bool(adb('shell', 'pidof org.wd_fz.lscards || true').strip())

    try:
        if not running():
            raise AssertionError('Android process stopped during startup')
        find('好友联机')
    except (AssertionError, subprocess.SubprocessError):
        logs = adb('logcat', '-d', '-b', 'main', '-b', 'crash', '-v', 'brief').decode(
            errors='replace')
        patterns = (
            r'Fatal signal \d+ \(\w+\)', r'\b[\w.]+(?:Error|Exception)\b',
            r'\blib[\w.-]+\.so\b', r'\bFlutterJNI\b', r'\bdlopen failed\b',
            r'\b(?:SIGILL|SIGSEGV|SIGABRT|SIGBUS|SIGTRAP)\b',
            r'(?:\[ERROR|\[FATAL):[\w./_-]+\(\d+\)',
        )
        print('Application running', running(), 'accessible nodes', len(screen(diagnostics=True)))
        focus = adb('shell', 'dumpsys', 'window', 'displays')
        print('Game focused', bool(re.search(rb'mCurrentFocus=.*org\.wd_fz\.lscards', focus)))
        evidence = [line for line in logs.splitlines()
                    if re.search('flutter|lscards|AndroidRuntime|F/libc|F/DEBUG|translation', line, re.I)]
        details = re.findall('|'.join(patterns), '\n'.join(evidence))
        print('Startup diagnostics', list(dict.fromkeys(details))[-30:], flush=True)
        raise
    print('Android home screen ready', flush=True)


def bar_hidden(kind, state, blocks):
    # Android 14 names the navigation window NavigationBar0. On Android
    # 15 the same space can be owned by Taskbar. mInitiallyVisible is
    # the start of the transition, not current window visibility.
    names = r'StatusBar' if kind == 'status' else r'(?:NavigationBar|Taskbar)'
    bars = [block for block in blocks
            if re.search(r'\b' + names + r'\d*\}', block.splitlines()[0])]
    windows = [re.search(r'\bisVisible=(true|false)\b', bar) for bar in bars]
    source = re.compile(r'\b(?:mType|type)=' + kind + r'Bars\b')
    values = [match.group(1) for line in state.splitlines() if source.search(line)
              for match in re.finditer(r'\b(?:mVisible|visible)=(true|false)\b', line)]
    flags = [match.group(1) if match else 'unknown' for match in windows]
    print(kind, 'bar visibility', flags, 'insets', values, flush=True)
    return bool(flags or values) and all(value == 'false' for value in flags + values)


def verify_fullscreen():
    # Accessibility bounds can be clipped to Display.getSize() on Android 11.
    # Use WindowManager for both the actual app frame and the system bars.
    sizes = re.findall(rb'(\d+)x(\d+)', adb('shell', 'wm', 'size'))
    width, height = (int(i) for i in sizes[-1])
    full = f'[0,0][{width},{height}]'
    state = adb('shell', 'dumpsys', 'window', 'displays').decode()
    windows = adb('shell', 'dumpsys', 'window', 'windows').decode()
    blocks = re.split(r'Window #\d+ Window\{', windows)[1:]
    app = next(block for block in blocks if 'org.wd_fz.lscards/' in block.splitlines()[0])
    frames = re.findall(r'\b(?:mFrame|frame)=(\[\d+,\d+\]\[\d+,\d+\])', app)
    print('WindowManager display', full, 'app frames', frames[:4], flush=True)
    for line in app.splitlines():
        if any(s in line for s in ('Frames:', 'mFrame=', 'isOnScreen=', 'isVisible=',
                                   'mSystemUiVisibility=', 'RequestedVisibilities')):
            print('Game window', line.strip()[:220], flush=True)
    hidden = {kind: bar_hidden(kind, state, blocks) for kind in ('status', 'navigation')}
    assert full in frames, 'app does not cover the display'
    assert all(hidden.values()), hidden
    print('Verified immersive fullscreen and hidden status/navigation bars', flush=True)


def check_editor():
    # Start from a new task after both online matches on this disposable device.
    package = 'org.wd_fz.lscards'
    info = adb('shell', 'dumpsys', 'package', package)
    version = re.search(rb'\bversionCode=(\d+)', info)
    assert version, 'Installed APK has no version code'
    if int(version[1]) < 26:
        return
    adb('shell', 'am', 'force-stop', package)
    adb('shell', 'am', 'start', '-W', '-n', package + '/.MainActivity')
    tap('模组工坊')
    tap('自建卡牌')
    tap('效果 · 0')
    tap('高级编辑器')
    if int(version[1]) >= 27:
        find('试算')
        # The phone layout has only one text editor, the blank script.
        # Android's input utility decodes %s as a space.
        deadline = time.monotonic() + 30
        boxes = screen(editors=True)
        while len(boxes) != 1 and time.monotonic() < deadline:
            boxes = screen(editors=True)
        assert len(boxes) == 1, 'Expected one script editor'
        adb('shell', 'input', 'tap', *boxes[0][-2:])
        time.sleep(1)
        adb('shell', "input text 'on%sdeploy%s{trace(4);}'")
        deadline = time.monotonic() + 45
        while not any('已通过' in row[0] for row in screen()):
            if time.monotonic() >= deadline:
                raise AssertionError('Script did not compile on Android')
        if int(version[1]) >= 28:
            tap('积木')
            tap('编辑整数 · 4')
            tap('设为')
            find('编辑整数 · 4')
            tap('代码')
            tap('积木')
            find('编辑整数 · 4')
            print('PASS • Android visual editor, numeric socket and round trip')
        tap('试算')
        tap('执行一步')
        find('第 1 步')
        tap('结束回合')
        find('第 2 步')
        print('PASS • Android script editor, compile and trial on both turns')
        return
    tap('跨回合计数')
    tap('规则文本')
    tap('应用')
    tap('规则试算')
    tap('执行一步')
    find('第 1 步')
    tap('结束回合')
    find('第 2 步')
    print('PASS • Android workshop template, rule text and trial on both turns')


def run(browser):
    web = Tab(browser, 'wasm')
    web.home()
    check_startup()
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
    check_editor()
