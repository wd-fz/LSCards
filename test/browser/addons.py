"""Exercise the real bundle loader, persistent add-on switches and a standalone mod."""
import re

from support import ROOT, Tab, start_browser


def check(tab):
    page = tab.page
    page.set_default_timeout(14000)

    def workshop(count):
        tab.button('模组工坊')
        tab.expect('阵营附加包')
        tab.expect(f'{count} 张牌')

    def toggle(country, count):
        switch = page.get_by_role('switch', name=re.compile(country)).first
        switch.click(force=True)
        tab.expect(f'{count} 张牌')
        page.wait_for_timeout(400)

    def loaded(*names):
        expected = {'harbor.kpack', *names}
        actual = {name for name in tab.assets if name.endswith('.kpack')}
        assert actual == expected, (tab.renderer, actual, expected)

    tab.home()
    workshop(407)
    loaded()
    tab.capture('stock')
    toggle('日本', 455)
    loaded('japan.kpack')
    tab.home()
    workshop(455)
    loaded('japan.kpack')
    toggle('中国', 604)
    loaded('china.kpack', 'japan.kpack')
    tab.capture('expanded')
    page.once('filechooser', lambda dialog: dialog.set_files(ROOT / 'docs/examples/cape-defense.kpack'))
    tab.button('导入模组')
    tab.expect('海角防线')
    tab.button('导入副本')
    tab.expect('晨光港')
    tab.button('启用')
    tab.expect('停用')
    tab.home()
    workshop(626)
    tab.capture('combined')
    toggle('日本', 578)
    toggle('中国', 429)
    tab.home()
    workshop(429)
    loaded()
    tab.button('恢复内置')
    tab.expect('407 张牌')
    assert not tab.errors, tab.errors
    print(tab.renderer, 'PASS: lazy assets, reload, enabled mod, 407 -> 455 -> 604 -> 626 -> 578 -> 429 -> 407', flush=True)


if __name__ == '__main__':
    with start_browser() as (browser, _):
        for renderer in ('wasm', 'js'):
            tab = Tab(browser, renderer)
            try:
                check(tab)
            except Exception:
                print(tab.page.locator('body').aria_snapshot()[:1200], flush=True)
                tab.capture('error')
                raise
            finally:
                tab.context.close()
