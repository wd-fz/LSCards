"""Author a choice and a persistent counter in both real browser clients."""
import argparse
import json
from zipfile import ZipFile

from conversion import find
from support import ARCHIVES, Tab, start_browser


def check(tab):
    page = tab.page
    page.set_default_timeout(18000)
    tab.home()
    tab.button('模组工坊')
    tab.button('自建卡牌')
    tab.expect('保存卡牌')
    page.get_by_text('效果 · 0', exact=True).first.click(force=True)
    tab.button('效果模板')
    tab.expect('部署时选择')
    tab.capture('patterns')
    find(page, '部署时选择').click(force=True)
    tab.expect('玩家任选一项')
    tab.button('效果模板')
    find(page, '跨回合计数').click(force=True)
    tab.expect('补给')
    tab.capture('branches')
    tab.button('保存卡牌')
    tab.expect('已将卡牌更改保存到当前模组')
    tab.home()
    tab.button('模组工坊')
    tab.expect('1 个阵营 · 2 张牌')
    tab.button('打开')
    tab.expect('第一军团')
    with page.expect_download() as export:
        tab.button('导出模组')
    with ZipFile(export.value.path()) as z:
        cards = json.loads(z.read('rules/cards.json'))
        assert len(cards) == 2
        rules = next(c for c in cards if c['kind'] == 'infantry')['abilities']
        assert [a['advanced']['branch'] for a in rules[:3]] == ['choice'] * 3
        assert rules[3]['effects'][0]['key'] == '补给'
        assert rules[4]['condition']['test'] == 'marks'
        assert rules[4]['condition']['value'] == 3
    tab.home()
    tab.button('模组工坊')
    page.once('filechooser', lambda d: d.set_files(ARCHIVES / 'docs/examples/watch.kpack'))
    tab.button('导入模组')
    tab.expect('雾港来信')
    tab.button('导入副本')
    tab.expect('引航塔')
    tab.button('启用')
    tab.expect('停用')
    tab.home()
    tab.button('模组工坊')
    tab.expect('418 张牌')
    tab.expect('雾港来信')
    assert not tab.errors, tab.errors
    print(tab.renderer, 'PASS: branches, counters, export, example mod after reload', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published', action='store_true')
    with start_browser(live=parser.parse_args().published) as (browser, _):
        for renderer in ('wasm', 'js'):
            tab = Tab(browser, renderer)
            try:
                check(tab)
            except Exception:
                print(tab.page.locator('body').aria_snapshot()[:2400], flush=True)
                tab.capture('advanced-error')
                raise
            finally:
                tab.context.close()
