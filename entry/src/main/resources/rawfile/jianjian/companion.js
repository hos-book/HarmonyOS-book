'use strict';

// Sleepy Cat supplies an authored sleep cycle, hover attention and tap-to-wake.
rive.RuntimeLoader.setWasmUrl('rive.wasm');
rive.RuntimeLoader.setWasmFallbackUrl(null);

const canvas = document.getElementById('companion');
let state = { running: false, reacting: false, expression: -1, dragging: false };
const machine = 'cat_controller';
let hover;
let wake;
let lookX = 48;
let lookY = 56;
let disposed = false;

const player = new rive.Rive({
  src: 'cat.riv',
  artboard: 'Artboard',
  stateMachines: machine,
  canvas,
  autoplay: false,
  isTouchScrollEnabled: true,
  layout: new rive.Layout({ fit: rive.Fit.Contain, alignment: rive.Alignment.Center }),
  onLoad: () => {
    const inputs = player.stateMachineInputs(machine);
    hover = inputs.find(input => input.name === 'is_hovering');
    wake = inputs.find(input => input.name === 'tap_wake');
    player.resizeDrawingSurfaceToCanvas();
    applyState(false, false);
  }
});

function applyLook() {
  if (!hover || disposed || !state.running) return;
  // Page touches and dragging use the artwork's authored hover response.
  hover.value = state.playing || state.dragging || (state.reacting && state.expression !== 3) || lookX !== 48 || lookY !== 56;
}

function applyState(startedDragging, startedReacting) {
  if (!hover || disposed) return;
  if (state.running) {
    player.play(machine);
    player.startRendering();
    if (startedDragging || (startedReacting && state.expression !== 3)) {
      wake.fire();
    }
    applyLook();
  } else {
    hover.value = false;
    lookX = 48;
    lookY = 56;
    player.pause(machine);
    player.stopRendering();
  }
}

window.jianjian = {
  update(running, reacting, expression, dragging, playing) {
    const startedDragging = dragging && !state.dragging;
    const startedReacting = reacting && (!state.reacting || state.expression !== expression);
    state = { running, reacting, expression, dragging, playing };
    const poses = { 10: 'scaleY(.88)', 11: 'rotate(-9deg)', 12: 'rotate(7deg)', 13: 'scale(1.08)',
      14: 'rotate(-6deg)', 15: 'scaleY(1.08)', 16: 'rotate(4deg)', 17: 'scale(1.08)', 18: 'rotate(8deg)' };
    canvas.style.transform = reacting ? (poses[expression] || 'none') : 'none';
    applyState(startedDragging, startedReacting);
  },
  voice(value) {
    if (!state.reacting && state.running && state.playing) canvas.style.transform = 'scaleY(' + (1 + value * .065) + ')';
  },
  look(x, y) {
    lookX = x;
    lookY = y;
    applyLook();
  },
  dispose() {
    if (disposed) return;
    disposed = true;
    resizeObserver.disconnect();
    player.cleanup();
  }
};

const resizeObserver = new ResizeObserver(() => player.resizeDrawingSurfaceToCanvas());
resizeObserver.observe(canvas);
window.addEventListener('pagehide', () => window.jianjian.dispose(), { once: true });
