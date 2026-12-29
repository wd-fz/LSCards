"""Signed workshop on both Flutter renderers, including real browser offline reloads.

Release CI serves the immutable reviewed revision 1 over intercepted HTTPS
routes. --published uses the real production UI/CDN instead for a smoke test.
"""
import argparse
from hashlib import sha256
import re
from urllib.parse import urlparse

from support import ARCHIVES, ROOT, Tab, start_browser


class Fixture:
    def __init__(self, tab, *, combined=False):
        self.combined = combined
        self.page = tab.page
        self.corrupt = False
        self.invalid_catalog = False
        self.offline = False
        self.calls = []
        self.root = ARCHIVES / 'test/fixtures/official'
        self.image = (self.root / 'relay.webp').read_bytes()
        self.img_url = f'/images/{sha256(self.image).hexdigest()}.webp'
        self.page.route('https://cards-mods.wd-fz.org/**', self.route)
        self.page.route('https://lscards-mods.pages.dev/**', self.route)

    def route(self, route):
        path = urlparse(route.request.url).path
        self.calls.append(path)
        if self.offline:
            route.abort('internetdisconnected')
            return
        if path == '/catalog.json':
            catalog = (ROOT / 'test/fixtures/official/combined.json' if self.combined
                       else self.root / 'catalog.json')
            data = catalog.read_bytes()
            if self.invalid_catalog:
                data = data.replace(b'"revision":1', b'"revision":2')
            mime = 'application/json'
        elif self.combined and path == '/packs/deepshawn/1.0.0/deepshawn.kpack':
            data = (ARCHIVES / 'mods/deepshawn.kpack').read_bytes()
            mime = 'application/octet-stream'
        elif path == self.img_url:
            data, mime = self.image, 'image/webp'
        elif re.fullmatch(r'/packs/(relay|buoy)/1\.0\.[01]/\1\.kpack', path):
            folder = ARCHIVES / ('test/fixtures/official' if '/1.0.1/' in path else 'docs/examples')
            data = (folder / path.rsplit('/', 1)[1]).read_bytes()
            if self.corrupt:
                data = data[:-1] + bytes([data[-1] ^ 1])
            mime = 'application/octet-stream'
        else:
            route.fulfill(status=404, headers={'Access-Control-Allow-Origin': '*'})
            return
        route.fulfill(body=data, content_type=mime,
                      headers={'Access-Control-Allow-Origin': '*', 'Cache-Control': 'no-store'})


def local_index(tab):
    return tab.page.evaluate("""async () => {
      const index = await LSCardsStorage.read('mods-v1');
      return index ? JSON.parse(new TextDecoder().decode(index)) : {};
    }""")


def open_shop(tab):
    tab.button('模组工坊')
    tab.button('官方仓库')


def search(tab, text):
    p = tab.page
    field = p.get_by_role('textbox').first
    field.click(position={'x': 104, 'y': 22}, force=True)
    p.wait_for_timeout(850)
    p.keyboard.press('Control+a')
    p.keyboard.insert_text(text)
    tab.expect('清空搜索')
    p.keyboard.press('Enter')
    p.wait_for_timeout(550)


def choose(tab, version):
    p = tab.page
    p.get_by_role('button', name=re.compile('选择版本')).first.click(force=True)
    p.wait_for_timeout(450)
    p.get_by_role('menuitem', name=re.compile(r'^v' + re.escape(version))).first.click(force=True)
    p.wait_for_timeout(550)
    tab.expect('v' + version)


def detail(tab, title):
    tab.button(f'查看{title}详情')
    tab.expect('官方只读')


def install_latest(tab, name='中国与日本'):
    """Use the real controls, including in the Android/public WSS tests."""
    open_shop(tab)
    tab.expect('已验签')
    search(tab, name)
    detail(tab, name)
    tab.button('下载安装')
    tab.expect('启用此版本')
    tab.button('启用此版本')
    tab.expect('已启用')
    tab.capture('official-enabled')


