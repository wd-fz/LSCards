"""Build a program without typing source. Verify the executed and exported script."""
import argparse
import json
import re
from zipfile import ZipFile

from support import Tab, start_browser


def check(tab):
    p = tab.page
    tab.home()
    tab.button('模组工坊')
    tab.button('自建卡牌')
    tab.expect('保存卡牌')
    p.get_by_text('效果 · 0', exact=True).first.click(force=True)
    tab.button('高级编辑器')
    tab.button('积木')
    tab.expect('积木库')
    tab.capture('blocks-empty')

    def click(label):
        p.get_by_role('button', name=label).first.click(force=True, timeout=18000)
        p.wait_for_timeout(500)

    click('部署')
    click('造成伤害')
    tab.expect('编辑整数')
    tab.capture('blocks-start')
    p.get_by_role('button', name='编辑整数 · 1').first.click(force=True, timeout=8000)
    tab.expect('固定数值')
    field = p.get_by_role('textbox', name='固定数值').last
    field.click(force=True, timeout=8000)
    p.wait_for_timeout(350)
    p.keyboard.press('Control+a')
    p.keyboard.insert_text('4')
    tab.button('设为')
    tab.expect('编辑整数 · 4')

    # The desktop palette offers typed expressions as well as statements.
    # Drag a real operation over the existing amount, preserving that value.
    tab.button('参数')
    tab.button('运算')

    def center(name):
        box = p.get_by_role('button', name=name).first.bounding_box(timeout=10000)
        return box['x'] + box['width'] / 2, box['y'] + box['height'] / 2

    x, y = center(re.compile(r'A\s*\+\s*B'))
    p.mouse.move(x, y)
    p.mouse.down()
    try:
        p.mouse.move(x + 38, y, steps=2)
        p.mouse.move(*center('编辑整数 · 4'), steps=8)
        p.wait_for_timeout(180)
    finally:
        p.mouse.up()
    tab.expect('4 + 1')
    tab.capture('blocks-arithmetic')
    click('撤销')
    tab.expect('damage(enemyHQ, 4)')
    click('撤销')
    tab.expect('编辑整数 · 1')
    click('重做')
    tab.expect('编辑整数 · 4')
    tab.expect('已通过')
    tab.capture('blocks-shot')
    tab.button('试算')
    tab.button('执行一步')
    tab.expect('damage → [#2, 4]')
    tab.capture('blocks-trial')
    tab.button('取消')
    tab.button('代码')
    tab.expect('damage(enemyHQ, 4)')
    tab.button('积木')
    tab.expect('编辑整数 · 4')
    tab.button('应用')
    tab.expect('卡牌脚本')
    tab.button('打开代码')
    tab.button('积木')
    tab.expect('编辑整数 · 4')
    p.set_viewport_size({'width': 390, 'height': 844})
    tab.expect('积木库')
    tab.capture('blocks-mobile')
    tab.button('积木库')
    tab.expect('搜索名称或作用')
    tab.button('资源')
    click('抽牌')
    tab.expect('编辑整数 · 1')
    tab.capture('blocks-draw')
    p.set_viewport_size({'width': 1280, 'height': 800})
    tab.button('应用')
    tab.button('保存卡牌')
    tab.expect('已将卡牌更改保存到当前模组')
    tab.home()
    tab.button('模组工坊')
    tab.expect('1 个阵营 · 2 张牌')
    tab.button('打开')
    with p.expect_download() as exported:
        tab.button('导出模组')
    with ZipFile(exported.value.path()) as archive:
        cards = json.loads(archive.read('rules/cards.json'))
        card = next(c for c in cards if c['kind'] == 'infantry')
        assert card['script'].strip() == 'on deploy {\n  damage(enemyHQ, 4);\n  draw(me, 1);\n}', card
    assert not tab.errors, tab.errors
    print(tab.renderer, 'PASS: visual authoring, dragged arithmetic, undo/redo, trial, source, save, reload and mod export', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published', action='store_true')
    with start_browser(live=parser.parse_args().published) as (browser, _):
        for renderer in ('wasm', 'js'):
            tab = Tab(browser, renderer)
            try:
                check(tab)
            except Exception:
                print(tab.page.locator('body').aria_snapshot()[:3300], flush=True)
                tab.capture('blocks-error')
                raise
            finally:
                tab.context.close()
