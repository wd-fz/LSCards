"""Release smoke. Local TLS by default. No Cloudflare credentials or invitations in logs.

Run from the repository root after flutter build web --wasm and npm run dev.
Set LSCARDS_PUBLISHED=1 to use the live Pages site and WSS with normal TLS.
Needs Python 3.11+, playwright, openssl, and Chromium or Google Chrome.
"""
import asyncio
import base64
from contextlib import contextmanager, nullcontext
from functools import partial
import hashlib
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import shutil
import socket
import ssl
import subprocess as sp
import tempfile
import threading
import time

from playwright.sync_api import sync_playwright

HOST = 'cards.wd-fz.org'
API = 'lscards-api.wd-fz.org'
WORKER_PORT = int(os.environ.get('WORKER_PORT', '8787'))


class Files(SimpleHTTPRequestHandler):
    def log_message(self, *_):
        pass


async def forward(reader, writer):
    try:
        while data := await reader.read(65536):
            writer.write(data)
            await writer.drain()
    except ConnectionError:
        pass
    finally:
        writer.close()


async def local_wss(reader, writer):
    # Terminate only the disposable test certificate. The upgrade and all WS
    # frames pass unchanged to the real workerd listener on the test machine.
    try:
        req = await asyncio.wait_for(reader.readuntil(b'\r\n\r\n'), 5)
        src, dst = await asyncio.open_connection('127.0.0.1', WORKER_PORT)
        dst.write(req.replace(API.encode(), f'127.0.0.1:{WORKER_PORT}'.encode()))
        await asyncio.gather(forward(reader, dst), forward(src, writer))
    except (ConnectionError, TimeoutError, asyncio.IncompleteReadError):
        writer.close()


@contextmanager
def local_servers(tmp):
    cert, key = tmp / 'test.pem', tmp / 'key.pem'
    sp.run(['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '1',
            '-keyout', key, '-out', cert, '-subj', '/CN=localhost', '-addext',
            f'subjectAltName=IP:127.0.0.1,DNS:{HOST},DNS:{API}'],
           check=True, stderr=sp.DEVNULL)
    pub = sp.check_output(['openssl', 'x509', '-in', cert, '-noout', '-pubkey'])
    spki = sp.check_output(['openssl', 'pkey', '-pubin', '-outform', 'der'], input=pub)
    pin = base64.b64encode(hashlib.sha256(spki).digest()).decode()
    tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    tls.load_cert_chain(cert, key)
    api = socket.socket()
    api.bind(('127.0.0.1', 0))
    api_port = api.getsockname()[1]
    loop = asyncio.new_event_loop()
    server = loop.run_until_complete(asyncio.start_server(local_wss, sock=api, ssl=tls))
    worker = threading.Thread(target=loop.run_forever, daemon=True)
    worker.start()
    web = ThreadingHTTPServer(('127.0.0.1', 0),
                              partial(Files, directory=Path('build/web').resolve()))
    web.socket = tls.wrap_socket(web.socket, server_side=True)
    site = threading.Thread(target=web.serve_forever, daemon=True)
    site.start()
    args = ['--no-proxy-server', f'--ignore-certificate-errors-spki-list={pin}',
            '--host-resolver-rules='
            f'MAP {HOST} 127.0.0.1:{web.server_port},MAP {API} 127.0.0.1:{api_port}']
    try:
        yield args, [str(cert), str(api_port)]
    finally:
        web.shutdown()
        web.server_close()
        loop.call_soon_threadsafe(server.close)
        loop.call_soon_threadsafe(loop.stop)
        worker.join()
        loop.close()