def check(tab, live=False):
    p = tab.page
    p.set_default_timeout(28000)
    fixture = None if live else Fixture(tab)
    tab.home()
    if live:
        install_latest(tab)
        entry = local_index(tab)
        assert entry['activeOfficial'].startswith('deepshawn@')
        assert entry['mods'] == [] and len(entry['official']) == 1
    else:
        assert not fixture.calls, 'No network contact before opening the catalog'
        fixture.invalid_catalog = True
        tab.button('模组工坊')
        assert '下载模组' not in p.locator('body').aria_snapshot()
        assert not fixture.calls
        tab.button('官方仓库')
        tab.expect('签名无效')
        assert not local_index(tab).get('official')
        assert fixture.calls == ['/catalog.json']
        fixture.invalid_catalog = False
        tab.button('刷新目录')
        tab.expect('已验签')
        for name in ('中国', '日本', '中国与日本', '信号群岛', '夜航信标'):
            tab.expect(f'查看{name}详情')
        tab.capture('official-shop')
        p.get_by_role('checkbox', name='玩法', exact=True).first.click(force=True)
        p.wait_for_timeout(500)
        assert '查看日本详情' not in p.locator('body').aria_snapshot()
        search(tab, '信号')
        assert '查看夜航信标详情' not in p.locator('body').aria_snapshot()
        detail(tab, '信号群岛')
        tab.expect('AGPL-3.0-only')
        tab.capture('official-detail')
        tab.button('放大截图')
        tab.button('关闭截图')
        choose(tab, '1.0.0')
        tab.button('下载安装')
        tab.expect('启用此版本')
        tab.button('启用此版本')
        tab.expect('已启用')
        before = local_index(tab)
        assert before['activeOfficial'] == 'relay@1.0.0' and len(before['official']) == 1
        choose(tab, '1.0.1')
        fixture.corrupt = True
        tab.button('更新至 1.0.1')
        tab.expect('SHA-256 校验失败')
        assert local_index(tab) == before, 'Invalid data changed an active installation'
        fixture.corrupt = False
        tab.button('更新至 1.0.1')
        tab.expect('启用此版本')
        entry = local_index(tab)
        assert entry['activeOfficial'] == before['activeOfficial']
        assert len(entry['official']) == 2
        assert {v['version'] for v in entry['official']} == {'1.0.1', '1.0.0'}
        tab.button('启用此版本')
        tab.expect('已启用')
        assert local_index(tab)['activeOfficial'] == 'relay@1.0.1'
        tab.capture('official-updated')
        fixture.offline = True
    p.wait_for_function('navigator.serviceWorker.controller != null', timeout=90000)
    tab.expect('网页版已缓存，可在此浏览器离线重开')
    assert any(n.startswith('lscards-offline:') for n in p.evaluate('caches.keys()'))
    tab.context.set_offline(True)
    tab.open(reload=True)
    title = '中国与日本' if live else '信号群岛'
    tab.expect(title)
    tab.capture('official-offline')
    open_shop(tab)
    if live:
        tab.expect('已验签缓存')
    else:
        # A verified but withdrawn revision cannot re-advertise uninstalled
        # packs. Its installed versions remain switchable without the CDN.
        tab.expect('暂时无法连接')
        assert '查看夜航信标详情' not in p.locator('body').aria_snapshot()
        p.get_by_role('checkbox', name='已安装', exact=True).first.click(force=True)
    detail(tab, title)
    tab.expect('使用中')
    tab.expect('网页版已缓存，可在此浏览器离线重开')
    if not live:
        choose(tab, '1.0.0')
        tab.button('启用此版本')
        tab.expect('已启用')
        assert local_index(tab)['activeOfficial'] == 'relay@1.0.0'
        choose(tab, '1.0.1')
        tab.button('创建副本')
        tab.expect('已创建可编辑副本')
        tab.button('卸载')
        tab.button('确认卸载')
        tab.expect('已卸载')
        final = local_index(tab)
        assert len(final['official']) == 1 and len(final['mods']) == 1
        assert final['mods'][0]['slot'] != final['official'][0]['blob']
        assert final['activeOfficial'] == before['activeOfficial']
        assert final['official'][0]['blob'] == before['official'][0]['blob']
        tab.capture('official-rollback')
    assert not tab.errors, tab.errors
    print('PASS', tab.renderer, 'signed store, enable, offline cold start',
          'and live CDN' if live else 'tamper rejection, update, rollback, copy, uninstall', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published', action='store_true')
    parser.add_argument('--renderer', choices=['js', 'wasm'])
    args = parser.parse_args()
    with start_browser(live=args.published) as (browser, _):
        for renderer in ([args.renderer] if args.renderer else ['wasm', 'js']):
            tab = Tab(browser, renderer)
            try:
                check(tab, args.published)
            except Exception:
                print(tab.page.locator('body').aria_snapshot()[:1600], flush=True)
                tab.capture('official-error')
                raise
            finally:
                tab.context.close()
