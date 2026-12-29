"""Check lazy web mod loading, switching and independent file imports."""
import argparse
import re
from urllib.parse import urlsplit
from conversion import find
from support import ROOT, Tab, start_browser


def downloads(tab):
    page = tab.page
    requests = []

    def observe(request):
        url = urlsplit(request.url)
        if url.path.startswith('/mods/') and url.path.endswith('.kpack'):
            requests.append(url.path)

    page.on('request', observe)
    tab.home()
    tab.button('模组工坊')
    tab.expect('407 张牌')
    tab.button('下载模组')
    tab.expect('130 张可组牌')
    tab.expect('47 张可组牌')
    assert not requests, requests
    tab.capture('downloads')
    tab.button('下载')
    tab.expect('已下载')
    assert requests == ['/mods/china.kpack'], requests
    tab.button('启用')
    tab.expect('556 张牌')
    tab.home()
    tab.button('模组工坊')
    tab.expect('556 张牌')
    tab.button('下载模组')
    tab.expect('已启用')
    tab.button('下载')
    tab.expect('47 张可组牌 · 已下载')
    tab.button('启用')
    tab.expect('455 张牌')
    tab.home()
    tab.button('模组工坊')
    tab.expect('455 张牌')
    tab.button('恢复内置')
    tab.expect('407 张牌')
    assert requests == ['/mods/china.kpack', '/mods/japan.kpack'], requests
    assert not tab.errors, tab.errors
    print(tab.renderer, 'PASS: on-demand CN and JP downloads, reload and restore', flush=True)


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
        tab.expect('网页内置模组')
        tab.expect(f'{count} 张牌')
        assert '阵营附加包' not in page.locator('body').aria_snapshot()

    switch = page.get_by_role('switch', name=re.compile('中国与日本'))
    workshop(407)
    assert not switch.is_checked()
    assert packs == {'harbor.kpack'}, packs
    tab.capture('stock')
    switch.click(force=True)
    tab.expect('604 张牌')
    tab.expect('还没有本地模组')
    assert packs == {'harbor.kpack', 'deepshawn.kpack'}, packs
    workshop(604)
    assert switch.is_checked()
    tab.capture('web-mod')
    tab.home()
    find(page, '战术训练').click(force=True)
    tab.expect('已完成 0 / 31')
    workshop(604)
    switch.click(force=True)
    tab.expect('407 张牌')
    packs.clear()
    workshop(407)
    assert not switch.is_checked()
    assert packs == {'harbor.kpack'}, packs
    page.once('filechooser', lambda dialog: dialog.set_files(ROOT / 'mods/deepshawn.kpack'))
    tab.button('导入模组')
    tab.expect('中国与日本')
    tab.button('导入副本')
    tab.expect('DeepShawn')
    tab.expect('启用')
    tab.button('启用')
    tab.expect('停用')
    workshop(604)
    assert not switch.is_checked()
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
    print(tab.renderer, 'PASS: web mod, local import, reload, 407 -> 604 -> 407, 31 -> 28 lessons', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published', action='store_true')
    with start_browser(live=parser.parse_args().published) as (browser, _):
        for renderer in ('wasm', 'js'):
            for test in (downloads, check):
                tab = Tab(browser, renderer)
                try:
                    test(tab)
                except Exception:
                    print(tab.page.locator('body').aria_snapshot()[:1200], flush=True)
                    tab.capture('error')
                    raise
                finally:
                    tab.context.close()
