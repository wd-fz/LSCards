"""UI-driven release checks with isolated browser contexts and real sockets."""
from contextlib import contextmanager, nullcontext
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
import time

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]
ARCHIVES = ROOT / '.dart_tool/test-archives'
sys.path.insert(0, str(ROOT / 'tool'))
from test_web_pair import API, HOST, local_servers


class Tab:
    def __init__(self, browser, renderer):
        self.renderer = renderer
        self.context = browser.new_context(
            viewport={'width': 1280, 'height': 800}, locale='zh-CN')
        self.page = p = self.context.new_page()
        self.assets, self.events, self.errors = [], [], []
        p.set_default_timeout(45000)
        p.on('response', lambda res: self.assets.append(res.url.split('/')[-1].split('?')[0]))
        p.on('pageerror', lambda _: self.errors.append('pageerror'))
        p.on('websocket', self.connected)
        if renderer == 'js':
            p.add_init_script("""const validate=WebAssembly.validate;
              WebAssembly.validate = function(bytes,...args) {
                if (bytes.length < 70) return false;
                return validate.call(WebAssembly,bytes,...args);
              };""")

    def connected(self, ws):
        assert ws.url.startswith(f'wss://{API}/v1/rooms/')
        ws.on('framereceived', self.observe)

    def observe(self, frame):
        if frame == 'pong':
            return
        message = json.loads(frame)
        kind = message['t']
        if kind == 'error':
            self.errors.append(message['code'])
        head = message.get('head') or message.get('after') or {}
        sequence = message.get('envelope', {}).get('sequence', head.get('sequence'))
        self.events.append((kind, sequence, head.get('hash'), head.get('active')))

    def wait(self, check, label):
        deadline = time.monotonic() + 50
        while not check():
            if time.monotonic() > deadline:
                raise AssertionError(f'{self.renderer}, {label}, {self.errors}, '
                                     f'{[e[0] for e in self.events[-5:]]}')
            self.page.wait_for_timeout(140)

    def expect(self, label):
        self.wait(lambda: label in self.page.locator('body').aria_snapshot(), label)

    def button(self, label):
        self.page.bring_to_front()
        self.page.get_by_role('button', name=label, exact=True).first.click(force=True)
        self.page.wait_for_timeout(900)

    def type_text(self, value):
        self.page.get_by_role('textbox').last.click(force=True)
        self.page.wait_for_timeout(300)
        self.page.keyboard.insert_text(value)
        self.page.wait_for_timeout(500)

    def open(self, *, reload=False):
        self.page.bring_to_front()
        self.assets.clear()
        if reload:
            self.page.reload(timeout=75000)
        else:
            self.page.goto(f'https://{HOST}/', timeout=75000)
        self.page.wait_for_function("() => !document.getElementById('load')", timeout=90000)
        self.page.wait_for_timeout(850)
        self.page.evaluate("()=>document.querySelector('flt-semantics-placeholder')?.click()")

    def home(self):
        self.open()
        self.expect('好友联机')
        assert f'main.dart.{self.renderer}' in self.assets

    def join(self, code):
        self.button('好友联机')
        self.type_text(code)
        self.button('加入房间')

    def event(self, kind, sequence):
        def result():
            return next((e for e in reversed(self.events)
                         if e[:2] == (kind, sequence)), None)

        self.wait(result, f'{kind} {sequence}')
        return result()

    def capture(self, name):
        if output := os.environ.get('SCREEN_DIR'):
            Path(output).mkdir(parents=True, exist_ok=True)
            self.page.screenshot(path=Path(output) / f'{self.renderer}-{name}.png')


@contextmanager
def start_browser(live=False):
    chrome = os.environ.get('CHROME_EXECUTABLE') or shutil.which('chromium') or shutil.which('google-chrome')
    with tempfile.TemporaryDirectory() as tmp:
        endpoints = nullcontext(([], [])) if live else local_servers(Path(tmp))
        with endpoints as (flags, args), sync_playwright() as play:
            browser = play.chromium.launch(headless=True, executable_path=chrome, args=[
                '--disable-dev-shm-usage', '--enable-unsafe-swiftshader',
                '--disable-background-timer-throttling', '--disable-renderer-backgrounding', *flags])
            try:
                yield browser, args
            finally:
                browser.close()
