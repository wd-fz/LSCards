"""Compare two fuel orders in one match, then destroy slots in a playable fork."""
import argparse

from conversion import find
from supply import drag
from support import ROOT, Tab, start_browser


def verify(tab):
    page = tab.page
    tab.home()

    def tap(label):
        find(page, label).click(force=True)
        page.wait_for_timeout(640)

    def seek(turn, first, step):
        tap(f'第 {turn} 回合 · {first}')
        tab.expect(f'{first} / 108')
        for index in range(first + 1, step + 1):
            tap('下一步')
            tab.expect(f'{index} / 108')

    tap('战斗记录')
    tap('导入回放')
    tab.type_text((ROOT / 'docs/replays/v1.10.0.txt').read_text().strip())
    tap('确认')
    tab.expect('/ 108')
    seek(3, 5, 5)
    tab.expect('指挥点 2/2')
    tab.expect('沙漠油车队')
    tap('下一步')
    tab.expect('指挥点 4/2')
    tab.capture('extra')
    tap('下一步')
    tab.expect('指挥点 1/2')
    tab.expect('火星摩托营')
    seek(17, 50, 53)
    tab.expect('指挥点 3/11')
    tab.capture('drill')
    seek(21, 68, 68)
    tab.expect('指挥点 11/11')
    tap('切换视角')
    seek(26, 93, 98)
    tab.expect('指挥点 2/12')
    tab.expect('沙漠油车队')
    tap('下一步')
    tab.expect('指挥点 4/12')
    tab.capture('under')
    print(tab.renderer, 'fuel 2/2 -> 4/2 -> 1/2, 2/12 -> 4/12, mixed slots passed', flush=True)

    seek(20, 64, 65)
    tap('接手此步')
    tap('接手乙方')
    tab.expect('指挥点 7/12')
    tab.expect('指挥点 9/10')
    drag(page, '炸毁高架桥.*5 费')
    tab.expect('指挥点 7/10')
    tab.expect('指挥点 4/10')
    tab.capture('demolished')
    tap('战报')
    tab.expect('指挥点槽 −2')
    tab.capture('loss')
    print(tab.renderer, 'demolition 7/12 -> 7/10 and journal -2 passed', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published', action='store_true')
    with start_browser(live=parser.parse_args().published) as (browser, _):
        for renderer in ('wasm', 'js'):
            tab = Tab(browser, renderer)
            try:
                tab.page.set_default_timeout(15000)
                verify(tab)
                assert not tab.errors, tab.errors
            except Exception:
                tab.capture('error')
                raise
            finally:
                tab.context.close()