def run_browser(browser, executable, args, renderer):
    context = browser.new_context(viewport={'width': 1280, 'height': 800}, locale='zh-CN')
    page = context.new_page()
    page.set_default_timeout(22000)
    assets, events, errors, sockets = [], [], [], []
    lineups = {}
    page.on('pageerror', lambda _: errors.append('pageerror'))
    page.on('response', lambda r: assets.append(r.url.split('/')[-1].split('?')[0]))

    def receive(payload):
        if payload == 'pong':
            return
        msg = json.loads(payload)
        if msg['t'] == 'error':
            errors.append(msg['code'])
        if msg['t'] == 'sync':
            lineups[msg['round']] = msg['setup']['b']['faction']
        events.append((msg['t'], msg.get('round'),
                       msg.get('head', {}).get('hash') if msg.get('head') else
                       msg.get('after', {}).get('hash')))

    def connect(ws):
        assert ws.url.startswith(f'wss://{API}/v1/rooms/')
        sockets.append(ws)
        ws.on('framereceived', receive)

    page.on('websocket', connect)
    if renderer == 'js':
        page.add_init_script("""const validate = WebAssembly.validate;
          WebAssembly.validate = function(bytes,...args) {
            if (bytes.length < 70) return false;
            return validate.call(WebAssembly,bytes,...args);
          };""")
    output = os.environ.get('SCREEN_DIR')

    def shot(label):
        if output:
            Path(output).mkdir(parents=True, exist_ok=True)
            page.screenshot(path=Path(output) / f'{renderer}-{label}.png')

    def wait_for(condition, label, seconds=20):
        end = time.monotonic() + seconds
        while not condition():
            if errors or time.monotonic() >= end:
                raise AssertionError(f'{label}, errors {errors}, '
                                     f'last events {[x[0] for x in events[-6:]]}')
            page.wait_for_timeout(150)

    def click(label):
        page.get_by_role('button', name=label, exact=True).first.click(force=True)
        page.wait_for_timeout(700)

    def text(label):
        return page.get_by_text(label, exact=True).first

    def home():
        page.goto(f'https://{HOST}/')
        page.wait_for_function("() => !document.getElementById('load')", timeout=65000)
        page.wait_for_timeout(750)
        page.evaluate("()=>document.querySelector('flt-semantics-placeholder')?.click()")
        page.wait_for_timeout(1000)
        click('好友联机')
        assert '局域网' not in page.locator('body').aria_snapshot()

    peer = sp.Popen([str(executable), *args], stdin=sp.PIPE, stdout=sp.PIPE, text=True)

    def command(action):
        print(renderer, action, flush=True)
        peer.stdin.write(action + '\n')
        peer.stdin.flush()
        return json.loads(peer.stdout.readline())

    try:
        code = peer.stdout.readline().strip()
        assert len(code) == 10
        home()
        assert ('main.dart.wasm' if renderer == 'wasm' else 'main.dart.js') in assets
        assert not sockets
        shot('hub')
        page.get_by_role('textbox').first.click(force=True)
        page.keyboard.insert_text(code)
        page.wait_for_timeout(550)
        click('加入房间')
        wait_for(lambda: any(e[0]=='lobby' for e in events), 'lobby')
        page.wait_for_timeout(800)
        shot('lobby')
        click('准备')
        wait_for(lambda: sum(e[0]=='lobby' for e in events) >= 2, 'ready')
        state = command('start')
        wait_for(lambda: ('live', 1, state['hash']) in events, 'live')
        page.wait_for_timeout(1100)
        shot('hand')
        # Both can confirm immediately. Always exercise second-seat-first,
        # regardless of which platform won the coin toss.
        native_first = state['active'] == 'a'
        if not native_first:
            state = command('act')
            assert state['seq'] == 0
        click('保留全部')
        if native_first:
            wait_for(lambda: '起手已确认' in page.locator('body').aria_snapshot(), 'locked')
            assert not any(e[0] == 'commit' for e in events)
            state = command('act')
        wait_for(lambda: sum(e[0]=='commit' for e in events) == 2, 'both mulligans')
        while state['seq'] < 2:
            state = command('ready')
        assert state['seq'] == 2
        if state['active'] == 'a':
            state = command('act')
        wait_for(lambda: ('commit', 1, state['hash']) in events, 'active turn')
        page.wait_for_timeout(1300)
        shot('battle')
        click('结束回合')
        wait_for(lambda: sum(e[0]=='commit' for e in events) > state['seq'], 'turn end')
        state = command('ready')
        assert state['active'] == 'a' and ('commit',1,state['hash']) in events
        events.clear()
        # Reload destroys the original JS/Wasm process. A fresh client must
        # read its stored seat and verify the complete confirmed action prefix.
        home()
        click('重连')
        wait_for(lambda: ('live', 1, state['hash']) in events, 'resume')
        page.wait_for_timeout(1100)
        shot('rejoined')
        click('对局菜单')
        click('认输')
        click('确认')
        finished = command('finished')
        wait_for(lambda: ('commit', 1, finished['hash']) in events, 'concede')
        text('战败').wait_for()
        shot('defeat')
        click('更换卡组')
        page.get_by_text('岩岭军团 · 初始').last.click(force=True)
        page.wait_for_timeout(700)
        click('再来一局')
        rematch = command('again')
        wait_for(lambda: ('live', 2, rematch['hash']) in events, 'rematch')
        assert lineups == {1: 'tide', 2: 'ridge'}
        result = command('resign')
        wait_for(lambda: ('commit', 2, result['hash']) in events, 'second result')
        text('胜利').wait_for()
        shot('victory')
        click('返回联机大厅')
        click('联机战绩')
        text('1 胜    1 负').wait_for()
        shot('history')
        assert not errors, errors
        assert len(sockets)==2
        print(renderer, 'PASS • WSS, resume, both outcomes, deck change, rematch and separate history', flush=True)
    except Exception:
        shot('failure')
        if output:
            Path(output, f'{renderer}-failure.txt').write_text(
                page.locator('body').aria_snapshot().replace(code, '[invite]'))
        print(renderer, 'events', [e[0] for e in events[-10:]], 'errors', errors, flush=True)
        raise
    finally:
        context.close()
        if peer.poll() is None:
            peer.stdin.close()
            try:
                peer.wait(timeout=4)
            except sp.TimeoutExpired:
                peer.terminate()
                peer.wait(timeout=4)


def main():
    executable = os.environ.get('CHROME_EXECUTABLE') or shutil.which('chromium') or shutil.which('google-chrome')
    with tempfile.TemporaryDirectory() as directory:
        tmp = Path(directory)
        native = Path(os.environ.get('NATIVE_PEER', tmp / 'peer'))
        if not native.exists():
            sp.run(['dart', 'compile', 'exe', 'tool/friend_peer.dart', '-o', native], check=True)
        live = os.environ.get('LSCARDS_PUBLISHED') == '1'
        endpoints = nullcontext(([], [])) if live else local_servers(tmp)
        with endpoints as (flags, args), sync_playwright() as play:
            browser = play.chromium.launch(headless=True, executable_path=executable, args=[
                '--disable-dev-shm-usage', '--enable-unsafe-swiftshader',
                '--disable-background-timer-throttling', *flags])
            try:
                for renderer in os.environ.get('RENDERERS', 'wasm js').split():
                    run_browser(browser, native, args, renderer)
            finally:
                browser.close()


if __name__ == '__main__':
    main()
