"""Round-trip a workshop program and run a trial in both web clients."""
import argparse
import json
from zipfile import ZipFile

from conversion import find
from support import ROOT, Tab, start_browser


def check(tab):
    page = tab.page
    page.set_default_timeout(20000)
    tab.home()
    tab.button('模组工坊')
    tab.button('自建卡牌')
    tab.expect('保存卡牌')
    page.get_by_text('效果 · 0', exact=True).first.click(force=True)
    tab.button('高级编辑器')
    tab.expect('部署时选择')
    tab.type_text('前线扩建')
    tab.expect('每有一个前线友军')
    find(page, '前线扩建').click(force=True)
    tab.expect('单位数')
    tab.button('规则文本')
    tab.expect('效果预览')
    program = (ROOT / 'docs/examples/buoy.json').read_text()

    def replace(text):
        box = page.get_by_role('textbox').last
        box.click(force=True)
        page.wait_for_timeout(350)
        page.keyboard.press('Control+a')
        page.keyboard.insert_text(text)
        page.wait_for_timeout(400)

    replace(program.replace('"cap": 4', '"cap": 4, "script": 1'))
    tab.expect('定位错误')
    assert not page.get_by_role('button', name='应用', exact=True).first.is_enabled()
    tab.button('定位错误')
    replace(program)
    tab.expect('定向射击')
    tab.button('整理格式')
    tab.expect('定向射击')
    tab.capture('rule-source')
    tab.button('应用')
    tab.button('规则试算')
    tab.expect('你可以操作双方')
    tab.button('执行一步')
    tab.expect('条件不满足')
    tab.expect('航标')
    tab.capture('rule-trial')
    tab.button('撤回上一步')
    tab.expect('你可以操作双方')
    tab.button('重做')
    tab.expect('定向射击')
    tab.button('设置初始场面')
    tab.expect('前线控制')
    tab.button('应用')
    tab.button('执行一步')
    tab.expect('条件不满足')
    tab.button('取消')
    tab.button('保存卡牌')
    tab.expect('已将卡牌更改保存到当前模组')
    tab.home()
    tab.button('模组工坊')
    tab.expect('1 个阵营 · 2 张牌')
    tab.button('打开')
    tab.expect('第一军团')
    with page.expect_download() as exported:
        tab.button('导出模组')
    with ZipFile(exported.value.path()) as archive:
        cards = json.loads(archive.read('rules/cards.json'))
        assert len(cards) == 2
        abilities = next(c for c in cards if c['kind'] == 'infantry')['abilities']
        assert abilities[0]['program']['skill'] == '定向射击'
        assert abilities[0]['effects'][0]['amountFrom'] == {
            'metric': 'marks', 'key': '航标', 'cap': 4}
        assert abilities[1]['advanced']['branch'] == 'fallback'
    assert not tab.errors, tab.errors
    print(tab.renderer, 'PASS: template, validation, trial, undo, save, reload and export', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published', action='store_true')
    with start_browser(live=parser.parse_args().published) as (browser, _):
        for renderer in ('wasm', 'js'):
            tab = Tab(browser, renderer)
            try:
                check(tab)
            except Exception:
                print(tab.page.locator('body').aria_snapshot()[:2500], flush=True)
                tab.capture('rules-error')
                raise
            finally:
                tab.context.close()
