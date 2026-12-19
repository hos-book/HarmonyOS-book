'use strict';

let books = [];
let groups = [];
let current;
let labels, wishes, morning, animation;
const midnight = {
  tones: ['#ffda96','#94f0cc','#a7d3ff','#fec0ac','#e4b6ff','#a2cedb'],
  stars: '#ffecd3', spark: '#ffe1a5', ice: '#a3f0ff', dust: '#ffdf92',
  progress: ['#e99f47','#fff1c1','#ffbd67'], ring: '#f4c77d77', halo: '#f1b66866',
  link: '#cfebff88', activeLink: '#ffdc9bcf', selected: '#ffdc9b99'
};
const sunrise = {
  tones: ['#ad671d','#128475','#247eb0','#ca6c48','#90619f','#437d91'],
  stars: '#ffffff', spark: '#dd9432', ice: '#348ca3', dust: '#c08029',
  progress: ['#b66a19','#ffe39a','#b67522'], ring: '#ae742488', halo: '#ae742451',
  link: '#38798ba8', activeLink: '#b5681bd9', selected: '#a96323cf'
};
let palette = midnight;

function setNight(night) {
  palette = night ? midnight : sunrise;
  document.documentElement.classList.toggle('day', !night);
  if (n) describe(false);
  if (galaxies.open) buildGroups();
}
const $ = selector => document.querySelector(selector);
const stage = $('#universe');
const ctx = $('#sky').getContext('2d');
const scene = new Space.Scene();
const camera = new Space.PerspectiveCamera(45, 1, 1, 9000);
const renderer = new Space.CSS3DRenderer({ element: stage });
const tau = Math.PI * 2;
let n = books.length;
const mod = value => (value % n + n) % n;
const mix = (a,b,t) => a + (b - a) * t;
let w, h, ceiling, room, lens, stars;
let selected = 0, progress = 0;
let drag, lastFrame = 0, time = 0;
const points = new Map();
const jackets = new Map();
const embers = [];
const notes = [$('#title'), $('.meta'), $('#wish')];
let nodes, routes, pageSize = 9, mapWidth, pageStart = 0;

function paint(cover, book) {
  const slot = (book.order * 7 + 4) % 16;
  const pos = k => .52 + k * 98.96 / 3 + '%';
  cover.style.backgroundPosition = pos(slot % 4) + ' ' + pos(Math.floor(slot / 4));
  const title = document.createElement('span');
  title.className = 'type';
  title.textContent = book.title;
  cover.append(title);
  if (book.hasCover) {
    const img = new Image();
    img.alt = '';
    img.decoding = 'async';
    img.onload = () => img.className = 'loaded';
    img.src = 'cover/' + encodeURIComponent(book.id);
    cover.append(img);
  }
}

function makeBook(i) {
  const book = books[i];
  const button = document.createElement('button');
  button.className = 'book';
  button.setAttribute('aria-label', [book.title, book.author, book.percent].join(' · '));
  button.innerHTML = '<span class="binding"><span class="back"></span><span class="paper"></span><span class="paper spine"></span><span class="cover"></span></span>';
  paint(button.querySelector('.cover'), book);
  const object = new Space.CSS3DObject(button);
  scene.add(object);
  button.onclick = () => {
    if (i !== selected) pick(i);
    else {
      const rect = button.querySelector('.cover').getBoundingClientRect();
      const bounds = [rect.left / w, rect.top / h, rect.width / w, rect.height / h];
      location.href = 'open/' + encodeURIComponent(book.id) + '/' + bounds.join('/');
    }
  };
  return {object,button,emphasis: +(i === selected)};
}

function populatePage() {
  pageStart = Math.max(0, Math.min(n - pageSize, Math.floor(selected / pageSize) * pageSize));
  const end = Math.min(n, pageStart + pageSize);
  for (const [i,jacket] of jackets) {
    if (i < pageStart || i >= end) {
      scene.remove(jacket.object);
      jackets.delete(i);
      points.delete(i);
    }
  }
  for (let i = pageStart; i < end; i++) {
    if (jackets.has(i)) continue;
    const jacket = makeBook(i);
    jacket.button.setAttribute('aria-current', i === selected);
    jackets.set(i,jacket);
  }
}

