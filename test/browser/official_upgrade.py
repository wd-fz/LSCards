"""Play on Web 1.17.2 or 1.17.3, then upgrade the same origin and verify offline saves.

Pass an unpacked prior Web build. Both source trees remain read-only.
Uses only a disposable profile and the local HTTPS server in test_web_pair.
"""
import argparse
from contextlib import chdir
from hashlib import sha256
import json
from pathlib import Path
import re
from tempfile import TemporaryDirectory

from conversion import center, find
from official_store import Fixture, choose, detail, local_index
from support import ARCHIVES, ROOT, Tab, start_browser
from supply import drag


def records(tab):
    return tab.page.evaluate("""Object.fromEntries(Object.entries(localStorage)
        .filter(([key]) => key.startsWith('lscards.mod.web-deepshawn.') ||
                           key.startsWith('lscards.training.v1.')))""")


def play_legacy(tab, version):
    p = tab.page
    tab.home()
    tab.expect('V.' + version)
    tab.button('模组工坊')
    p.get_by_role('switch', name=re.compile('中国与日本')).click(force=True)
    tab.expect('604 张牌')
    if version == '1.17.3':
        tab.button('下载模组')
        tab.button('下载')
        tab.expect('已下载')
        assert local_index(tab)['mods'][0]['downloadSha'] == sha256(
            (ARCHIVES / 'mods/china.kpack').read_bytes()).hexdigest()
    tab.home()
    tab.button('卡组构筑')
    tab.button('复制预组')
    find(p, '中国 中国').click(force=True)
    tab.expect('39 / 39')
    tab.button('完成')
    tab.wait(lambda: any('.decks.v1.' in key for key in records(tab)), 'saved deck')
    tab.home()
    tab.button('开始对战')
    tab.button('进入战场')
    tab.button('保留全部')
    tab.expect('结束回合')
    tab.button('对局菜单')
    tab.button('认输')
    tab.button('确认')
    tab.expect('战败')
    tab.button('再来一局')
    tab.button('保留全部')
    tab.expect('结束回合')
    tab.button('对局菜单')
    tab.button('保存并离开')
    tab.expect('继续对战')
    tab.button('战术训练')
    tab.expect('已完成 0 / 31')
    lesson = find(p, '港口扩建')
    for _ in range(11):
        box = lesson.bounding_box() if lesson.count() else None
        if box and 40 < box['y'] < 704:
            break
        p.mouse.move(640, 512)
        p.mouse.wheel(0, 560)
        p.wait_for_timeout(650)
    lesson.click(force=True)
    tab.expect('指挥点 3/3')
    drag(p, '沙漠油车队')
    tab.expect('指挥点 5/3')
    drag(p, '扩建码头')
    tab.expect('指挥点 3/4')
    # The HUD can update before the newly drawn fighter has finished
    # moving into the hand. Drag its final position, then verify the cost
    # and that the deployed unit is actionable before aiming at the HQ.
    fighter = find(p, '银鸥战斗机.*2 费')
    fighter.wait_for(state='visible')

    def settled():
        before = fighter.bounding_box()
        p.wait_for_timeout(350)
        return before is not None and before == fighter.bounding_box()

    tab.wait(settled, 'dealt fighter settled in hand')
    tab.capture('legacy-drawn')
    x, y = center(p, '潮汐港')
    drag(p, '银鸥战斗机.*2 费', (x - 126, y))
    tab.expect('指挥点 1/4')
    find(p, '银鸥战斗机.*可以行动').wait_for(state='visible')
    drag(p, '银鸥战斗机.*可以行动', center(p, '赤石要塞'))
    tab.expect('训练完成')
    tab.wait(lambda: any('.training.v1.dock.' in key for key in records(tab)), 'solved lesson')
    tab.capture('legacy-training')
    index = local_index(tab)
    assert index.get('webMod') == 'web-deepshawn' and 'official' not in index
    before = records(tab)
    for name in (r'\.matches\.v2\.[a-f0-9]+$', r'\.matches\.v2\.[a-f0-9]+\.active$',
                 r'\.decks\.v1\.deepshawn$'):
        assert any(re.search(name, k) and len(v) > 100 for k, v in before.items()), name
    return before, index['mods']


def exercise(previous, renderer):
    latest = ROOT / 'build/web'
    expected = json.loads((latest / 'version.json').read_text())['version']
    version = json.loads((previous / 'version.json').read_text())['version']
    assert version in ('1.17.2', '1.17.3')
    original = previous / 'assets/mods/deepshawn.kpack'
    digest = sha256(original.read_bytes()).hexdigest()
    with TemporaryDirectory() as tmp, chdir(tmp):
        site = Path(tmp) / 'build/web'
        site.mkdir(parents=True)

        def serve(build):
            # local_servers resolves the document root at startup. Change
            # only its entries so the HTTPS origin and profile stay intact.
            for item in site.iterdir():
                assert item.is_symlink()
                item.unlink()
            for item in build.iterdir():
                (site / item.name).symlink_to(item, target_is_directory=item.is_dir())

        serve(previous)
        with start_browser() as (browser, _):
            tab = Tab(browser, renderer)
            p = tab.page
            p.set_default_timeout(60000)
            try:
                before, personal = play_legacy(tab, version)
            except Exception:
                tab.capture('legacy-failure')
                raise
            print(renderer, version, 'deck, replay, checkpoint and training complete', flush=True)
            serve(latest)
            # Revalidate the deployment without clearing either browser store.
            p.route('**/*', lambda route: route.continue_())
            fixture = Fixture(tab, combined=True)
            tab.home()
            tab.expect('V.' + expected)
            assert not fixture.calls and records(tab) == before
            tab.button('模组工坊')
            tab.expect('恢复旧网页合包')
            assert '网页内置模组' not in p.locator('body').aria_snapshot()
            tab.button('官方仓库')
            tab.expect('已验签')
            detail(tab, '中国与日本')
            choose(tab, '1.0.0')
            tab.button('下载安装')
            tab.expect('启用此版本')
            tab.button('启用此版本')
            tab.expect('已启用')
            tab.expect('网页版已缓存，可在此浏览器离线重开')
            tab.home()
            tab.expect('继续对战')
            tab.expect('中国与日本')
            index = local_index(tab)
            assert index['activeOfficial'] == 'deepshawn@1.0.0'
            assert index['mods'] == personal
            assert index['official'][0]['sha256'] == digest
            assert records(tab) == before
            p.wait_for_function('navigator.serviceWorker.controller != null', timeout=90000)
            tab.context.set_offline(True)
            tab.open(reload=True)
            tab.expect('中国与日本')
            tab.expect('继续对战')
            assert records(tab) == before
            assert local_index(tab) == index
            tab.button('战术训练')
            tab.expect('已完成 1 / 31')
            tab.capture('migrated-training')
            tab.home()
            tab.button('战斗记录')
            tab.expect('战败')
            tab.capture('migrated-history')
            tab.home()
            assert records(tab) == before
            tab.button('继续对战')
            tab.expect('结束回合')
            tab.capture('migrated-resume')
            assert not tab.errors, tab.errors
            print('PASS', renderer, 'web-deepshawn game data identical, resumed offline', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('previous', type=Path)
    parser.add_argument('--renderer', choices=['wasm', 'js'])
    args = parser.parse_args()
    for mode in ([args.renderer] if args.renderer else ['wasm', 'js']):
        exercise(args.previous.resolve(strict=True), mode)
