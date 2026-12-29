"""Author and execute source code and a shared keyword in both web clients."""
import argparse
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile

from support import Tab, start_browser


SOURCE = '''fn 倍增(n: int): int {
  return max(1, n * 2);
}

on deploy {
  let 脉冲 = 倍增(2);
  trace(脉冲);
  add(me, "频率", 脉冲);
  for u in enemies {
    if u.attack >= 2 { damage(u, 1); }
  }
}'''
WORD = 'on entry { return level; }'


def check(tab):
    p = tab.page
    tab.home()
    tab.button('模组工坊')
    tab.button('自建卡牌')
    tab.expect('保存卡牌')
    p.get_by_text('效果 · 0', exact=True).first.click(force=True)
    tab.button('高级编辑器')
    tab.expect('编程参考')

    def replace(text, i=0):
        # Flutter may keep its hidden native IME input around after closing
        # a popup. Only the on-screen semantics fields are user controls.
        fields = []
        for control in p.get_by_role('textbox').all():
            rect = control.bounding_box()
            if (rect and rect['width'] > 60 and rect['height'] > 8
                    and 0 <= rect['x'] < 1280 and 0 <= rect['y'] < 800):
                fields.append(control)
        fields[i].click(force=True)
        p.wait_for_timeout(350)
        p.keyboard.press('Control+a')
        p.keyboard.insert_text(text)
        p.wait_for_timeout(420)

    replace('on deploy {\n  damage(enemyHQ, true);\n}')
    tab.expect('2:')
    assert not p.get_by_role('button', name='应用', exact=True).first.is_enabled()
    replace(SOURCE)
    tab.expect('已通过')
    tab.capture('studio')
    tab.button('试算')
    tab.button('执行一步')
    tab.expect('trace → 4')
    tab.capture('studio-trace')
    tab.button('取消')
    tab.button('脚本文件')
    with p.expect_download() as saved:
        p.get_by_role('menuitem', name='导出脚本 · .ls', exact=True).first.click(force=True)
    assert saved.value.suggested_filename.endswith('.ls')
    assert saved.value.path().read_text() == SOURCE
    p.wait_for_timeout(500)
    replace('on deploy {}')
    with TemporaryDirectory() as tmp:
        path = Path(tmp) / 'radio.ls'
        path.write_text(SOURCE)
        tab.button('脚本文件')
        p.once('filechooser', lambda dialog: dialog.set_files(path))
        p.get_by_role('menuitem', name='导入脚本', exact=True).first.click(force=True)
        tab.button('替换')
    tab.expect('已通过')
    tab.button('应用')
    tab.expect('卡牌脚本')
    tab.button('词条库')
    tab.button('新建词条')
    tab.expect('显示名称')
    replace('潮升')
    replace('surge', 1)
    replace('4', 2)
    replace('入场获得 {n} 防御。', 3)
    tab.button('编写脚本')
    replace(WORD)
    tab.expect('已通过')
    tab.button('应用')
    tab.button('创建词条')
    tab.button('绑定')
    # While hovered, Chrome may repeat the tooltip as part of the name.
    p.get_by_role('button', name='增加一层').first.click(force=True)
    tab.expect('入场获得 2 防御')
    tab.capture('studio-words')
    tab.button('应用到草稿')
    tab.button('保存卡牌')
    tab.expect('已将卡牌更改保存到当前模组')
    tab.home()
    tab.button('模组工坊')
    tab.expect('1 个阵营 · 2 张牌')
    tab.button('打开')
    tab.button('词条库')
    tab.expect('潮升')
    tab.expect('1 张牌引用')
    tab.button('分配卡牌')
    tab.expect('应用分配')
    tab.capture('studio-bindings')
    tab.button('取消')
    tab.button('取消')
    with p.expect_download() as exported:
        tab.button('导出模组')
    with ZipFile(exported.value.path()) as archive:
        assert json.loads(archive.read('manifest.json'))['engine'] == 2
        cards = json.loads(archive.read('rules/cards.json'))
        assert len(cards) == 2
        c = next(c for c in cards if c['kind'] == 'infantry')
        assert c['script'] == SOURCE
        assert c['keywords'] == {'surge': 2}
        words = json.loads(archive.read('rules/keywords.json'))
        assert len(words) == 1 and words[0] == {
            'id': 'surge', 'name': '潮升', 'maxStacks': 4,
            'description': '入场获得 {n} 防御。', 'source': WORD}
    assert not tab.errors, tab.errors
    print(tab.renderer, 'PASS: card script, diagnostics, trace, UTF-8, shared keyword, reload and export',
          flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published', action='store_true')
    with start_browser(live=parser.parse_args().published) as (browser, _):
        for renderer in ('wasm', 'js'):
            tab = Tab(browser, renderer)
            try:
                check(tab)
            except Exception:
                print(tab.page.locator('body').aria_snapshot()[:3500], flush=True)
                tab.capture('studio-error')
                raise
            finally:
                tab.context.close()