function fitTitle() {
  const title = $('#title');
  title.style.removeProperty('font-size');
  title.classList.remove('twoLines');
  if (title.scrollWidth <= title.clientWidth) return;
  const size = parseFloat(getComputedStyle(title).fontSize);
  const fit = Math.floor(size * title.clientWidth / title.scrollWidth);
  const twoLines = fit < size * .72 && h > 515;
  title.classList.toggle('twoLines', twoLines);
  title.style.fontSize = (twoLines ? size * .68 : Math.max(size * .72, fit)) + 'px';
}

function describe(animate = true) {
  const book = books[selected];
  $('#title').textContent = book.title;
  fitTitle();
  $('#writer').textContent = book.author;
  $('#chapter').textContent = book.chapter;
  $('#percent').textContent = book.percent;
  const messages = palette === midnight ? wishes : morning;
  $('#wish').textContent = messages[book.order % messages.length];
  $('#jump').value = selected + 1;
  $('#index').textContent = (selected + 1).toLocaleString('en-US');
  $('.track').style.setProperty('--at', (n > 1 ? selected / (n - 1) * 100 : 0) + '%');
  jackets.forEach(({button},i) => button.setAttribute('aria-current', i === selected));
  if (!animate) return;
  notes.forEach((element,i) => element.animate(
    [{opacity:0, transform:'translateY(6px)'},{opacity:1, transform:'translateY(0)'}],
    {duration:520, delay: 70 + i * 85, fill:'backwards', easing:'ease-out'}
  ));
}

function pick(index, direct = false) {
  if (!n) return;
  const origin = points.get(selected);
  const next = mod(index);
  if (selected !== next) {
    selected = next;
    if (selected < pageStart || selected >= pageStart + pageSize) populatePage();
    describe();
  }
  if (origin && !direct) scatter(origin.x, origin.y + origin.b * .77, 42);
}

$('#prev').onclick = () => pick(selected - 1);
$('#next').onclick = () => pick(selected + 1);
$('#jump').oninput = e => pick(+e.target.value - 1, true);
document.addEventListener('keydown', event => {
  if (galaxies.open || $('#searchBox').open || event.target === $('#jump')) return;
  if (event.key === 'ArrowLeft' || event.key === 'ArrowRight') {
    event.preventDefault();
    pick(selected + (event.key === 'ArrowLeft' ? -1 : 1));
  }
});

stage.addEventListener('pointerdown', e => {
  if (n && e.button === 0 && e.isPrimary) drag = { x: e.clientX, active: false };
});
stage.addEventListener('pointermove', e => {
  if (!drag || !e.isPrimary) return;
  const dx = e.clientX - drag.x;
  if (!drag.active && Math.abs(dx) > 6) {
    stage.setPointerCapture(e.pointerId);
    stage.classList.add('dragging');
    drag.active = true;
  }
  if (drag.active) scatter(e.clientX, e.clientY, 3);
});
function release(e) {
  if (drag && drag.active) {
    const dx = drag.x - e.clientX;
    if (Math.abs(dx) > Math.min(35, w * .08)) pick(selected + Math.sign(dx) * Math.min(n, pageSize));
    stage.classList.remove('dragging');
  }
  drag = null;
}
stage.addEventListener('pointerup', release);
stage.addEventListener('pointercancel', release);

const dialog = $('#searchBox');
const galaxies = $('#galaxies');
const clusters = $('.clusters');

