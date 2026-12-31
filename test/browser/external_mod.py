"""Only the stock library ships. Verify combined installs and private imports."""
import argparse
import re
from urllib.parse import urlsplit
from conversion import find
from support import ARCHIVES, Tab, start_browser
from official_store import Fixture, choose, detail, local_index


def downloads(tab, live=False):
    page = tab.page
    fixture = None if live else Fixture(tab, combined=True)
    requests = []

    def observe(request):
        url = urlsplit(request.url)
        if url.path.endswith('.kpack'):
            requests.append((url.hostname, url.path))

    page.on('request', observe)
    tab.home()
    tab.button('模组工坊')
    tab.expect('407 张牌')
    body = page.locator('body').aria_snapshot()
    assert '网页内置模组' not in body and '下载模组' not in body
    assert '恢复旧网页合包' not in body and '中国与日本' not in body
    assert not local_index(tab).get('official')
    assert not fixture or not fixture.calls
    assert {path for _, path in requests} == {'/assets/assets/harbor.kpack'}, requests
    tab.capture('stock-only')
    tab.button('官方仓库')
    tab.expect('已验签')
    tab.expect('查看中国与日本详情')
    for name in ('中国', '日本', '信号群岛', '夜航信标'):
        assert '查看' + name + '详情' not in page.locator('body').aria_snapshot()
    detail(tab, '中国与日本')
    choose(tab, '1.0.0')
    assert all(path.endswith('/harbor.kpack') for _, path in requests)
    tab.button('下载安装')
    tab.expect('启用此版本')
    assert not local_index(tab).get('activeOfficial')
    assert requests[-1][0] in ('cards-mods.wd-fz.org', 'lscards-mods.pages.dev')
    assert requests[-1][1] == '/packs/deepshawn/1.0.0/deepshawn.kpack'
    tab.button('启用此版本')
    tab.expect('已启用')
    assert local_index(tab)['activeOfficial'] == 'deepshawn@1.0.0'
    tab.expect('网页版已缓存，可在此浏览器离线重开')
    page.wait_for_function('navigator.serviceWorker.controller != null', timeout=90000)
    requests.clear()
    # Playwright still serves intercepted routes when the context is
    # offline. Fail those requests too, including the Pages fallback.
    if fixture:
        fixture.offline = True
    tab.context.set_offline(True)
    tab.open(reload=True)
    tab.expect('中国与日本')
    tab.button('模组工坊')
    tab.expect('604 张牌')
    # Add a personal project to the verified official install while the
    # network is down. Reload the whole document, then remove only this mod.
    sample = ARCHIVES / 'docs/examples/relay.kpack'
    page.once('filechooser', lambda dialog: dialog.set_files(sample))
    tab.button('导入模组')
    tab.expect('信号群岛')
    tab.button('导入副本')
    tab.expect('主灯塔')
    tab.button('启用')
    tab.expect('停用')
    combined = local_index(tab)
    assert set(combined['enabled']) == {'deepshawn@1.0.0', combined['mods'][0]['slot']}
    assert not combined.get('activeOfficial') and not combined.get('active')
    tab.open(reload=True)
    tab.expect('中国与日本')
    tab.button('模组工坊')
    tab.expect('内置与 2 个模组')
    tab.expect('615 张牌')
    tab.capture('offline-multi-mod')
    tab.button('停用')
    tab.expect('604 张牌')
    assert local_index(tab)['activeOfficial'] == 'deepshawn@1.0.0'
    tab.button('官方仓库')
    tab.expect('已验签缓存')
    detail(tab, '中国与日本')
    choose(tab, '1.0.0')
    tab.expect('使用中')
    tab.button('停用')
    tab.expect('已停用')
    assert not local_index(tab).get('activeOfficial')
    tab.open(reload=True)
    tab.button('模组工坊')
    tab.expect('407 张牌')
    assert all(path.endswith('/harbor.kpack') for _, path in requests), requests
    assert not tab.errors, tab.errors
    print(tab.renderer, 'PASS stock only, signed install, offline multi-mod reload and individual disable', flush=True)


def check(tab):
    page = tab.page
    page.set_default_timeout(20000)
    packs = set()
    page.on('request', lambda r: packs.add(r.url.split('/')[-1].split('?')[0])
            if '.kpack' in r.url else None)

    def workshop(count):
        tab.home()
        tab.button('模组工坊')
        tab.expect('我的模组')
        assert '网页内置模组' not in page.locator('body').aria_snapshot()
        tab.expect(f'{count} 张牌')
        assert '阵营附加包' not in page.locator('body').aria_snapshot()

    switch = page.get_by_role('switch', name=re.compile('中国与日本'))
    workshop(407)
    assert switch.count() == 0
    assert packs == {'harbor.kpack'}, packs
    tab.capture('stock')
    page.once('filechooser', lambda dialog: dialog.set_files(ARCHIVES / 'mods/deepshawn.kpack'))
    tab.button('导入模组')
    tab.expect('中国与日本')
    tab.button('导入副本')
    tab.expect('DeepShawn')
    tab.expect('启用')
    tab.button('启用')
    tab.expect('停用')
    workshop(604)
    assert switch.count() == 0
    tab.capture('combined')
    tab.home()
    find(page, '战术训练').click(force=True)
    tab.expect('已完成 0 / 31')
    workshop(604)
    tab.button('恢复内置')
    tab.expect('407 张牌')
    workshop(407)
    tab.home()
    find(page, '战术训练').click(force=True)
    tab.expect('已完成 0 / 28')
    assert packs == {'harbor.kpack'}, packs
    assert not tab.errors, tab.errors
    print(tab.renderer, 'PASS: local import, reload, 407 -> 604 -> 407, 31 -> 28 lessons', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published', action='store_true')
    live = parser.parse_args().published
    with start_browser(live=live) as (browser, _):
        for renderer in ('wasm', 'js'):
            for test in (lambda t: downloads(t, live), check):
                tab = Tab(browser, renderer)
                try:
                    test(tab)
                except Exception:
                    print(tab.page.locator('body').aria_snapshot()[:1200], flush=True)
                    tab.capture('error')
                    raise
                finally:
                    tab.context.close()
