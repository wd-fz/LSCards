"""Round-trip a workshop crest using a clean Wasm and JavaScript profile."""
import argparse
import struct
from zipfile import ZipFile

from support import ROOT, Tab, start_browser


def run(browser, renderer):
    tab = Tab(browser, renderer)
    page = tab.page
    try:
        tab.home()
        assert page.title() == 'LSCards', page.title()
        tab.button('模组工坊')
        tab.button('自建阵营')
        tab.expect('阵营图标')
        page.once('filechooser', lambda chooser: chooser.set_files(
            ROOT / 'web/icons/Icon-512.png'))
        tab.button('上传阵营图标')
        tab.expect('恢复默认图标')
        tab.capture('crest')
        tab.button('保存')
        tab.expect('模组概览')
        with page.expect_download() as export:
            tab.button('导出模组')
        with ZipFile(export.value.path()) as archive:
            icon = archive.read('assets/insignia/faction.png')
            assert icon[:8] == b'\x89PNG\r\n\x1a\n'
            assert struct.unpack_from('>II', icon, 16) == (256, 256)
        tab.home()
        tab.button('模组工坊')
        tab.expect('第一军团')
        tab.button('自建卡牌')
        tab.expect('保存卡牌')
        tab.expect('第一军团')
        tab.button('保存卡牌')
        tab.expect('已将卡牌更改保存到当前模组')
        tab.capture('card')
        assert not tab.errors, tab.errors
        print(renderer, 'LSCards title, faction creation, 256px crest, mod export, reload and card save passed')
    except Exception:
        tab.capture('workshop-failure')
        raise
    finally:
        tab.context.close()


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--published', action='store_true')
    with start_browser(live=parser.parse_args().published) as (browser, _):
        for renderer in ('wasm', 'js'):
            run(browser, renderer)