function buildGroups() {
  clusters.replaceChildren();
  groups.forEach((group, i) => {
    const cluster = document.createElement('button');
    cluster.className = 'cluster';
    cluster.style.setProperty('--tint', palette.tones[i % palette.tones.length]);
    cluster.style.animationDelay = i * 45 + 'ms';
    cluster.setAttribute('aria-current', group === current);
    const halo = document.createElement('span');
    halo.className = 'halo';
    const covers = group.entries.slice(0,3);
    for (const k of [1,2,0]) {
      if (!covers[k]) continue;
      const cover = document.createElement('span');
      cover.className = 'cover';
      paint(cover, covers[k]);
      halo.append(cover);
    }
    const title = document.createElement('strong');
    title.textContent = group.name;
    const count = document.createElement('small');
    count.textContent = labels.count.replace('{n}', group.entries.length.toLocaleString('en-US'));
    cluster.append(halo, title, count);
    cluster.onclick = () => {
      galaxies.close();
      location.href = 'group/' + encodeURIComponent(group.id);
    };
    clusters.append(cluster);
  });
}
$('#groupPicker').onclick = () => {
  buildGroups();
  galaxies.showModal();
};
$('#leave').append($('#close').firstElementChild.cloneNode(true));
$('#leave').onclick = () => galaxies.close();
const results = $('.results');
let matches;
function appendResults() {
  const start = results.childElementCount;
  for (const i of matches.slice(start, start + 24)) {
    const book = books[i];
    const item = document.createElement('button');
    item.className = 'result';
    item.innerHTML = '<span class="mini"><span class="cover"></span></span><span></span><em></em>';
    item.children[1].textContent = book.title;
    const author = document.createElement('small');
    author.textContent = book.author;
    item.children[1].append(author);
    item.lastElementChild.textContent = (i + 1).toLocaleString('en-US');
    item.append($('#next').firstElementChild.cloneNode(true));
    paint(item.querySelector('.cover'), book);
    item.onclick = () => {
      dialog.close();
      pick(i,true);
    };
    results.append(item);
  }
}
function search() {
  const term = $('#query').value.trim().toLowerCase();
  matches = [];
  books.forEach(({title,author},i) => {
    if (title.toLowerCase().includes(term) || author.toLowerCase().includes(term)) matches.push(i);
  });
  results.replaceChildren();
  if (!matches.length) {
    const empty = document.createElement('p');
    empty.className = 'empty';
    empty.textContent = labels.none;
    results.append(empty);
  }
  results.scrollTop = 0;
  appendResults();
}
results.onscroll = () => {
  if (results.scrollTop + results.clientHeight > results.scrollHeight - 180) appendResults();
};
$('#find').onclick = () => {
  $('#query').value = '';
  search();
  dialog.showModal();
};
$('#close').onclick = () => dialog.close();
$('#query').oninput = search;
$('#query').onkeydown = e => {
  if (e.key === 'Enter' && !e.isComposing) results.querySelector('button')?.click();
};

function setLibrary(records, sections, groupId, loading) {
  const lastId = books[selected]?.id;
  const byId = new Map();
  records.forEach(([id, title, author, hasCover, audio, index, read], order) => {
    const chapter = index >= 0 ? (audio ? labels.episode : labels.chapter).replace('{n}', index + 1)
      : (audio ? labels.unplayed : labels.unread);
    const percent = (audio ? labels.listened : labels.read) + ' ' + read + '%';
    byId.set(id, { id, title, author, hasCover, chapter, read, percent, order });
  });
  groups = sections.map(([id,name,...ids]) => ({id, name, entries:ids.map(key => byId.get(key))}));
  current = groups.find(group => group.id === groupId) || groups[0];
  books = current?.entries || [];
  n = books.length;
  selected = Math.max(0, books.findIndex(book => book.id === lastId));
  for (const {object} of jackets.values()) scene.remove(object);
  jackets.clear();
  points.clear();
  document.body.classList.toggle('vacant', n === 0);
  $('#empty').hidden = !!n || loading;
  $('#empty').textContent = records.length ? labels.group_empty : labels.empty;
  $('#groupPicker').disabled = !current;
  $('#shelfName').textContent = current?.name || labels.all;
  $('#jump').max = n;
  $('#jump').disabled = n < 2;
  $('#total').textContent = n.toLocaleString('en-US');
  if (n) describe(lastId !== books[selected].id);
  if (dialog.open) search();
  if (galaxies.open) buildGroups();
  resize();
}

