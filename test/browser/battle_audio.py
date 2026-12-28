"""Exercise the final shot, result timing and Web Audio on both web clients.

Run after a release build from the repository root. --published tests the live
Pages site instead. Use --rounds 3 to compare the first shot with repeat plays.
All storage and probes belong to a fresh context.
"""
import argparse

from support import Tab, start_browser


# Tap the destination in parallel on the audio thread. A main-thread timer
# can miss a whole cue when the software renderer paints its first frame.
PROBE = """
window.battleMix = {peak: 0, buffers: 0, ready: false};
const processor = `
class OutputMeter extends AudioWorkletProcessor {
  process(inputs) {
    const data = inputs[0]?.[0];
    if (data) {
      let peak = 0;
      for (const v of data) peak = Math.max(peak, Math.abs(v));
      if (peak > .0001) this.port.postMessage(peak);
    }
    return true;
  }
}
registerProcessor('output-meter', OutputMeter);
`;
const connectOutput = AudioNode.prototype.connect;
AudioNode.prototype.connect = function(sink, ...args) {
  const result = connectOutput.call(this, sink, ...args);
  if (sink instanceof AudioDestinationNode) {
    const context = this.context;
    const url = URL.createObjectURL(new Blob([processor], {type: 'text/javascript'}));
    battleMix.ready = false;
    context.audioWorklet.addModule(url).then(() => {
      const meter = new AudioWorkletNode(context, 'output-meter', {
        numberOfInputs: 1, numberOfOutputs: 0
      });
      meter.port.onmessage = event => {
        battleMix.peak = Math.max(battleMix.peak, event.data);
        battleMix.buffers++;
      };
      connectOutput.call(this, meter);
      battleMix.ready = true;
    }).finally(() => URL.revokeObjectURL(url));
  }
  return result;
};
"""


# Start a fresh observer immediately before each shot. Look for the labels
# delivered to assistive technology even if the drag itself takes several
# frames on a software renderer. Neither sampling nor assertions assume a
# particular duration. Avoid innerText, which may force synchronous layout.
WATCH_SHOT = """
() => {
  const shot = window.shot = {frames: 0, maxGap: 0};
  const tick = () => {
    if (shot.end !== undefined) return;
    const now = performance.now();
    shot.maxGap = Math.max(shot.maxGap, Math.round(now - shot.last));
    shot.last = now;
    shot.frames++;
    requestAnimationFrame(tick);
  };
  const watch = new MutationObserver(() => {
    for (const node of document.querySelectorAll('flt-semantics')) {
      const label = (node.getAttribute('aria-label') || node.textContent || '').trim();
      // Training may merge the caption with an entire row of field stats.
      if (label.includes('最后一击') && shot.start === undefined) {
        shot.start = shot.last = performance.now();
        requestAnimationFrame(tick);
      }
      if (label === '训练完成') {
        shot.end = performance.now();
        watch.disconnect();
        return;
      }
    }
  });
  watch.observe(document, {subtree:true, childList:true, attributes:true, characterData:true});
}
"""


def run(tab, rounds=1):
    page = tab.page
    page.add_init_script(PROBE)
    tab.home()

    def center(label):
        box = page.get_by_role('button', name=label).first.bounding_box()
        return box['x'] + box['width'] / 2, box['y'] + box['height'] / 2

    for index in range(rounds):
        if index:
            tab.button('返回训练')
        else:
            page.get_by_role('button', name='战术训练').first.click(force=True, timeout=60000)
        tab.expect('越过哨线')
        page.get_by_role('button', name='越过哨线').first.click(force=True, timeout=60000)
        tab.expect('岬角岸炮')
        page.wait_for_timeout(900)
        if index == 0:
            tab.capture('before-artillery')
        tab.wait(lambda: page.evaluate('battleMix.ready'), 'Web Audio meter')
        page.evaluate('() => {battleMix.peak = 0; battleMix.buffers = 0;}')
        page.evaluate(WATCH_SHOT)
        page.mouse.move(*center('岬角岸炮'))
        page.mouse.down()
        page.mouse.move(*center('赤石要塞'), steps=12)
        page.wait_for_timeout(180)
        page.mouse.up()
        tab.expect('训练完成')
        tab.wait(lambda: page.evaluate('battleMix.peak > .001'), 'Web Audio output')
        shot = page.evaluate('window.shot')
        assert 'start' in shot and 'end' in shot, shot
        assert shot['frames'] > 0 and shot['start'] < shot['end'], shot
        longest = max(shot['maxGap'], round(shot['end'] - shot['last']))
        if index == 0:
            tab.capture('after-artillery')
        assert not tab.errors, tab.errors
        print(tab.renderer, 'round', index + 1, 'impact before result',
              round(shot['end'] - shot['start']), 'ms, frames', shot['frames'],
              'longest frame gap', longest, 'ms, audio', page.evaluate('battleMix'),
              flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published', action='store_true')
    parser.add_argument('--rounds', type=int, choices=range(1, 11), default=1)
    args = parser.parse_args()
    with start_browser(live=args.published) as (browser, _):
        for renderer in ('wasm', 'js'):
            tab = Tab(browser, renderer)
            try:
                run(tab, args.rounds)
            finally:
                tab.context.close()
