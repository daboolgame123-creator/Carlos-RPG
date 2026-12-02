import {boundedPan, events, height, modes, paths, placeById, places, previewRoute, start, width} from './map.mjs';

const byId = id => document.getElementById(id);
const n = new Intl.NumberFormat('ar-IQ').format;
const viewport = byId('viewport');
const map = byId('world');
const context = byId('routes').getContext('2d');
const markerLayer = byId('markers');
const offsets = {glade:'above',ruins:'above',pass:'below'};
let destination = 'saru';
let mode = 'walk';
let avoid = true;
let activeEvent = null;
let camera = {x:0,y:0,w:0,h:0,fit:1,zoom:1};
let drag = null;
let frame = null;

byId('destination').innerHTML = places.map(place => `<option value="${place.id}">${place.name}</option>`).join('');
byId('mode').innerHTML = Object.entries(modes).map(([id,method]) =>
  `<button type="button" data-mode="${id}">${method.name}</button>`).join('');
markerLayer.innerHTML = places.map(place => {
  const settlement = ['safa','saru'].includes(place.id);
  const kind = settlement ? 'people' : !place.known ? 'unknown' : '';
  const label = place.id === start ? 'موقعك · ' + place.name : place.name;
  const sprite = settlement ? '<img src="assets/shop.png" alt="">' : !place.known ? '؟' : '';
  return `<button type="button" class="marker ${kind} ${offsets[place.id] ?? ''}" data-place="${place.id}" aria-label="${label}">
    <span class="pin" aria-hidden="true">${sprite}</span><span class="label" aria-hidden="true">${place.name}</span>
  </button>`;
}).join('') + events.map(event => `<button type="button" class="marker event" data-event="${event.id}" aria-label="${event.name}" title="${event.name}">
  <img src="assets/${event.type}.png" alt=""></button>`).join('');

const eventById = new Map(events.map(event => [event.id,event]));
const markers = Array.from(markerLayer.children, node => ({
  node, point:node.dataset.place ? placeById.get(node.dataset.place) : eventById.get(node.dataset.event),
}));

function scale() {
  return camera.fit * camera.zoom;
}

function renderCamera() {
  const factor = scale();
  map.style.transform = `translate(${camera.x}px,${camera.y}px) scale(${factor})`;
  for (const {node,point} of markers) {
    const x = camera.x + point.x * factor;
    const y = camera.y + point.y * factor;
    node.hidden = x < 12 || y < 12 || x > camera.w - 12 || y > camera.h - 12;
    node.style.left = x + 'px';
    node.style.top = y + 'px';
    node.dataset.align = x > camera.w - 70 ? 'right' : x < 70 ? 'left' : '';
  }
  byId('zoom-out').disabled = camera.zoom <= 1;
  byId('zoom-in').disabled = camera.zoom >= 3;
}

function clampCamera() {
  Object.assign(camera,boundedPan(camera.x,camera.y,scale(),camera.w,camera.h));
}

function resize() {
  const x = camera.w ? (camera.w / 2 - camera.x) / scale() : width / 2;
  const y = camera.h ? (camera.h / 2 - camera.y) / scale() : height / 2;
  camera.w = viewport.clientWidth;
  camera.h = viewport.clientHeight;
  if (!camera.w || !camera.h) return;
  camera.fit = Math.min(camera.w / width,camera.h / height);
  camera.x = camera.w / 2 - x * scale();
  camera.y = camera.h / 2 - y * scale();
  clampCamera();
  renderCamera();
}

function changeZoom(multiplier, x = camera.w / 2, y = camera.h / 2) {
  const before = scale();
  const nextZoom = camera.zoom * multiplier;
  camera.zoom = nextZoom <= 1.000001 ? 1 : nextZoom >= 2.999999 ? 3 : nextZoom;
  const ratio = scale() / before;
  camera.x = x - (x - camera.x) * ratio;
  camera.y = y - (y - camera.y) * ratio;
  clampCamera();
  renderCamera();
}

function fitMap() {
  camera.zoom = 1;
  camera.x = (camera.w - width * scale()) / 2;
  camera.y = (camera.h - height * scale()) / 2;
  renderCamera();
}

function scheduleDrawing() {
  if (frame !== null) return;
  frame = requestAnimationFrame(() => {
    frame = null;
    renderCamera();
  });
}

function paintLeg(points, color, lineWidth, dash) {
  context.beginPath();
  context.moveTo(...points[0]);
  for (const point of points.slice(1)) context.lineTo(...point);
  context.strokeStyle = color;
  context.lineWidth = lineWidth;
  context.setLineDash(dash);
  context.stroke();
}

function drawRoutes(route) {
  context.clearRect(0,0,width,height);
  for (const edge of paths) {
    if (edge.danger) paintLeg(edge.points,'#a75347',2,[3,3]);
  }
  for (const leg of route?.legs ?? []) {
    paintLeg(leg.points,leg.danger ? '#653e31' : '#756544',4,[]);
    paintLeg(leg.points,leg.danger ? '#f2a082' : '#ffe391',2,[5,2]);
  }
}

function duration(minutes) {
  const hours = Math.floor(minutes / 60);
  const rest = minutes % 60;
  return [hours ? n(hours) + ' س' : '', rest ? n(rest) + ' د' : ''].filter(Boolean).join(' و');
}

function renderPlace() {
  const place = placeById.get(destination);
  byId('place').innerHTML = place.known ? `<div class="place-header">
    <div><small>${place.kind}</small><h2 id="place-title">${place.name}</h2></div>
    <span class="risk-text">الخطورة ${place.risk}</span></div>
    <p class="description">${place.description}</p><ul class="resources" aria-label="الموارد المعروفة">
      ${place.resources.map(resource => `<li>${resource}</li>`).join('')}</ul>`
    : `<div class="place-header"><h2 id="place-title">أرض غير مستكشفة</h2></div>
       <p class="description">يحجب الضباب أسماء المواقع ومواردها. تنتهي الطرق المعروفة قبل حافة هذه المنطقة.</p>`;
}

