"""Save on 1.4.1, upgrade in place, complete a friend game, then resume offline.

Pass the directory of an existing 1.4.1 Wasm build. The old build, current
build, and user's browser profiles are never modified. Only uses local workerd.
"""
import argparse
from contextlib import chdir
import json
import os
from pathlib import Path
import subprocess
import tempfile

from support import ROOT, Tab, start_browser


def checkpoint(page):
    rows = page.evaluate("""() => Object.entries(localStorage).filter(([key]) =>
        key.includes('lscards.matches.v2.') && key.endsWith('.active')
    ).map(([, value]) => value)""")
    assert len(rows) == 1 and rows[0]
    return rows[0]


def friend_game(tab, native, args):
    peer = subprocess.Popen([native, *args], cwd=ROOT, text=True,
                            stdin=subprocess.PIPE, stdout=subprocess.PIPE)

    def order(action):
        peer.stdin.write(action + '\n')
        peer.stdin.flush()
        return json.loads(peer.stdout.readline())

    try:
        code = peer.stdout.readline().strip()
        assert len(code) == 10
        tab.join(code)
        tab.button('准备')
        live = order('start')
        assert tab.event('live', 0)[2] == live['hash']
        ended = order('resign')
        assert tab.event('commit', 1)[2] == ended['hash']
        tab.expect('胜利')
        tab.button('返回联机大厅')
        tab.button('联机战绩')
        tab.page.get_by_text('1 胜    0 负', exact=True).first.wait_for()
    finally:
        peer.stdin.close()
        try:
            peer.wait(timeout=12)
        except subprocess.TimeoutExpired:
            peer.kill()
            peer.wait()


def exercise(previous, native, tmp):
    current = ROOT / 'build/web'
    assert json.loads((previous / 'version.json').read_text())['version'] == '1.4.1'
    version = json.loads((current / 'version.json').read_text())['version']
    # Keep the HTTPS origin and storage stable. Only switch the files served.
    web = tmp / 'build/web'
    web.mkdir(parents=True)

    def serve(build):
        for file in web.iterdir():
            assert file.is_symlink()
            file.unlink()
        for file in build.iterdir():
            (web / file.name).symlink_to(file)

    serve(previous)
    with chdir(tmp), start_browser() as (browser, args):
        tab = Tab(browser, 'wasm')
        tab.open()
        tab.expect('V.1.4.1')
        tab.button('开始对战')
        tab.button('进入战场')
        tab.button('保留全部')
        tab.expect('结束回合')
        tab.page.wait_for_timeout(1600)
        tab.button('对局菜单')
        tab.button('保存并离开')
        tab.expect('继续对战')
        saved = checkpoint(tab.page)
        print('Saved 1.4.1 local match', flush=True)
        serve(current)
        tab.open(reload=True)
        tab.expect('继续对战')
        if f'V.{version}' not in tab.page.locator('body').aria_snapshot():
            print('Revalidating cached assets without clearing site data', flush=True)
            tab.page.route('**/*', lambda route: route.continue_())
            tab.open(reload=True)
        tab.expect(f'V.{version}')
        tab.expect('好友联机')
        tab.expect('继续对战')
        tab.capture('upgrade-menu')
        assert saved == checkpoint(tab.page)
        friend_game(tab, native, args)
        assert saved == checkpoint(tab.page)
        tab.home()
        assert saved == checkpoint(tab.page)
        tab.button('继续对战')
        tab.expect('结束回合')
        tab.capture('local-from-141')
        assert not tab.errors
        tab.context.close()
        print(f'PASS • 1.4.1 checkpoint survived a friend game and resumed on {version}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('previous', type=Path, help='1.4.1 release web directory')
    previous = parser.parse_args().previous.resolve(strict=True)
    if 'SCREEN_DIR' in os.environ:
        os.environ['SCREEN_DIR'] = str(Path(os.environ['SCREEN_DIR']).resolve())
    with tempfile.TemporaryDirectory() as directory:
        tmp = Path(directory).resolve()
        native = Path(os.environ.get('NATIVE_PEER', tmp / 'peer')).resolve()
        if not native.exists():
            subprocess.run(['dart', 'compile', 'exe', 'tool/friend_peer.dart',
                            '-o', native], cwd=ROOT, check=True)
        exercise(previous, native, tmp)