function configure(strings, lines, dayLines) {
  labels = strings;
  wishes = lines;
  morning = dayLines;
  document.title = labels.atlas;
  $('#groupPicker').title = labels.groups;
  for (const id of ['find','prev','next','jump','close','leave']) {
    const label = labels[id === 'leave' ? 'close' : id];
    $('#' + id).title = label;
    $('#' + id).setAttribute('aria-label', label);
  }
  $('#groupsTitle').textContent = labels.groups;
  $('#searchBox').setAttribute('aria-label', labels.find);
  $('#query').placeholder = labels.query;
}
function layout(top, bottom) {
  document.documentElement.style.setProperty('--top', top + 'px');
  document.documentElement.style.setProperty('--foot', bottom + 'px');
  resize();
}

function constellation() {
  const columns = w < 620 ? 3 : w < 1050 ? 4 : 5;
  pageSize = columns * 3;
  mapWidth = Math.min(w / columns * .56, room * .147);
  nodes = [];
  routes = [];
  const shift = columns === 3 ? .032 : .025;
  const rowY = [.182,.49,.796];
  for (let i=0; i<pageSize; i++) {
    const col = i % columns;
    const row = Math.floor(i / columns);
    const x = (col + .5 + .094 * Math.sin(i*17+row*3)) / columns;
    const y = rowY[row] + shift * Math.sin(i*5+row*9+.9);
    nodes.push([x,y]);
    if (col > 0) routes.push([i-1,i]);
    if (row > 0) routes.push([i-columns,i]);
    if (row > 0 && col > 0 && (i+row)%3 === 0) routes.push([i-columns-1,i]);
  }
  const mid = columns + Math.floor(columns / 2);
  [nodes[0],nodes[mid]] = [nodes[mid],nodes[0]];
  routes = routes.map(pair => pair.map(j => j === 0 ? mid : j === mid ? 0 : j));
}

function resize() {
  w = document.body.clientWidth;
  h = document.body.clientHeight;
  if (n) fitTitle();
  ceiling = $('.message').getBoundingClientRect().bottom || $('header').getBoundingClientRect().bottom;
  room = Math.max(1, $('footer').getBoundingClientRect().top - ceiling);
  lens = Math.max(710, w * .95);
  camera.position.z = lens;
  camera.fov = Math.atan(h / 2 / lens) * 360 / Math.PI;
  camera.aspect = w / h;
  camera.updateProjectionMatrix();
  renderer.setSize(w,h);
  const ratio = Math.min(devicePixelRatio, 2);
  ctx.canvas.width = Math.round(w * ratio);
  ctx.canvas.height = Math.round(h * ratio);
  ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
  constellation();
  stage.style.setProperty('--book',mapWidth+'px');
  stage.style.setProperty('--depth',mapWidth*.091+'px');
  populatePage();
  stars = Array.from({length:Math.ceil(w*h/3100)}, () => ({
    x: Math.random() * w, y: Math.random() * h, r: .32 + Math.random() ** 3 * 1.12,
    phase: Math.random() * tau
  }));
}
window.addEventListener('resize',resize);

function arrange(dt) {
  for (const [i,jacket] of jackets.entries()) {
    const {button,object} = jacket;
    jacket.emphasis = mix(jacket.emphasis, +(selected === i), 1 - Math.exp(-dt * .009));
    const e = jacket.emphasis;
    const [nx,ny] = nodes[i - pageStart];
    const x = w * nx;
    const y = ceiling + room * ny + Math.sin(time * .0012 + i * 1.77) * 3;
    const scale = 1 + e * .17;
    const z = -35 + 52 * e;
    const zoom = (lens - z) / lens;
    object.position.set((x - w/2) * zoom,(h/2 - y) * zoom,z);
    object.scale.setScalar(scale * zoom);
    button.style.opacity = .93 + e * .07;
    points.set(i,{x,y,b:mapWidth * scale});
  }
  renderer.render(scene,camera);
}

