import {acquire, domains, maxMastery, newSample, practice, requirementsFor, skillById, skills, skillStatus} from './skills.mjs';

const byId = id => document.getElementById(id);
const number = new Intl.NumberFormat('ar-IQ');
const n = value => number.format(value);
const labels = {acquired:'مكتسبة', available:'متاحة', locked:'مقفلة'};
const initialSkill = 'combo';
const narrow = matchMedia('(max-width: 680px)');
let state = newSample();
let selected = initialSkill;

const icon = id => 'assets/' + id + '.png';
const branchById = new Map(domains.map(domain => [domain.id, domain]));

byId('branches-nav').innerHTML = domains.map(domain =>
  `<button type="button" data-branch-nav="${domain.id}">${domain.name}</button>`
).join('');
byId('branches').innerHTML = domains.map(domain => {
  const nodes = skills.filter(skill => skill.domain === domain.id);
  return `<article class="branch" data-branch="${domain.id}" style="--accent:${domain.color}" aria-labelledby="branch-${domain.id}">
    <h3 id="branch-${domain.id}">${domain.name}</h3>
    <div class="mastery">
      <span data-mastery="${domain.id}"></span>
      <button type="button" data-practice="${domain.id}" aria-label="رفع إتقان ${domain.name}">رفع الإتقان</button>
    </div>
    <div class="graph">
      <div class="links" aria-hidden="true"></div>
      ${nodes.map(skill => `<button type="button" class="node ${skill.row === 0 ? 'root' : ''}" data-skill="${skill.id}"
        style="grid-row:${skill.row + 1};${skill.row ? 'grid-column:' + (skill.lane + 1) : ''}">
        <img src="${icon(skill.id)}" width="48" height="48" alt="">
        <strong>${skill.name}</strong><span class="badge"></span>
      </button>`).join('')}
    </div>
  </article>`;
}).join('');

const nodes = new Map([...document.querySelectorAll('[data-skill]')].map(node => [node.dataset.skill, node]));
const branches = [...document.querySelectorAll('[data-branch]')];

function createEdge(from, to) {
  const el = document.createElement('div');
  el.className = 'edge';
  el.dataset.from = from;
  el.dataset.to = to;
  for (let i = 0; i < 3; i++) {
    const segment = document.createElement('div');
    segment.className = 'segment';
    el.append(segment);
  }
  return el;
}

for (const skill of skills) {
  const links = nodes.get(skill.id).parentElement.querySelector('.links');
  for (const requirement of skill.requires) links.append(createEdge(requirement, skill.id));
}
const edges = [...document.querySelectorAll('.edge')];

function drawLinks(graph) {
  const box = graph.getBoundingClientRect();
  if (box.width === 0) return;
  for (const edge of graph.querySelectorAll('.edge')) {
    const from = nodes.get(edge.dataset.from).getBoundingClientRect();
    const to = nodes.get(edge.dataset.to).getBoundingClientRect();
    const x1 = Math.round(from.left + from.width / 2 - box.left);
    const x2 = Math.round(to.left + to.width / 2 - box.left);
    const y1 = Math.round(from.bottom - box.top);
    const y2 = Math.round(to.top - box.top);
    const bend = Math.round((y1 + y2) / 2);
    const rectangles = [
      [x1, y1, 2, bend - y1],
      [Math.min(x1, x2), bend, Math.abs(x2 - x1) + 2, 2],
      [x2, bend, 2, y2 - bend],
    ];
    rectangles.forEach(([x, y, width, height], index) => {
      edge.children[index].style.cssText = `left:${x}px;top:${y}px;width:${width}px;height:${height}px`;
    });
  }
}

const observer = new ResizeObserver(entries => entries.forEach(({target}) => drawLinks(target)));
for (const graph of document.querySelectorAll('.graph')) observer.observe(graph);

function feedback(message) {
  byId('feedback').textContent = message;
}

function showSkill(id, jump = false) {
  selected = id;
  feedback('');
  render();
  if (jump && narrow.matches) {
    byId('details').focus({preventScroll:true});
    byId('details').scrollIntoView({block:'start'});
  }
}

