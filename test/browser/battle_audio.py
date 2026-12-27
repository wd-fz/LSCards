"""Play a training mission with Wasm and the JS fallback, measuring Web Audio.

Run after a release build from the repository root. --published tests the live
Pages site instead. All storage and audio probes belong to a fresh context.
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


def run(tab):
    page = tab.page
    page.add_init_script(PROBE)
    tab.home()

    def center(label):
        box = page.get_by_role('button', name=label).first.bounding_box()
        return box['x'] + box['width'] / 2, box['y'] + box['height'] / 2

    for label in ('战术训练', '越过哨线'):
        page.get_by_role('button', name=label).first.click(force=True, timeout=60000)
        page.wait_for_timeout(1000)

    tab.expect('岬角岸炮')
    tab.capture('before-artillery')
    tab.wait(lambda: page.evaluate('battleMix.ready'), 'Web Audio meter')
    page.evaluate('() => {battleMix.peak = 0; battleMix.buffers = 0;}')
    page.mouse.move(*center('岬角岸炮'))
    page.mouse.down()
    page.mouse.move(*center('赤石要塞'), steps=12)
    page.wait_for_timeout(180)
    page.mouse.up()
    tab.expect('训练完成')
    tab.wait(lambda: page.evaluate('battleMix.peak > .001'), 'Web Audio output')
    tab.capture('after-artillery')
    assert not tab.errors, tab.errors
    print(tab.renderer, page.evaluate('battleMix'))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published', action='store_true')
    with start_browser(live=parser.parse_args().published) as (browser, _):
        for renderer in ('wasm', 'js'):
            tab = Tab(browser, renderer)
            try:
                run(tab)
            finally:
                tab.context.close()