function spark(x,y,r,brightness,color=palette.spark) {
  ctx.save();
  ctx.translate(x,y);
  ctx.globalAlpha *= brightness;
  ctx.fillStyle = color;
  ctx.shadowColor = color;
  ctx.shadowBlur = r;
  ctx.beginPath();
  ctx.moveTo(0,-r);
  ctx.quadraticCurveTo(.06*r,-.09*r,r*.86,0);
  ctx.quadraticCurveTo(.06*r,.09*r,0,r);
  ctx.quadraticCurveTo(-.06*r,.09*r,-r*.86,0);
  ctx.quadraticCurveTo(-.06*r,-.09*r,0,-r);
  ctx.fill();
  ctx.fillStyle = '#fffce8';
  ctx.beginPath();
  ctx.arc(0,0,r*.13,0,tau);
  ctx.fill();
  ctx.restore();
}

function sky() {
  ctx.fillStyle = palette.stars;
  const stride = palette === sunrise ? 3 : 1;
  for (let i = 0; i < stars.length; i += stride) {
    const star = stars[i];
    const pulse = Math.sin(time * .0016 + star.phase);
    ctx.globalAlpha = .53 + .35 * pulse;
    const x = star.x + 3 * Math.sin(star.phase + time * .00022);
    const y = star.y + 2 * Math.sin(star.phase + time * .00038);
    ctx.fillRect(x,y,star.r,star.r);
  }
  ctx.globalAlpha = 1;
  spark(w * .209,h * .217,6.5, .69 + .3 * Math.sin(time * .002));
  spark(w * .891,h * .713,8,.78 + .22 * Math.cos(time * .0015));
  spark(w * .129,h * .812,5,.65,palette.ice);
  const flight = (time % 9600) / 1600;
  if (flight < 1) {
    const x = w * (.96 - flight * .39), y = h * (.086 + flight * .203);
    const tx = x + .12*w, ty = y - .0625*h;
    const streak = ctx.createLinearGradient(x,y,tx,ty);
    streak.addColorStop(0,'#fff2cf');
    streak.addColorStop(1,'#e99b8100');
    ctx.strokeStyle = streak;
    ctx.globalAlpha = Math.sin(flight * Math.PI);
    ctx.lineWidth = 1;
    ctx.beginPath();
    ctx.moveTo(x,y);
    ctx.lineTo(tx,ty);
    ctx.stroke();
    spark(x,y,5,1);
    ctx.globalAlpha = 1;
  }
}

function scatter(x,y,count) {
  for (let i = 0; i < count; i++) {
    const a = Math.random() * tau;
    const speed = Math.random() * .155;
    embers.push({
      x, y, dx: Math.cos(a)*speed, dy: Math.sin(a)*speed*.67 - .025,
      lifetime: 500 + Math.random()*720, started: time, r: .55 + Math.random()*1.52
    });
  }
}

function trails() {
  ctx.fillStyle = palette.dust;
  for (let i = embers.length - 1; i >= 0; i--) {
    const p = embers[i];
    const age = time - p.started;
    if (age > p.lifetime) {
      embers.splice(i,1);
      continue;
    }
    ctx.globalAlpha = 1 - age / p.lifetime;
    ctx.fillRect(p.x + p.dx*age,p.y + p.dy*age,p.r,p.r);
  }
  ctx.globalAlpha = 1;
}

const dust = Array.from({length:360}, () => ({
  t: Math.random() * tau, offset: (Math.random() + Math.random() - 1), r: .3 + Math.random() * 1.35
}));