function renderTree() {
  const domainId = skillById.get(selected).domain;
  for (const branch of branches) {
    const id = branch.dataset.branch;
    branch.classList.toggle('chosen', id === domainId);
    branch.querySelector('[data-mastery]').textContent = 'الإتقان ' + n(state.mastery[id]) + ' من ' + n(maxMastery);
    branch.querySelector('[data-practice]').disabled = state.mastery[id] === maxMastery;
  }
  for (const button of byId('branches-nav').children) {
    button.setAttribute('aria-pressed', button.dataset.branchNav === domainId);
  }
  for (const skill of skills) {
    const node = nodes.get(skill.id);
    const status = skillStatus(state, skill);
    node.dataset.state = status;
    node.setAttribute('aria-pressed', skill.id === selected);
    node.querySelector('.badge').textContent = labels[status];
  }
  for (const edge of edges) {
    edge.dataset.state = !state.acquired.has(edge.dataset.from) ? 'locked' :
      state.acquired.has(edge.dataset.to) ? 'acquired' : 'available';
  }
}

function renderDetails() {
  const skill = skillById.get(selected);
  const status = skillStatus(state, skill);
  const acquired = status === 'acquired';
  const readiness = requirementsFor(state, skill);
  byId('skill-icon').src = icon(skill.id);
  byId('skill-domain').textContent = branchById.get(skill.domain).name;
  byId('skill-name').textContent = skill.name;
  byId('skill-state').dataset.state = status;
  byId('skill-state').textContent = labels[status];
  byId('benefit').textContent = skill.benefit;
  const requirements = readiness.map(requirement => ({
    met:requirement.met,
    label:requirement.kind === 'skill' ? 'اكتساب «' + skillById.get(requirement.id).name + '»'
      : 'إتقان ' + n(requirement.required) + ' · الحالي ' + n(requirement.current),
  }));
  requirements.push({
    met:acquired || state.points >= skill.cost,
    label:acquired ? 'الكلفة الأصلية ' + n(skill.cost) + ' من نقاط المهارات'
      : 'الكلفة ' + n(skill.cost) + ' · المتاح ' + n(state.points),
  });
  byId('requirements').replaceChildren(...requirements.map(({label, met}) => {
    const li = document.createElement('li');
    li.dataset.met = met;
    const marker = document.createElement('b');
    marker.textContent = met ? 'مستوفى' : 'ناقص';
    li.append(marker, label);
    return li;
  }));
  byId('acquire').disabled = status !== 'available';
  byId('acquire').textContent = acquired ? 'مهارة مكتسبة' :
    status === 'available' ? 'اكتساب المهارة · ' + n(skill.cost) : 'المتطلبات غير مكتملة';
}

function render() {
  byId('points').textContent = n(state.points);
  renderTree();
  renderDetails();
}

byId('branches').addEventListener('click', event => {
  const node = event.target.closest('[data-skill]');
  if (node) showSkill(node.dataset.skill, true);
  const practiceButton = event.target.closest('[data-practice]');
  if (!practiceButton) return;
  const id = practiceButton.dataset.practice;
  if (practice(state, id)) {
    if (skillById.get(selected).domain !== id) selected = skills.find(skill => skill.domain === id).id;
    render();
    feedback('إتقان ' + branchById.get(id).name + ' بلغ ' + n(state.mastery[id]) + '.');
  }
});
byId('branches-nav').addEventListener('click', event => {
  const button = event.target.closest('[data-branch-nav]');
  if (button) showSkill(skills.find(skill => skill.domain === button.dataset.branchNav).id);
});
byId('acquire').addEventListener('click', () => {
  if (!acquire(state, selected)) return;
  const node = nodes.get(selected);
  node.classList.add('just-acquired');
  window.setTimeout(() => node.classList.remove('just-acquired'), 520);
  render();
  feedback('اكتسبت «' + skillById.get(selected).name + '».');
  byId('details').focus({preventScroll:true});
});
byId('reset').addEventListener('click', () => {
  state = newSample();
  showSkill(initialSkill);
  feedback('عادت النقاط والإتقان والمهارات إلى الحالة الأولى.');
});
byId('back-to-tree').addEventListener('click', () => {
  const node = nodes.get(selected);
  node.focus({preventScroll:true});
  node.scrollIntoView({block:'center'});
});

render();