function renderSummary() {
  const place = placeById.get(destination);
  const route = previewRoute(start,destination,mode,avoid);
  let message = '';
  if (!place.known) message = 'يتطلّب تحديد مسار معلومات عن الوجهة.';
  else if (destination === start) message = 'أنت في عين الصفا. اختر وجهة أخرى لمعاينة الطريق.';
  else if (!route) {
    message = avoid && previewRoute(start,destination,mode) ?
      'الطريق المتاح يمر بمنطقة خطر. ألغِ تجنّب الخطر لمعاينته.' :
      'هذه الوسيلة لا تصل إلى الوجهة. جرّب وسيلة أخرى.';
  }
  byId('summary').innerHTML = message ? `<p class="empty">${message}</p>` :
    `<dl class="metrics"><div><dt>الوقت التقديري</dt><dd id="duration">${duration(route.minutes)}</dd></div>
      <div><dt>التكلفة</dt><dd id="cost">${route.cost ? n(route.cost) + ' نحاس' : 'مجانًا'}</dd></div></dl>
      <p class="route-stops">${route.stops.map(id => placeById.get(id).name).join(' · ')}</p>
      <p class="risk-note ${route.danger ? 'danger' : ''}">${route.danger ?
        'يعبر المسار طريقًا عليه تحذير.' : 'يمر المسار على طرق لا تحمل تحذيرًا حاليًا.'}</p>`;
  drawRoutes(route);
}

function render() {
  byId('destination').value = destination;
  byId('avoid').checked = avoid;
  for (const button of byId('mode').children) button.setAttribute('aria-pressed',button.dataset.mode === mode);
  for (const {node,point} of markers) {
    const place = node.hasAttribute('data-place');
    node.classList.toggle('origin',place && point.id === start);
    node.classList.toggle('selected',place && point.id === destination);
    node.setAttribute('aria-pressed',point.id === (place ? destination : activeEvent));
  }
  renderPlace();
  renderSummary();
  const note = eventById.get(activeEvent);
  byId('event').hidden = !note;
  byId('event').innerHTML = note ? `<div class="event-heading"><img src="assets/${note.type}.png" alt="">
    <div><small>خبر معروف · ${placeById.get(note.place).name}</small><h2 id="event-title">${note.name}</h2></div></div>
    <p class="description">${note.detail}</p>` : '';
}

byId('destination').addEventListener('change', event => {
  destination = event.target.value;
  activeEvent = null;
  const label = markerLayer.querySelector(`[data-place="${destination}"]`);
  if (label.hidden) {
    const place = placeById.get(destination);
    camera.x = camera.w / 2 - place.x * scale();
    camera.y = camera.h / 2 - place.y * scale();
    clampCamera();
    renderCamera();
  }
  render();
});
markerLayer.addEventListener('click', event => {
  const button = event.target.closest('.marker');
  if (!button) return;
  activeEvent = button.dataset.event ?? null;
  destination = button.dataset.place ?? eventById.get(activeEvent).place;
  render();
});
byId('mode').addEventListener('click', event => {
  const button = event.target.closest('[data-mode]');
  if (!button) return;
  mode = button.dataset.mode;
  render();
});
byId('avoid').addEventListener('change', event => {
  avoid = event.target.checked;
  render();
});
byId('zoom-in').addEventListener('click', () => changeZoom(1.35));
byId('zoom-out').addEventListener('click', () => changeZoom(1 / 1.35));
byId('fit').addEventListener('click', fitMap);
byId('reset').addEventListener('click', () => {
  destination = 'saru';
  mode = 'walk';
  avoid = true;
  activeEvent = null;
  fitMap();
  render();
});

viewport.addEventListener('wheel', event => {
  event.preventDefault();
  const box = viewport.getBoundingClientRect();
  changeZoom(event.deltaY < 0 ? 1.18 : 1 / 1.18,event.clientX - box.left,event.clientY - box.top);
},{passive:false});

viewport.addEventListener('pointerdown', event => {
  if (event.button !== 0 || drag || event.target.closest('button')) return;
  drag = {id:event.pointerId,x:event.clientX,y:event.clientY};
  viewport.setPointerCapture(event.pointerId);
  viewport.focus({preventScroll:true});
  viewport.classList.add('dragging');
});
viewport.addEventListener('pointermove', event => {
  if (drag?.id !== event.pointerId) return;
  camera.x += event.clientX - drag.x;
  camera.y += event.clientY - drag.y;
  drag.x = event.clientX;
  drag.y = event.clientY;
  clampCamera();
  scheduleDrawing();
});
function endDrag(event) {
  if (drag?.id !== event.pointerId) return;
  drag = null;
  viewport.classList.remove('dragging');
}
viewport.addEventListener('pointerup',endDrag);
viewport.addEventListener('pointercancel',endDrag);
viewport.addEventListener('lostpointercapture',endDrag);

viewport.addEventListener('keydown', event => {
  if (event.target !== viewport) return;
  const steps = {ArrowRight:[-40,0],ArrowLeft:[40,0],ArrowDown:[0,-40],ArrowUp:[0,40]};
  const step = steps[event.key];
  if (step) {
    event.preventDefault();
    camera.x += step[0];
    camera.y += step[1];
    clampCamera();
    renderCamera();
  }
});

const observer = new ResizeObserver(resize);
observer.observe(viewport);
resize();
render();