function readingArc(x,y,rx,ry) {
  ctx.save();
  ctx.translate(x,y);
  const gold = ctx.createLinearGradient(-rx,0,rx,0);
  [0, .42, .95].forEach((stop,i) => gold.addColorStop(stop, palette.progress[i]));
  const end = Math.PI * (1 - progress);
  ctx.lineWidth = .85;
  ctx.strokeStyle = palette.ring;
  ctx.beginPath();
  ctx.ellipse(0,0,rx,ry,0,0,tau);
  ctx.stroke();
  ctx.lineWidth = .52;
  ctx.strokeStyle = palette.halo;
  ctx.beginPath();
  ctx.ellipse(0,0,rx*1.052,ry*1.22,0,0,tau);
  ctx.stroke();
  ctx.shadowColor = '#f7a44c';
  ctx.shadowBlur = 8;
  ctx.strokeStyle = gold;
  ctx.lineWidth = 1.9;
  ctx.beginPath();
  ctx.ellipse(0,0,rx,ry,0,end,Math.PI);
  ctx.stroke();
  ctx.shadowBlur = 0;
  ctx.fillStyle = gold;
  for (const p of dust) {
    const a = p.t - time*.00019;
    const d = 1 + p.offset*.13;
    ctx.globalAlpha = .54 + .41 * Math.cos(p.t * 46 + time*.003);
    ctx.fillRect(rx*d*Math.cos(a),ry*d*Math.sin(a)+p.offset*4,p.r,p.r);
  }
  ctx.globalAlpha = 1;
  spark(rx*Math.cos(end),ry*Math.sin(end),11+1.7*Math.sin(time*.003),1);
  spark(-rx,0,5,.87);
  ctx.restore();
}

function atlas() {
  ctx.save();
  for (const [i,[a,b]] of routes.entries()) {
    const first = points.get(pageStart+a), last = points.get(pageStart+b);
    if (!first || !last) continue;
    const x = mix(first.x,last.x,.5);
    const y = mix(first.y,last.y,.5) + (i%2 ? -.064 : .055) * room;
    const hot = pageStart+a === selected || pageStart+b === selected;
    ctx.lineWidth = hot ? 1.25 : .9;
    ctx.strokeStyle = hot ? palette.activeLink : palette.link;
    ctx.beginPath();
    ctx.moveTo(first.x,first.y);
    ctx.lineTo(x,y);
    ctx.lineTo(last.x,last.y);
    ctx.stroke();
    spark(x,y,hot ? 8 : 4.7,.84 + .16 * Math.sin(i+time*.003),hot ? palette.spark : palette.ice);
    const f = (i * .24 + time*.00039) % 1;
    spark(f < .5 ? mix(first.x,x,f*2) : mix(x,last.x,f*2-1),
      f < .5 ? mix(first.y,y,f*2) : mix(y,last.y,f*2-1),3,.96);
  }
  const {x,y,b} = points.get(selected);
  ctx.strokeStyle = palette.selected;
  ctx.lineWidth = 1;
  ctx.setLineDash([1.5,4]);
  ctx.beginPath();
  ctx.ellipse(x,y,.707*b,.97*b,-.33,0,tau);
  ctx.stroke();
  ctx.restore();
  readingArc(x,y+b*.78,b*.72,b*.116);
}

function frame(now) {
  const dt = Math.min(140,now - lastFrame);
  lastFrame = now;
  time += dt;
  if (n) progress = mix(progress,books[selected].read/100,1-Math.exp(-.0051*dt));
  ctx.clearRect(0,0,w,h);
  sky();
  if (!n || galaxies.open) {
    animation = requestAnimationFrame(frame);
    return;
  }
  arrange(dt);
  atlas();
  trails();
  animation = requestAnimationFrame(frame);
}
function setActive(active) {
  cancelAnimationFrame(animation);
  if (active) animation = requestAnimationFrame(frame);
}
function hideCover(hidden) {
  const jacket = jackets.get(selected);
  if (jacket) jacket.button.style.visibility = hidden ? 'hidden' : '';
}

window.stellar = {configure, layout, setLibrary, setActive, setNight, hideCover};
