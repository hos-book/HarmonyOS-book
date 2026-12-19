'use strict';

const canvas = document.getElementById('companion');
// 让运行库按当前屏幕倍率调整画布，保留原图细节。
const view = new JianjianRuntime.MochiView(canvas, { look: 'off', maxPixelRatio: Infinity });
const poses = {
  3: ['害羞', 'Blink'], 7: ['微笑', 'Nod'], 8: ['开心', 'Nod'],
  10: ['笑眼月牙', 'Nod'], 11: ['害羞', 'Shake'], 12: ['得意', 'Read'],
  13: ['鼓腮生气', 'Shake'], 14: ['委屈', 'Tremble'], 15: ['惊讶', 'Gaze'],
  16: ['微笑', 'Read'], 17: ['开心', 'Read'], 18: ['得意', 'Nod']
};
let model;
let disposed = false;
let state = { running: false, reacting: false, dragging: false, playing: false };
let level = 0;

function speak() {
  if (!model) return;
  const voice = state.playing && !state.dragging && !state.reacting ? level : 0;
  model.setParameter('ParamMouthOpenY', voice);
  model.setParameter('ParamVoice', voice);
  model.setParameter('ParamArticulation', voice > 0 ? 1 : 0);
  model.setParameter('ParamVowelA', voice * voice);
  model.setParameter('ParamVowelO', voice * (1 - voice) * 2);
  model.setParameter('ParamInflect', voice * 0.5);
}

function applyPose() {
  if (!model) return;
  if (!state.running) {
    view.stop();
    return;
  }
  view.start();
  model.stopMotions();
  speak();
  if (state.dragging || state.reacting) {
    const [expression, motion] = state.dragging ? poses[15] : (poses[state.expression] || poses[7]);
    model.setExpression(expression);
    model.startMotion(motion, 0);
  } else {
    model.clearExpression();
  }
}

window.jianjian = {
  update(running, reacting, expression, dragging, playing) {
    state = { running, reacting, expression, dragging, playing };
    if (!playing || !running) level = 0;
    applyPose();
  },
  voice(value) {
    level = value;
    speak();
  },
  look(x, y) {
    if (!model || !state.running) return;
    model.setParameter('ParamEyeBallX', Math.max(-0.72, Math.min(0.72, (x - 48) / 110)));
    model.setParameter('ParamEyeBallY', Math.max(-0.5, Math.min(0.5, (56 - y) / 130)));
  },
  dispose() {
    if (disposed) return;
    disposed = true;
    view.dispose();
  }
};
window.addEventListener('pagehide', () => window.jianjian.dispose(), { once: true });
view.load(new URL('crimson.zip', document.baseURI)).then(item => {
  model = item;
  animateBrows(view, model, canvas);
  // 待机动作里的发声曲线为零，交由播放器的实时电平驱动。
  for (const id of ['ParamVoice', 'ParamArticulation', 'ParamVowelA', 'ParamVowelO', 'ParamInflect']) {
    model.setIdleWeight(id, 0);
  }
  applyPose();
});
